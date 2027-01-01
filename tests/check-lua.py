#!/usr/bin/env python3
"""Check each Factorio mod and load stage in an isolated LuaLS workspace."""

import argparse
import atexit
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys
import tempfile
from collections import defaultdict
from concurrent.futures import ThreadPoolExecutor
from urllib.parse import unquote, urlparse

ROOT = Path(__file__).resolve().parents[1]
CACHE = ROOT / 'tmp/luals'
FMTK = '2.1.9'
MODS = ('spacelab', 'warp-drive', 'stargate')
LIBRARIES = {
    'settings': ['lua', 'data', 'prototype-api'],
    'data': ['lua', 'data', 'prototype-api', 'core/lualib', 'runtime-api/defines.lua'],
    'runtime': ['lua', 'runtime', 'runtime-api', 'mod-settings'],
    'graphics': ['lua'],
}


def library():
    game = Path(os.environ.get('FACTORIO_BIN', '/Applications/factorio.app/Contents/MacOS/factorio'))
    data = Path(os.environ.get('FACTORIO_DATA', game.parent.parent / 'data'))
    docs = Path(os.environ.get('FACTORIO_DOCS', data.parent / 'doc-html'))
    runtime, prototypes = docs / 'runtime-api.json', docs / 'prototype-api.json'
    if not runtime.is_file() or not prototypes.is_file():
        sys.exit(f'Missing Factorio API JSON in {docs}. Set FACTORIO_DOCS to the game’s doc-html directory.')
    if not shutil.which('lua-language-server'):
        sys.exit('LuaLS is required. See docs/dev/lua-static-checking.md for setup.')
    version = json.loads(runtime.read_bytes())['application_version']
    if json.loads(prototypes.read_bytes())['application_version'] != version:
        sys.exit('Factorio runtime and prototype API versions differ')
    config = CACHE / 'factorio/config.json'
    previous = json.loads(config.read_bytes()) if config.exists() else {}
    if previous.get('factorioVersion') != version or previous.get('bundleVersion') != FMTK:
        if not shutil.which('npm'):
            sys.exit('Install npm to generate Factorio definitions with FMTK.')
        print(f'Generating Factorio {version} definitions with FMTK {FMTK}', flush=True)
        with tempfile.TemporaryDirectory(dir=CACHE) as staging:
            subprocess.run(['npm', 'exec', '--yes', f'--package=factoriomod-debug@{FMTK}', '--',
                            'fmtk', 'luals-addon', '--docs', runtime, '--protos', prototypes, staging], check=True)
            generated = Path(staging) / 'factorio'
            meta = json.loads((generated / 'config.json').read_bytes())
            if meta.get('factorioVersion') != version or meta.get('bundleVersion') != FMTK:
                sys.exit('Generated definitions do not match the installed game and pinned FMTK.')
            if config.parent.exists():
                shutil.rmtree(config.parent)
            generated.rename(config.parent)
    lib = config.parent / 'library'
    for entry in {p for paths in LIBRARIES.values() for p in paths}:
        path = lib / entry
        if not path.is_file() and not any(path.rglob('*.lua')):
            sys.exit(f'Missing Factorio definitions: {path}. Remove {config} and rerun.')
    return compatible_library(lib)


def compatible_library(source):
    # FMTK targets its own LuaLS build. Translate the constructs missing from the
    # stock CLI in a disposable copy. Never modify the installed game's files.
    temp = tempfile.TemporaryDirectory(dir=CACHE)
    atexit.register(temp.cleanup)
    lib = Path(temp.name) / 'library'
    shutil.copytree(source, lib)

    def adapt(name, *edits):
        path = lib / name
        text = path.read_text()
        for pattern, replacement in edits:
            text, count = re.subn(pattern, lambda _: replacement, text, count=1)
            if not count:
                sys.exit(f'FMTK declaration changed: {name}: {pattern}')
        path.write_text(text)

    # LuaLS does not implement FMTK's conditional keyof/Parameters/ReturnType.
    remote = lib / 'runtime-api/LuaRemote.lua'
    original = remote.read_text()
    signature = r'---@generic I: [^\n]+\n(?:---@param [^\n]*\n){3}---@return [^\n]*'
    calls = (ROOT / 'tests/lua/remote.txt').read_text().strip()
    dispatch, fixtures = calls.split('\n-- Test interfaces\n')
    calls = dispatch + '\n' + fixtures
    adapt('runtime-api/LuaRemote.lua', (signature, calls))
    adapt('runtime-api/LuaCustomTable.lua', (r'---@class LuaCustomTable<[^>]+>:userdata, table<K,V>',
                                           '---@class LuaCustomTable<K,V>: table<K,V>'))
    # Factorio reads back objects, even when a name or index was assigned.
    adapt('runtime-api/LuaControl.lua', ('@field force ForceID', '@field force LuaForce'),
          (r'(?<=LuaControl.html#position\)\n)---@field position MapPosition', '---@field position MapPosition.struct'))
    adapt('runtime-api/LuaSpacePlatform.lua', (r'@field space_location\? SpaceLocationID',
                                              '@field space_location? LuaSpaceLocationPrototype'))
    adapt('runtime-api/LuaEntity.lua', (r'(?=---@param or_create\?? boolean If `?true`? and connector)',
          '---@overload fun(id:defines.wire_connector_id, or_create:true):LuaWireConnector\n'))
    # These returned records are valid inputs. LuaLS treats unrelated named
    # classes nominally even when all the required fields match.
    adapt('runtime-api/concepts.lua', *[(rf'(?<=@class \(exact\) ){child}\n', f'{child}:{parent}\n') for child, parent in (
        ('ItemWithQualityCount', 'ItemStackDefinition'), ('CircuitConditionDefinition', 'CircuitCondition'),
        ('ScheduleRecord', 'AddRecordData'))])
    adapt('runtime/LocalisedString.lua', (r'\[string, LocalisedString\.\.\.\]', 'LocalisedString[]'))
    # A variadic test dispatcher would otherwise mask incorrect arguments to
    # production calls. Keep its signatures out of shipped runtime workspaces.
    runtime = lib / 'runtime-production'
    shutil.copytree(lib / 'runtime-api', runtime)
    dispatch += "\n---@param interface 'cybersyn2'\n---@param fname 'retopologize'"
    (runtime / 'LuaRemote.lua').write_text(re.sub(signature, dispatch, original).replace(
        'call = function(interface, fname, ...)', 'call = function(interface, fname)'))
    # The core helper stubs still use a data.* namespace absent from the CLI.
    adapt('core/lualib/util.lua', ('@return data.SpriteSource\nfunction utillib.empty_sprite',
                                  '@return Sprite\nfunction utillib.empty_sprite'),
          ('@param animation_length uint8\n---@return data.AnimationParameters',
           '@param animation_length integer?\n---@return Animation'),
          (r'@generic T : sprite_load_data\|data.SpriteSource', '@generic T: SpriteSource|sprite_load_data|Sprite|Animation'))
    return lib


def inventory(selected):
    files = subprocess.check_output(['git', 'ls-files', '-z', '--cached', '--others',
                                     '--exclude-standard', '--', '*.lua'], cwd=ROOT).decode().split('\0')
    groups = defaultdict(list)
    for name in sorted(set(files) - {''}):
        path = Path(name)
        if not (ROOT / path).exists():
            continue  # Moved or deleted, but not staged yet.
        parts = path.parts
        if parts[:2] == ('tests', 'lua') and parts[2] in LIBRARIES:
            continue  # Checker declarations, never executable modules.
        if parts[:4] == ('media-posts', 'tools', 'live', 'director'):
            mod, root = 'stargate', Path(*parts[:4])  # Films every mod, and calls Stargate's test interface.
        elif parts[:3] == ('media-posts', 'stargate', 'video') and parts[4] == 'director':
            mod, root = 'stargate', Path(*parts[:5])
        elif parts[0] == 'media-posts' and parts[2:4] in {('video', 'director'), ('mod-portal', 'screenshots')}:
            mod, root = parts[1], Path(*parts[:4])
        elif parts[0] in MODS:
            mod = parts[0]
            root = Path(*parts[:4]) if parts[1:3] == ('tests', 'mods') else Path(mod)
        else:
            sys.exit(f'Unclassified Lua source: {name}')
        rel = path.relative_to(root)
        if re.fullmatch(r'(settings|data)(-updates|-final-fixes)?\.lua', str(rel)):
            stage = rel.stem.split('-')[0]
        elif rel.parts[0] in ('graphics', 'prototypes'):
            stage = 'data' if rel.parts[0] == 'prototypes' else 'graphics'
        elif rel.parts[0] == 'scripts' or len(rel.parts) == 1:
            stage = 'runtime'
        else:
            sys.exit(f'Unclassified Lua source: {name}')
        if mod in selected:
            groups[root, stage].append(rel)
    return groups


def annotation_errors(path):
    """Catch absent signatures. LuaLS checks completeness only once a signature exists."""
    text = (ROOT / path).read_text()
    lines = text.splitlines()
    # Some Factorio entry points only load other modules for their side effects.
    if not re.search(r'^\s*---@(?:type|class|param|return|alias)\b', text, re.M):
        if not all(re.fullmatch(r'\s*(?:--.*|require\(["\'][\w.]+["\']\))?\s*', line) for line in lines):
            yield f'{path}: no type annotations'
    # Match the repository's named functions, including remote interface fields.
    # Inline callbacks get their types from the API or the receiving function.
    signature = re.compile(r'\s*(?:(?:local )?function [\w.:]+|[\w.]+\s*=\s*function)\s*\(([^)]*)\)')
    for i, line in enumerate(lines):
        match = signature.match(line)
        if not match or not match[1].strip():
            continue
        start = i
        while start and lines[start - 1].lstrip().startswith('---'):
            start -= 1
        docs = '\n'.join(lines[start:i])
        if not re.search(r'---@(?:param|type)\s', docs):
            yield f'{path}:{i+1}: missing parameter annotations'


def check(lib, root, stage, files, work):
    label = f'{root}:{stage}'
    src = work / 'src'
    for rel in files:
        dest = src / rel
        dest.parent.mkdir(parents=True, exist_ok=True)
        shutil.copyfile(ROOT / root / rel, dest)
    libraries = [lib / entry for entry in LIBRARIES[stage]]
    if stage == 'runtime' and len(root.parts) == 1:
        libraries[libraries.index(lib / 'runtime-api')] = lib / 'runtime-production'
    declarations = ROOT / 'tests/lua' / stage
    if declarations.exists():
        libraries.append(declarations)
    if stage == 'runtime' and 'tests' in root.parts and any('__bte-' in (src / f).read_text() for f in files):
        mod = root.parts[0]
        dependency = work / 'imports' / f'__bte-{mod}__'
        shutil.copytree(ROOT / mod / 'scripts', dependency / 'scripts')
        libraries.extend([dependency.parent, dependency])
    config = {
        'runtime.version': 'Lua 5.2',
        'runtime.builtin': {'io': 'disable', 'os': 'disable', 'coroutine': 'disable'},
        'workspace.library': list(map(str, libraries)),
        'workspace.checkThirdParty': False,
        'diagnostics.libraryFiles': 'Disable',
        'diagnostics.groupFileStatus': {'type-check': 'Any'},
        'diagnostics.neededFileStatus': {
            'incomplete-signature-doc': 'Any',
            'missing-local-export-doc': 'Any',
            'missing-global-doc': 'Any',
        },
        'type.weakNilCheck': False,
        'type.weakUnionCheck': False,
        'type.castNumberToInteger': False,
        'type.checkTableShape': True,
    }
    conf = work / 'config.json'
    conf.write_text(json.dumps(config))
    report = work / 'report.json'
    result = subprocess.run(['lua-language-server', f'--check={src}', f'--configpath={conf}',
                             f'--logpath={work}/log', '--checklevel=Warning', '--check_format=json',
                             f'--check_out_path={report}'], stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                            text=True)
    counts = re.findall(r'[>=]+ (\d+)/(\d+)\b', result.stdout)
    if not report.exists() or not counts or tuple(map(int, counts[-1])) != (len(files), len(files)):
        sys.exit(f'{label}: expected {len(files)} checked files. LuaLS output:\n{result.stdout}')
    problems = json.loads(report.read_bytes())
    print(f'{label}: {len(files)} files', flush=True)
    for uri in sorted(problems):
        file = root / Path(unquote(urlparse(uri).path)).relative_to(src)
        for issue in problems[uri]:
            pos = issue['range']['start']
            print(f"{file}:{pos['line']+1}:{pos['character']+1}: {issue['code']}: {issue['message']}")
    if result.returncode and not problems:
        sys.exit(result.stdout)
    return not problems


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('mods', nargs='*', metavar='MOD', help=', '.join(MODS))
    selected = set(parser.parse_args().mods or MODS)
    if not selected <= set(MODS):
        parser.error('unknown mod: ' + ', '.join(selected - set(MODS)))
    groups = inventory(selected)
    for mod in selected:
        if (Path(mod), 'data') not in groups:
            sys.exit(f'No data stage found for {mod}')
    errors = [error for (root, _), files in groups.items() for f in files for error in annotation_errors(root / f)]
    if errors:
        sys.exit('\n'.join(errors))
    CACHE.mkdir(parents=True, exist_ok=True)
    lib = library()

    def run(group):
        (root, stage), files = group
        with tempfile.TemporaryDirectory(dir=CACHE) as work:
            return check(lib, root, stage, files, Path(work))

    with ThreadPoolExecutor(max_workers=3) as pool:
        results = list(pool.map(run, groups.items()))
    if not all(results):
        sys.exit('LUA_TEST_FAIL: see diagnostics above')
    print(f'LUA_TEST_PASS: {sum(map(len, groups.values()))} files in {len(groups)} workspaces')


if __name__ == '__main__':
    main()

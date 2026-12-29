#!/usr/bin/env bash
# Runs the Winter is Coming test (tests/mods/bte-stargate-winter-test) with the packaged Stargate and
# WINTER_MOD, the mod's ZIP from the Mod Portal. Downloads there need an account, so it is not fetched.
# Cases that start from a save make it with --create, in a test home of their own.
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
REPO_DIR="$(cd "$ROOT_DIR/.." && pwd)"
WINTER_MOD="${WINTER_MOD:-}"
if [[ ! -f "$WINTER_MOD" ]]; then
  printf 'Set WINTER_MOD to the ZIP of Winter is Coming (https://mods.factorio.com/mod/winter-is-coming)\n' >&2
  exit 1
fi
if [[ "${BTE_LUA_CHECKED:-}" != "$REPO_DIR" ]]; then
  python3 "$REPO_DIR/tests/check-lua.py" stargate
fi
FACTORIO_BIN="${FACTORIO_BIN:-/Applications/factorio.app/Contents/MacOS/factorio}"
export FACTORIO_BIN
TEST_ROOT="$(mktemp -d "${TMPDIR:-/tmp}/bte-stargate-winter-tests.XXXXXX")"

cleanup() {
  if [[ "${KEEP_TEST_ARTIFACTS:-0}" == "1" ]]; then
    printf 'Test artifacts: %s\n' "$TEST_ROOT"
  else
    rm -rf "$TEST_ROOT"
  fi
}
trap cleanup EXIT

mkdir "$TEST_ROOT/new" "$TEST_ROOT/old" "$TEST_ROOT/winter"
FACTORIO_MODS_DIR="$TEST_ROOT/new" "$REPO_DIR/make.sh" stargate
PACKAGE="$(printf '%s\n' "$TEST_ROOT/new"/bte-stargate_*.zip)"

# A script cannot run another mod's command, so the copy offers its /wic-uninstall to the test.
unzip -q "$WINTER_MOD" -d "$TEST_ROOT/winter"
WINTER="$(printf '%s\n' "$TEST_ROOT/winter"/*)"
cat >> "$WINTER/control.lua" <<'LUA'

remote.add_interface("bte-winter-uninstall", {run = function()
  return wic_commands.handle_uninstall_command({parameter = "Y"}, uninstall_disable_winter)
end})
LUA

# The test mod for one case.
helper() {
  mkdir -p "$TEST_ROOT/$1"
  cp -R "$ROOT_DIR/tests/mods/bte-stargate-winter-test" "$TEST_ROOT/$1/"
  printf 'return "%s"\n' "$1" > "$TEST_ROOT/$1/bte-stargate-winter-test/case.lua"
}

# run_case CASE MOD...
run_case() {
  local name="$1"
  shift
  "$REPO_DIR/tests/factorio.sh" run 30000 "$@" "$TEST_ROOT/$name/bte-stargate-winter-test" > "$TEST_ROOT/$name.log" || true
  grep -E 'winter step|STARGATE_WINTER_TEST' "$TEST_ROOT/$name.log" || true
  if ! grep -q "STARGATE_WINTER_TEST_PASS: $name" "$TEST_ROOT/$name.log"; then
    grep -A 12 -E 'Error|caused a non-recoverable' "$TEST_ROOT/$name.log" >&2 || tail -20 "$TEST_ROOT/$name.log" >&2
    printf 'The %s case failed\n' "$name" >&2
    exit 1
  fi
}

# save_case CASE MODS_OF_THE_SAVE -- MOD...
save_case() {
  local name="$1"
  shift
  helper "$name"
  local home="$TEST_ROOT/$name/home" mods="$TEST_ROOT/$name/save-mods"
  mkdir -p "$home/write-data" "$mods"
  while [[ "$1" != -- ]]; do
    cp -R "$1" "$mods/"
    shift
  done
  shift
  cp -R "$TEST_ROOT/$name/bte-stargate-winter-test" "$mods/"
  printf '[path]\nread-data=__PATH__system-read-data__\nwrite-data=%s\n' "$home/write-data" > "$home/config.ini"
  if ! "$FACTORIO_BIN" --config "$home/config.ini" --mod-directory "$mods" --create "$home/base.zip" \
      --map-gen-seed 12345 > "$TEST_ROOT/$name-save.log" 2>&1; then
    tail -20 "$TEST_ROOT/$name-save.log" >&2
    exit 1
  fi
  BTE_FACTORIO_HOME="$home" run_case "$name" "$@"
}

for name in seasons freezing; do
  helper "$name"
  run_case "$name" "$PACKAGE" "$WINTER"
done

save_case added "$PACKAGE" -- "$PACKAGE" "$WINTER"

# The last version that lost its gates to Winter is Coming.
git -C "$REPO_DIR" archive bte-stargate-v0.1.2 make.sh stargate | tar -x -C "$TEST_ROOT/old"
mkdir "$TEST_ROOT/old/mods"
FACTORIO_MODS_DIR="$TEST_ROOT/old/mods" "$TEST_ROOT/old/make.sh" stargate
save_case broken "$TEST_ROOT/old/mods"/bte-stargate_*.zip "$WINTER" -- "$PACKAGE" "$WINTER"

save_case uninstalled "$PACKAGE" "$WINTER" -- "$PACKAGE"
save_case removed "$PACKAGE" "$WINTER" -- "$PACKAGE"
printf 'STARGATE_WINTER_TEST_PASS: all cases\n'

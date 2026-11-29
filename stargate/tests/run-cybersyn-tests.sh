#!/usr/bin/env bash
# Runs the Cybersyn 2 integration test (tests/mods/bte-stargate-cybersyn-test) with the packaged
# Stargate, Cybersyn 2, and Things, which Cybersyn 2 needs. They come from CYBERSYN_MOD and
# THINGS_MOD (mod directories or ZIPs named after their info.json names), or are cloned once from
# their GitHub repositories into the test cache.
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
REPO_DIR="$(cd "$ROOT_DIR/.." && pwd)"
FACTORIO_BIN="${FACTORIO_BIN:-/Applications/factorio.app/Contents/MacOS/factorio}"
CACHE="${BTE_FACTORIO_HOME:-$HOME/Library/Caches/bte-factorio}"
TEST_ROOT="$(mktemp -d "${TMPDIR:-/tmp}/bte-stargate-cybersyn-tests.XXXXXX")"
BUILD_MODS="$TEST_ROOT/build-mods"

cleanup() {
  if [[ "${KEEP_TEST_ARTIFACTS:-0}" == "1" ]]; then
    printf 'Test artifacts: %s\n' "$TEST_ROOT"
  else
    rm -rf "$TEST_ROOT"
  fi
}
trap cleanup EXIT
export FACTORIO_BIN

CYBERSYN_MOD="${CYBERSYN_MOD:-$CACHE/cybersyn/cybersyn2}"
THINGS_MOD="${THINGS_MOD:-$CACHE/cybersyn/0-things}"
if [[ ! -e "$CYBERSYN_MOD" ]]; then
  mkdir -p "$(dirname "$CYBERSYN_MOD")"
  git clone -q --depth 1 --recurse-submodules --shallow-submodules https://github.com/project-cybersyn/cybersyn2 "$TEST_ROOT/cybersyn2-repo"
  mv "$TEST_ROOT/cybersyn2-repo/mods/cybersyn2" "$CYBERSYN_MOD"
fi
if [[ ! -e "$THINGS_MOD" ]]; then
  mkdir -p "$(dirname "$THINGS_MOD")"
  git clone -q --depth 1 --recurse-submodules --shallow-submodules https://github.com/project-cybersyn/things "$THINGS_MOD"
  find "$THINGS_MOD" -name .git -prune -exec rm -rf {} +
fi

mkdir "$BUILD_MODS"
FACTORIO_MODS_DIR="$BUILD_MODS" "$REPO_DIR/make.sh" stargate
PACKAGE="$(printf '%s\n' "$BUILD_MODS"/bte-stargate_*.zip)"

"$REPO_DIR/tests/factorio.sh" run 32000 "$PACKAGE" "$CYBERSYN_MOD" "$THINGS_MOD" \
  "$ROOT_DIR/tests/mods/bte-stargate-cybersyn-test" | tee "$TEST_ROOT/run.log"

if ! grep -q 'STARGATE_CYBERSYN_TEST_PASS' "$TEST_ROOT/run.log"; then
  printf 'Stargate Cybersyn 2 test did not emit its pass marker\n' >&2
  exit 1
fi
printf 'STARGATE_CYBERSYN_TEST_PASS: all Cybersyn 2 tests\n'

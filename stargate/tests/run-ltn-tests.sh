#!/usr/bin/env bash
# Runs the LTN integration test (tests/mods/bte-stargate-ltn-test) with the packaged Stargate and
# LTN. LTN comes from LTN_MOD (a mod directory or ZIP named after its info.json name), or is cloned
# once from its GitHub repository into the test cache.
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
REPO_DIR="$(cd "$ROOT_DIR/.." && pwd)"
FACTORIO_BIN="${FACTORIO_BIN:-/Applications/factorio.app/Contents/MacOS/factorio}"
CACHE="${BTE_FACTORIO_HOME:-$HOME/Library/Caches/bte-factorio}"
TEST_ROOT="$(mktemp -d "${TMPDIR:-/tmp}/bte-stargate-ltn-tests.XXXXXX")"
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

LTN_MOD="${LTN_MOD:-$CACHE/ltn/LogisticTrainNetwork}"
if [[ ! -e "$LTN_MOD" ]]; then
  mkdir -p "$(dirname "$LTN_MOD")"
  git clone -q --depth 1 https://github.com/hgschmie/factorio-LogisticTrainNetwork "$LTN_MOD"
  rm -rf "$LTN_MOD/.git"
fi

mkdir "$BUILD_MODS"
FACTORIO_MODS_DIR="$BUILD_MODS" "$REPO_DIR/make.sh" stargate
PACKAGE="$(printf '%s\n' "$BUILD_MODS"/bte-stargate_*.zip)"

"$REPO_DIR/tests/factorio.sh" run 32000 "$PACKAGE" "$LTN_MOD" "$ROOT_DIR/tests/mods/bte-stargate-ltn-test" | tee "$TEST_ROOT/run.log"

if ! grep -q 'STARGATE_LTN_TEST_PASS' "$TEST_ROOT/run.log"; then
  printf 'Stargate LTN test did not emit its pass marker\n' >&2
  exit 1
fi
printf 'STARGATE_LTN_TEST_PASS: all LTN tests\n'

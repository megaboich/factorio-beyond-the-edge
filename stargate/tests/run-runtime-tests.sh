#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
REPO_DIR="$(cd "$ROOT_DIR/.." && pwd)"
if [[ "${BTE_LUA_CHECKED:-}" != "$REPO_DIR" ]]; then
  python3 "$REPO_DIR/tests/check-lua.py" stargate
fi
FACTORIO_BIN="${FACTORIO_BIN:-/Applications/factorio.app/Contents/MacOS/factorio}"
TEST_ROOT="$(mktemp -d "${TMPDIR:-/tmp}/bte-stargate-tests.XXXXXX")"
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
RUN="$REPO_DIR/tests/factorio.sh"

mkdir "$BUILD_MODS"
FACTORIO_MODS_DIR="$BUILD_MODS" "$REPO_DIR/make.sh" stargate

PACKAGE="$(printf '%s\n' "$BUILD_MODS"/bte-stargate_*.zip)"
if [[ ! -f "$PACKAGE" ]]; then
  printf 'Stargate package was not created\n' >&2
  exit 1
fi
if unzip -Z1 "$PACKAGE" | grep '/tests/' >/dev/null; then
  printf 'Packaged mod unexpectedly contains tests/\n' >&2
  exit 1
fi

# Replay each snapshot in a private cache so the shared base save stays intact.
replay_saves() {
  local helper="$1" prefix="$2" ticks="$3" marker="$4" phase
  shift 4
  local saves="${BTE_FACTORIO_HOME:-$HOME/Library/Caches/bte-factorio}/write-data/saves" base=base.zip
  if [[ "${BTE_VANILLA:-0}" == 1 ]]; then base=base-vanilla.zip; fi
  for phase in "$@"; do
    mkdir "$TEST_ROOT/$phase"
    mv "$saves/_autosave-$prefix$phase.zip" "$TEST_ROOT/$phase/$base"
    BTE_FACTORIO_HOME="$TEST_ROOT/$phase" "$RUN" run "$ticks" "$PACKAGE" "$helper" | tee "$TEST_ROOT/$phase.log"
    grep -q "$marker: $phase$" "$TEST_ROOT/$phase.log"
  done
}

# The graphics benchmark supplies a player. Only the explicit replay modes write autosaves.
if [[ "${BTE_CUT_REPLAY:-0}" == "1" ]]; then
  prefix="${TEST_ROOT##*/}-"
  cp -R "$ROOT_DIR/tests/mods/bte-stargate-cut-test" "$TEST_ROOT/"
  helper="$TEST_ROOT/bte-stargate-cut-test"
  printf '\nsnapshots.prefix = "%s"\n' "$prefix" >> "$helper/control.lua"
  "$RUN" graphics 1800 "$PACKAGE" "$helper" | tee "$TEST_ROOT/cut.log"
  grep -q 'STARGATE_CUT_REPLAY_PASS: braking' "$TEST_ROOT/cut.log"
  replay_saves "$helper" "$prefix" 1800 STARGATE_CUT_REPLAY_PASS pending braking
  exit 0
fi
HELPER="$ROOT_DIR/tests/mods/bte-stargate-runtime-test"
if [[ "${BTE_RIDER_TEST:-0}" == "1" || "${BTE_RIDER_TEST:-0}" == "replay" ]]; then
  if [[ "$BTE_RIDER_TEST" == "replay" ]]; then
    prefix="${TEST_ROOT##*/}-"
    cp -R "$HELPER" "$TEST_ROOT/"
    HELPER="$TEST_ROOT/bte-stargate-runtime-test"
    printf '\nLimbo.save_prefix = "%s"\n' "$prefix" >> "$HELPER/control.lua"
  fi
  "$RUN" graphics 2800 "$PACKAGE" "$HELPER" | tee "$TEST_ROOT/rider.log"
  grep -q 'STARGATE_RIDER_PASS' "$TEST_ROOT/rider.log"
  # Also with a player: a gate's window stays open when another mod replaces its building.
  if [[ "$BTE_RIDER_TEST" == "1" ]]; then
    "$RUN" graphics 6000 "$PACKAGE" "$ROOT_DIR/tests/mods/bte-stargate-swap-test" | tee "$TEST_ROOT/swap.log"
    grep -q 'STARGATE_SWAP_WINDOW_PASS' "$TEST_ROOT/swap.log"
    grep -q 'STARGATE_SWAP_TEST_PASS' "$TEST_ROOT/swap.log"
  fi
  if [[ "$BTE_RIDER_TEST" == "replay" ]]; then
    replay_saves "$HELPER" "$prefix" 460 STARGATE_RIDER_REPLAY_PASS 6 115 214
  fi
  exit 0
fi

# Each pass runs with Space Age, then in the base game alone (BTE_VANILLA=1, tests/factorio.sh).
for vanilla in 0 1; do
  label="$([[ $vanilla == 1 ]] && echo "base game" || echo "Space Age")"
  # Smoke test of the shipped package alone, added to a fresh save.
  BTE_VANILLA=$vanilla "$RUN" run 120 "$PACKAGE" > "$TEST_ROOT/smoke.log"
  printf 'STARGATE_TEST_PASS: fresh-save smoke test (%s)\n' "$label"

  BTE_VANILLA=$vanilla "$RUN" run 80000 "$PACKAGE" "$HELPER" | tee "$TEST_ROOT/run.log"

  if ! grep -q 'STARGATE_TEST_PASS: filters, exact slots, completion, staged build, replacement, grid snapping, gate pairing, power, circuit, transfer, vehicle and enemy transfer, train transfer, and mining paths completed' "$TEST_ROOT/run.log"; then
    printf 'Stargate runtime test did not emit its pass marker (%s)\n' "$label" >&2
    exit 1
  fi

  BTE_VANILLA=$vanilla "$RUN" run 34000 "$PACKAGE" "$ROOT_DIR/tests/mods/bte-stargate-cost-test" | tee "$TEST_ROOT/cost.log"
  if ! grep -q 'STARGATE_COST_TEST_PASS' "$TEST_ROOT/cost.log"; then
    printf 'Stargate travel cost test did not emit its pass marker (%s)\n' "$label" >&2
    exit 1
  fi

  BTE_VANILLA=$vanilla "$RUN" run 10000 "$PACKAGE" "$ROOT_DIR/tests/mods/bte-stargate-cut-test" | tee "$TEST_ROOT/cut.log"
  if ! grep -q 'STARGATE_CUT_TEST_PASS' "$TEST_ROOT/cut.log"; then
    printf 'Stargate cut train test did not emit its pass marker (%s)\n' "$label" >&2
    exit 1
  fi

  BTE_VANILLA=$vanilla "$RUN" run 12000 "$PACKAGE" "$ROOT_DIR/tests/mods/bte-stargate-swap-test" | tee "$TEST_ROOT/swap.log"
  if ! grep -q 'STARGATE_SWAP_TEST_PASS' "$TEST_ROOT/swap.log"; then
    printf 'Stargate building replacement test did not emit its pass marker (%s)\n' "$label" >&2
    exit 1
  fi
done
printf 'STARGATE_TEST_PASS: all runtime tests\n'

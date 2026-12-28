// Checks that every page's game-data.json still matches the mods' Lua scripts, without Factorio:
// a changed constant fails here until `npm run game-data` regenerates the files. The prototype part
// is checked against a real dump by tests/run-prototype-tests.sh (generate.mjs --check).
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { join } from "node:path";
import { test } from "node:test";
import { EMULATOR, scriptConstants } from "../game-data/generate.mjs";
import { PAGES } from "../game-data/spec.js";

for (const page of PAGES) {
  test(`${page.dir}/game-data.json matches the mod's scripts`, () => {
    const data = JSON.parse(readFileSync(join(EMULATOR, page.dir, "game-data.json"), "utf8"));
    assert.deepEqual(data.scripts, scriptConstants(page), "stale: run `npm run game-data` in tools/html-emulator");
  });
}

test("a constant shared by two source files needs an unambiguous owner", () => {
  const page = PAGES.find((entry) => entry.dir === "stargate");
  assert.ok(page);
  const file = ["stargate/scripts/gate_visuals.lua", "stargate/scripts/transfer.lua"];
  // The gate and the traveler's glow have different fade schedules with the same Lua name.
  const scripts = { gate: { file, names: ["FADE_TICKS"] } };
  assert.throws(() => scriptConstants({ ...page, scripts }), /FADE_TICKS, found 2/);
});

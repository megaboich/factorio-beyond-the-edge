#!/usr/bin/env python3
"""Checks that a live session plays out the same again: ./test.py SAVE (opens the game; leave it alone)."""

import random
import sys
import time

import live

# Everything that moves, exactly: trains, units, and what the gates do.
DIGEST = """local sum, count = 0, 0
for _, s in pairs(game.surfaces) do
  for _, e in pairs(s.find_entities_filtered{type = {"unit", "locomotive", "cargo-wagon", "fluid-wagon", "character", "logistic-robot"}}) do
    count = count + 1
    sum = (sum * 31 + e.position.x * 256 + e.position.y * 65536 + (e.health or 0)) % 1000000007
  end
end
local open = ""
for _, g in pairs(gates()) do open = open .. (g.open and 1 or 0) end
mark("digest " .. count .. " " .. sum .. " " .. open)"""
# A change that a different tick would change differently: every waiting train is sent on its way.
CHANGE = """for _, t in pairs(game.train_manager.get_trains{}) do
  if t.state == defines.train_state.wait_station then t.go_to_station(t.schedule.current % #t.schedule.records + 1) end
end"""


def refused(expected, *args, **kwargs):
    try:
        live.send(*args, **kwargs)
    except live.LiveError as error:
        assert expected in str(error), error
        return
    raise AssertionError(f"{args} was not refused")


def digests(marks):
    return [(m["name"], m["n"]) for m in marks]


def main(save):
    random.seed()
    live.start(save)
    try:
        refused("no command", "dance")
        refused("no surface", "camera", surface="nowhere")
        refused("live:1:", "lua", code="local")
        refused("too long", "lua", code="return string.rep('y', 20000)")
        refused("too long", "lua", code=" " * 5000)
        refused("still not true", "until", code="false", limit=30)

        live.send("play")
        time.sleep(random.random() * 2)
        live.send("lua", code=CHANGE)
        live.send("gui", show=False)
        live.send("camera", surface="nauvis", x=0, y=0, zoom=0.5)
        live.send("camera", x=60, ticks=90)
        time.sleep(random.random() * 3)
        live.send("lua", code=DIGEST)
        live.send("hold")
        assert live.send("state")["holding"]
        before = live.send("state")["tick"]
        live.send("step", timeout=60, ticks=200)
        state = live.send("state")
        assert 200 <= state["tick"] - before <= 210, (before, state)
        assert abs(state["x"] - 60) < 0.01 and state["surface"] == "nauvis", state
        live.send("lua", code=CHANGE)
        live.send("play", speed=3)
        time.sleep(15)
        live.send("play")
        live.send("lua", code=DIGEST)
        time.sleep(random.random() * 3)
        live.send("lua", code=DIGEST)
        marks, everything, world = digests(live.marks()), live.timeline(), live.timeline(live.VIEW)
    finally:
        live.stop()
    assert len(marks) == 3 and len(world) < len(everything)
    assert len({name for name, _ in marks}) == 3, "the digest does not change"
    # A second take may look at another place, but only on the same surface (README.md).
    view = [{"n": n, "cmd": "camera", "args": {"surface": "nauvis", "x": -24, "y": -178, "zoom": 1}}
            for n in [next(e["n"] for e in everything if e["cmd"] == "camera")]]
    elsewhere = sorted(world + view, key=lambda entry: entry["n"])
    for label, items in (("whole session", everything), ("another camera on Nauvis", elsewhere)):
        replay = digests(live.plan(save, items, marks[-1][1] + 60))
        assert replay == marks, f"{label}: {replay} is not {marks}"
        print(f"{label}: {len(items)} commands, the same {len(marks)} digests")
    print("LIVE_TEST_PASS")


if __name__ == "__main__":
    main(sys.argv[1])

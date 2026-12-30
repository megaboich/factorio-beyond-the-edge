#!/usr/bin/env python3
"""Directs a running game: starts a save with the live director mod and sends it commands (README.md)."""

import argparse
import json
import os
from pathlib import Path
import re
import shutil
import signal
import socket
import subprocess
import sys
import time
import uuid

HERE = Path(__file__).resolve().parent
OUT = Path(os.environ.get("LIVE_OUT", HERE / "../../video-demo-output/live")).resolve()
RUN = OUT / "run"
LOG, PID, WRITE = RUN / "factorio.log", RUN / "pid", RUN / "write"
USER_DATA = Path.home() / "Library/Application Support/factorio"
FACTORIO = Path(os.environ.get("FACTORIO_BIN", Path.home() / "Library/Application Support/Steam/steamapps/common/Factorio/"
                               "factorio.app/Contents/MacOS/factorio"))
PORT = int(os.environ.get("LIVE_PORT", 34298))
# A packet of 4,000 bytes arrived in the game and one of 8,000 did not.
LONGEST_COMMAND = 4000
VIEW = ("camera", "follow", "free")


class LiveError(Exception):
    """The game refused a command, or did not answer."""


def running():
    """The game's process ID while it runs."""
    try:
        pid = int(PID.read_text())
        name = subprocess.run(["ps", "-o", "command=", "-p", str(pid)], capture_output=True, text=True).stdout
    except (OSError, ValueError):
        return None
    return pid if "factorio" in name and "<defunct>" not in name else None


def log_error():
    """The log's last error, or an empty string."""
    text = LOG.read_text(errors="replace") if LOG.exists() else ""
    at = max(text.rfind("Error "), text.rfind("non-recoverable error"))
    return "\n" + text[at:at + 800] if at >= 0 else ""


def send(cmd, timeout=10, **args):
    """Runs one command in the game and returns its result. `timeout` None waits for as long as it takes."""
    args = {k: v for k, v in args.items() if v is not None}
    request = json.dumps({"id": uuid.uuid4().hex, "cmd": cmd, "args": args}).encode()
    if len(request) > LONGEST_COMMAND:
        raise LiveError(f"the command is too long: {len(request)} bytes, at most {LONGEST_COMMAND}")
    if not running():
        raise LiveError("no live game is running" + log_error())
    deadline = time.monotonic() + timeout if timeout else None
    with socket.socket(socket.AF_INET, socket.SOCK_DGRAM) as s:
        s.bind(("127.0.0.1", 0))
        s.settimeout(1)
        s.sendto(request, ("127.0.0.1", PORT))
        while True:
            try:
                reply = json.loads(s.recv(65535))
                break
            except socket.timeout:
                if not running():
                    raise LiveError("the game has quit" + log_error())
                if deadline and time.monotonic() > deadline:
                    raise LiveError("no answer: a menu may have paused the game" + log_error())
    if not reply["ok"]:
        raise LiveError(reply.get("result"))
    return reply.get("result")


def write_config(ui_scale, music):
    """The player's own config, windowed, with a write directory of its own. The original is not changed."""
    text = (USER_DATA / "config/config.ini").read_text()
    for section, key, value in (("path", "write-data", WRITE), ("graphics", "full-screen", "false"),
                                ("interface", "ui-scale-mode", "manual-pixels"), ("interface", "custom-ui-scale", ui_scale),
                                ("interface", "hide-achievement-popups", None), ("other", "hide-achievement-popups", "true"),
                                ("debug", "show-fps", "never"),
                                *(() if music else (("sound", "music-volume", "0"),))):
        text = re.sub(rf"(?m)^;? *{key}=.*\n", "", text)
        if value is not None:
            text = re.sub(rf"(?m)^\[{section}\]$", lambda m: f"{m[0]}\n{key}={value}", text, count=1)
    (RUN / "config.ini").write_text(text)


def prepare(timeline, take, mods, ui_scale, music):
    """Fills the run directory. The write directory stays, because it holds the sprite cache and the saves."""
    shutil.rmtree(RUN / "mods", ignore_errors=True)
    director = RUN / "mods/bte-video-director"
    director.mkdir(parents=True)
    WRITE.mkdir(parents=True, exist_ok=True)
    (RUN / "cwd").mkdir(exist_ok=True)
    # Lets the Steam build start by itself, without its prompt about custom arguments.
    (RUN / "cwd/steam_appid.txt").write_text("427520\n")
    enabled = []
    if mods.is_dir():
        for path in [*mods.glob("*.zip"), *mods.glob("*.dat")]:
            shutil.copy(path, RUN / "mods")
        if (mods / "mod-list.json").exists():
            enabled = json.loads((mods / "mod-list.json").read_text())["mods"]
    enabled = [m for m in enabled if m["name"] != "bte-video-director"] + [{"name": "bte-video-director", "enabled": True}]
    (RUN / "mods/mod-list.json").write_text(json.dumps({"mods": enabled}))
    for path in (HERE / "director").iterdir():
        shutil.copy(path, director)
    session = json.dumps({"id": uuid.uuid4().hex, "timeline": timeline, "take": take})
    (director / "session.lua").write_text(f"return [=====[{session}]=====]\n")
    write_config(ui_scale, music)


def find_save(name):
    """A path, or the name of one of the player's saves or of one saved in a live session."""
    for path in (Path(name).expanduser(), USER_DATA / "saves" / f"{name}.zip", WRITE / "saves" / f"{name}.zip",
                 WRITE / "saves" / f"_autosave-{name}.zip"):
        if path.is_file():
            return path.resolve()
    raise LiveError(f"no save {name}")


def read_timeline(path):
    return sorted(json.loads(Path(path).read_text()), key=lambda entry: entry["n"]) if path else []


def start(save, timeline=(), take=None, mods=USER_DATA / "mods", ui_scale="1", size="1920x1080", music=True):
    """Opens the save in a game window and returns once the director is ready."""
    save = find_save(save)
    if subprocess.run(["pgrep", "-f", "MacOS/factorio"], capture_output=True).returncode == 0:
        raise LiveError("Factorio is already running: close it first (or `live.py stop`)")
    prepare(list(timeline), take, Path(mods), ui_scale, music)
    with open(LOG, "w") as log:
        game = subprocess.Popen([FACTORIO, "--config", RUN / "config.ini", "--mod-directory", RUN / "mods",
                                 "--enable-lua-udp", str(PORT), "--window-size", size, "--disable-migration-window",
                                 "--load-game", save], cwd=RUN / "cwd", stdout=log, stderr=subprocess.STDOUT,
                                stdin=subprocess.DEVNULL, start_new_session=True)
    PID.write_text(str(game.pid))
    while "LIVE ready" not in LOG.read_text(errors="replace"):
        if game.poll() is not None or log_error():
            stop()
            raise LiveError("the game did not start" + log_error())
        time.sleep(0.2)


def stop():
    pid = running()
    if pid:
        os.kill(pid, signal.SIGTERM)
        for _ in range(100):
            if not running():
                break
            try:
                os.waitpid(pid, os.WNOHANG)  # Only when this process started it.
            except ChildProcessError:
                pass
            time.sleep(0.1)
        else:
            os.kill(pid, signal.SIGKILL)
    PID.unlink(missing_ok=True)


def entries(kind, log=None):
    """The JSON of the log's "LIVE <kind>" lines, each with its wall-clock time in seconds."""
    found = []
    for line in (log or LOG).read_text(errors="replace").splitlines():
        match = re.match(rf"\s*([\d.]+) .*?LIVE {kind} (\{{.*)", line)
        if match:
            found.append((float(match[1]), json.loads(match[2])))
    return found


def timeline(skip=()):
    """The session's commands so far. JSON has no empty table of its own, so empty arguments can be a list."""
    return [{**e, "args": e["args"] or {}} for _, e in entries("did") if e["cmd"] not in skip]


def write_timeline(path, items):
    Path(path).write_text("[\n" + ",\n".join(json.dumps(e) for e in items) + "\n]\n")


def marks(log=None):
    """The marks with their tick and their seconds after `start` (or after the first mark) by the log's clock."""
    found = entries("mark", log)
    zero = next((t for t, m in found if m["name"] == "start"), found[0][0] if found else 0)
    return [{"name": m["name"], "n": m["n"], "seconds": round(t - zero, 3)} for t, m in found]


def tool(name):
    """A Swift helper from media-posts/tools, built when it is missing or old."""
    source, binary = HERE.parent / f"{name}.swift", OUT / "bin" / name
    if not binary.exists() or binary.stat().st_mtime < source.stat().st_mtime:
        binary.parent.mkdir(parents=True, exist_ok=True)
        subprocess.run(["swiftc", "-O", source, "-o", binary], check=True)
    return binary


def take(name, save, items, first, last, length=None, **options):
    """Plays the timeline from the save and records ticks `first` to `last`, with black around them.

    `length` is the length of the recording in seconds. The default fits a timeline that plays at normal speed."""
    bounds, move = tool("winbounds"), tool("movemouse")
    start(save, items, {"from": first, "to": last}, **options)
    movie = OUT / f"{name}.mov"
    movie.unlink(missing_ok=True)
    recording = None
    try:
        subprocess.run(["osascript", "-e", 'tell application "System Events" to set frontmost of (first process whose '
                        f"unix id is {running()}) to true"], stdout=subprocess.DEVNULL)
        time.sleep(1)
        x, y, w, h = map(int, subprocess.check_output([bounds, "factorio"], text=True).split(","))
        subprocess.run([move, str(x + w + 40), str(y + h // 2)])
        # screencapture writes the movie only when its own time is up: every way to stop it early loses the file.
        length = length or int(last / 60 * 1.1) + 10
        recording = subprocess.Popen(["screencapture", "-v", "-x", "-A", "-V", str(length), "-R",
                                      f"{x},{y + h - 1080},1920,1080", movie], stdin=subprocess.DEVNULL)
        time.sleep(2)
        if recording.poll() is not None:
            raise LiveError("screencapture did not start: check the Screen Recording permission")
        send("play")
        while not any(m["name"] == "end" for _, m in entries("mark")):
            if recording.poll() is not None:
                raise LiveError(f"the recording ended before the take: use a longer --length than {length}")
            if not running() or log_error():
                raise LiveError("the take stopped before its end" + log_error())
            time.sleep(0.2)
        recording.wait()
    finally:
        if recording and recording.poll() is None:
            recording.kill()
        stop()
    if not movie.exists():
        raise LiveError("screencapture wrote no movie")
    shutil.copy(LOG, OUT / f"{name}.log")
    (OUT / f"{name}.marks.json").write_text(json.dumps(marks(), indent=1) + "\n")
    return movie


def plan(save, items, ticks, mods=USER_DATA / "mods"):
    """Plays the timeline without a window, as fast as the Mac can, and returns the marks."""
    save = find_save(save)
    if running():
        raise LiveError("a live game is running: stop it first")
    prepare(list(items), None, Path(mods), "1", True)
    with open(LOG, "w") as log:
        subprocess.run([FACTORIO, "--config", RUN / "config.ini", "--mod-directory", RUN / "mods", "--benchmark", save,
                        "--benchmark-ticks", str(ticks), "--benchmark-runs", "1"], cwd=RUN / "cwd", stdout=log,
                       stderr=subprocess.STDOUT)
    if "LIVE ready" not in LOG.read_text(errors="replace") or log_error():
        raise LiveError("the run failed" + log_error())
    return marks()


def wait_for(path):
    """Waits until the game has finished writing a file."""
    size = -1
    for _ in range(300):
        now = path.stat().st_size if path.exists() else -1
        if now > 0 and now == size:
            return path
        size = now
        time.sleep(0.2)
    raise LiveError(f"{path} was not written")


def shot(name, gui=False):
    path = WRITE / "script-output/live" / f"{name}.png"
    path.unlink(missing_ok=True)
    send("shot", name=name, gui=gui)
    return wait_for(path)


def save_game(name):
    path = WRITE / "saves" / f"_autosave-{name}.zip"
    path.unlink(missing_ok=True)
    send("save", timeout=60, name=name)
    return wait_for(path)


def parser():
    top = argparse.ArgumentParser(description=__doc__)
    sub = top.add_subparsers(dest="cmd", required=True, metavar="COMMAND")

    def add(name, text):
        return sub.add_parser(name, help=text, description=text)

    p = add("start", "open a save for live commands")
    p.add_argument("save")
    p.add_argument("--timeline", help="play this timeline first")
    p = add("take", "play a timeline from its save and record it")
    p.add_argument("name")
    p.add_argument("save")
    p.add_argument("timeline")
    p.add_argument("--from", dest="first", type=int, default=60, help="tick the picture starts (default 60)")
    p.add_argument("--to", dest="last", type=int, required=True, help="tick the picture ends")
    p.add_argument("--length", type=int, help="seconds to record; set it if the timeline changes the game's speed")
    p.add_argument("--music", action="store_true", help="record the game's music too")
    p = add("plan", "play a timeline without a window and print its marks")
    p.add_argument("save")
    p.add_argument("timeline")
    p.add_argument("--ticks", type=int, required=True)
    for name in ("start", "take", "plan"):
        sub.choices[name].add_argument("--mods", default=USER_DATA / "mods", type=Path, help="mod directory (default: yours)")
    for name in ("start", "take"):
        sub.choices[name].add_argument("--ui-scale", default="1")

    p = add("timeline", "write the session's commands to a file")
    p.add_argument("file")
    p.add_argument("--skip", nargs="+", default=[], metavar="CMD", help='leave commands out ("view": every camera command)')
    add("marks", "print the marks so far")
    add("stop", "close the game")

    add("state", "print the tick, the speed, and what the picture shows")
    add("gates", "list the Stargates")
    add("trains", "list the trains").add_argument("--surface")
    p = add("camera", "move the camera; what is left out stays as it is now")
    p.add_argument("surface", nargs="?")
    p.add_argument("x", nargs="?", type=float)
    p.add_argument("y", nargs="?", type=float)
    p.add_argument("--zoom", type=float)
    p.add_argument("--ticks", type=int, help="ease there over this many ticks (default: cut)")
    p = add("follow", "follow a train, or the character")
    p.add_argument("train", nargs="?", type=int)
    p.add_argument("--zoom", type=float)
    p.add_argument("--ticks", type=int)
    p.add_argument("--lead", type=float, help="aim this many ticks ahead (default 20)")
    add("watch", "log what gates and trains do from now on")
    add("events", "print what `watch` has logged so far")
    p = add("walk", "walk the character through points, on lines at multiples of 45 degrees")
    p.add_argument("points", nargs="+", type=lambda text: [float(v) for v in text.split(",")], metavar="X,Y")
    add("free", "give the camera back to the player")
    add("gui", "show or hide the game's GUI").add_argument("on", choices=("show", "hide"))
    add("black", "cover the picture").add_argument("on", choices=("on", "off"))
    add("mark", "log a named moment").add_argument("name")
    p = add("lua", "run Lua code in the game and print what it returns")
    p.add_argument("code", help="the code, or @FILE")
    add("hold", "slow the game down almost to a stop")
    add("play", "run at normal speed").add_argument("--speed", type=float)
    p = add("step", "run this many ticks, then hold")
    p.add_argument("ticks", type=int)
    p.add_argument("--speed", type=float)
    p = add("until", "run until a Lua expression is true")
    p.add_argument("code")
    p.add_argument("--hold", action="store_true", help="then hold")
    p.add_argument("--name", help="then log a mark")
    p.add_argument("--limit", type=int, help="give up and hold after this many ticks")
    p.add_argument("--speed", type=float)
    p = add("shot", "take a screenshot of the picture")
    p.add_argument("name")
    p.add_argument("--gui", action="store_true")
    add("save", "save the game to the live session's saves").add_argument("name")
    return top


def main():
    args = vars(parser().parse_args())
    cmd = args.pop("cmd")
    if cmd in ("gui", "black"):
        args = {"show": args["on"] == "show"} if cmd == "gui" else {"on": args["on"] == "on"}
    if args.get("code", "").startswith("@"):
        args["code"] = Path(args["code"][1:]).read_text()
    if cmd == "start":
        result = start(args["save"], read_timeline(args["timeline"]), mods=args["mods"], ui_scale=args["ui_scale"])
    elif cmd == "take":
        result = take(args["name"], args["save"], read_timeline(args["timeline"]), args["first"], args["last"], args["length"],
                      mods=args["mods"], ui_scale=args["ui_scale"], music=args["music"])
    elif cmd == "plan":
        result = plan(args["save"], read_timeline(args["timeline"]), args["ticks"], args["mods"])
    elif cmd == "timeline":
        skip = [c for name in args["skip"] for c in (VIEW if name == "view" else (name,))]
        items = timeline(skip)
        write_timeline(args["file"], items)
        result = f"{len(items)} commands"
    elif cmd == "marks":
        result = marks()
    elif cmd == "events":
        result = [event for _, event in entries("event")]
    elif cmd == "stop":
        result = stop()
    elif cmd == "shot":
        result = shot(**args)
    elif cmd == "save":
        result = save_game(**args)
    else:
        result = send(cmd, timeout=None if cmd in ("step", "until") else 10, **args)
    if isinstance(result, list):
        print("\n".join(json.dumps(item) for item in result))
    elif result is not None:
        print(result if isinstance(result, (str, Path)) else json.dumps(result))


if __name__ == "__main__":
    try:
        main()
    except LiveError as error:
        sys.exit(f"live: {error}")

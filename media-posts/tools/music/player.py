#!/usr/bin/env python3
"""Serves a page to listen to the music of Factorio and mark parts of it for a video (README.md)."""

import argparse
from concurrent.futures import ThreadPoolExecutor
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
import json
import os
from pathlib import Path
import re
import shutil
import socket
import subprocess
import sys

HERE = Path(__file__).resolve().parent
CACHE = HERE.parents[1] / "video-demo-output/music/tracks.json"
STEAM = Path.home() / "Library/Application Support/Steam/steamapps/common/Factorio/factorio.app/Contents/data"
FFMPEG = shutil.which("ffmpeg") or "/opt/homebrew/opt/ffmpeg-full/bin/ffmpeg"
BARS = 300
QUIET = -50  # LUFS
SHORTEST = 60  # seconds


def find_tracks(data):
    """The tracks of the game as (group, name, file). Pieces of a track are in folders of their own.

    Their names include the folders, because planets have pieces with the same name.
    """
    folders = [("Base game", data / "base/sound/ambient")]
    folders += [(folder.name.capitalize(), folder) for folder in sorted(data.glob("space-age/sound/ambient/*/"))]
    return [(group, path.stem if path.parent == folder else f"{folder.name}/{path.relative_to(folder).with_suffix('')}", path)
            for group, folder in folders for path in sorted(folder.glob("**/*.ogg"))]


def measure(track):
    """The length of a track, and its loudness over time as the heights of the bars, in percent."""
    group, name, path = track
    log = subprocess.run([FFMPEG, "-hide_banner", "-i", path, "-af", "ebur128", "-f", "null", "-"],
                         capture_output=True, text=True, check=True).stderr
    # One value every 0.1 s. It is "nan" or "-inf" in silence.
    values = [max(QUIET, float(v)) if v[-1].isdigit() else QUIET for v in re.findall(r" M:\s*(-?[\d.]+|-?nan|-?inf)", log)]
    step = max(1, len(values) / BARS)
    bars = [max(values[int(i * step):int((i + 1) * step)]) for i in range(int(len(values) / step))]
    hours, minutes, seconds = re.search(r"Duration: (\d+):(\d+):([\d.]+)", log).groups()
    return {"group": group, "name": name, "seconds": round(int(hours) * 3600 + int(minutes) * 60 + float(seconds)),
            "bars": [max(3, round(100 + (v - max(bars, default=0)) * 3.2)) for v in bars]}


def measured(tracks):
    """Measures the tracks, or takes the result of an earlier run if the files are the same."""
    files = [[name, str(path), path.stat().st_size] for _, name, path in tracks]
    if CACHE.exists():
        cache = json.loads(CACHE.read_text())
        if cache["files"] == files:
            return cache["tracks"]
    print(f"Measuring {len(tracks)} tracks. This happens only once.", flush=True)
    with ThreadPoolExecutor(os.cpu_count()) as pool:
        result = list(pool.map(measure, tracks))
    CACHE.parent.mkdir(parents=True, exist_ok=True)
    CACHE.write_text(json.dumps({"files": files, "tracks": result}))
    return result


def handler(page, files):
    class Handler(BaseHTTPRequestHandler):
        protocol_version = "HTTP/1.1"

        def do_GET(self):
            if self.path == "/":
                self.reply(200, "text/html; charset=utf-8", page)
            elif self.path in files:
                self.track(files[self.path])
            else:
                self.reply(404, "text/plain", b"not found")

        def reply(self, code, kind, body, **headers):
            self.send_response(code)
            self.send_header("Content-Type", kind)
            self.send_header("Content-Length", str(len(body)))
            for name, value in headers.items():
                self.send_header(name.replace("_", "-"), value)
            self.end_headers()
            self.wfile.write(body)

        def track(self, path):
            """Browsers can jump in a track only if the server answers requests for a part of the file."""
            data = path.read_bytes()
            asked = re.fullmatch(r"bytes=(\d+)-(\d*)", self.headers.get("Range", ""))
            if not asked:
                return self.reply(200, "audio/ogg", data, Accept_Ranges="bytes")
            first, last = int(asked[1]), min(int(asked[2] or len(data)), len(data) - 1)
            if first > last:
                return self.reply(416, "text/plain", b"", Content_Range=f"bytes */{len(data)}")
            self.reply(206, "audio/ogg", data[first:last + 1], Accept_Ranges="bytes",
                       Content_Range=f"bytes {first}-{last}/{len(data)}")

        def handle(self):
            try:
                super().handle()
            except (BrokenPipeError, ConnectionResetError):
                pass  # The browser stops a download when another track is chosen.

        def log_message(self, *args):
            pass

    return Handler


def address():
    """The address of this computer in the local network."""
    with socket.socket(socket.AF_INET, socket.SOCK_DGRAM) as probe:
        probe.connect(("192.0.2.1", 1))  # Sends nothing.
        return probe.getsockname()[0]


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--data", type=Path, default=os.environ.get("FACTORIO_DATA", STEAM), help="the game's data directory")
    parser.add_argument("--port", type=int, default=8765)
    parser.add_argument("--lan", action="store_true", help="let other devices in the local network open the page")
    parser.add_argument("--all", action="store_true", help="also list ambience, short tracks, and pieces of tracks")
    args = parser.parse_args()
    tracks = find_tracks(args.data)
    if not tracks:
        sys.exit(f"no music in {args.data}: set FACTORIO_DATA")
    shown = [t for t in measured(tracks) if args.all or
             t["seconds"] >= SHORTEST and "/" not in t["name"] and "world-ambience" not in t["name"]]
    page = (HERE / "player.html").read_text().replace("/* TRACKS */ []", json.dumps(shown)).encode()
    server = ThreadingHTTPServer(("0.0.0.0" if args.lan else "127.0.0.1", args.port),
                                 handler(page, {f"/tracks/{name}.ogg": path for _, name, path in tracks}))
    print(f"{len(shown)} tracks: http://{address() if args.lan else 'localhost'}:{args.port}/", flush=True)
    try:
        server.serve_forever()
    except KeyboardInterrupt:
        pass


if __name__ == "__main__":
    main()

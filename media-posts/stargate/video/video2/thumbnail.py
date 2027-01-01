#!/usr/bin/env python3
"""Builds the YouTube thumbnail of the trailer (thumbnail.jpg, 1280x720) from a screenshot of the opening burst.

`./record.sh photos` takes the screenshots first. The title has the style of the first video's thumbnail.

    ./thumbnail.py
"""
import sys
from pathlib import Path

from PIL import Image

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parent / "video1"))
import thumbnail  # noqa: E402  the one in video1

TICK = 580  # the burst is at full size, with biters on all sides
LEFT, TOP, WIDTH = 120, 300, 3040

photo = Image.open(thumbnail.OUT / "photos" / f"burst-{TICK}.png").convert("RGB")
photo = photo.crop((LEFT, TOP, LEFT + WIDTH, TOP + WIDTH * 9 // 16)).resize((1280, 720), Image.LANCZOS)
photo = photo.point(lambda v: round(255 * (v / 255) ** 0.72))  # brighter biters, and the foam keeps its detail
thumbnail.finish(photo, ["KAWOOSH, BITERS,", "TRAINS, OF COURSE"], HERE / "thumbnail.jpg", dark=225, reach=0.72, light=0.3)

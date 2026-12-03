"""Check the shipped fog at the projected vat lids, independently of lamp and fan motion."""
import math
import re
import statistics
import subprocess
from pathlib import Path

sheet = Path(__file__).resolve().parents[3] / 'spacelab/graphics/entity/growth-facility/growth-facility-glow-mist.png'
meta = sheet.with_suffix('.lua').read_text()
w, h, dx, dy, cols = map(float, re.findall(r'[-\d.]+', meta.split('return')[1]))
w, h, cols = int(w), int(h), int(cols)
alpha = subprocess.check_output(['ffmpeg', '-v', 'error', '-i', str(sheet), '-vf', 'alphaextract', '-pix_fmt', 'gray', '-f', 'rawvideo', '-'])
ranges = []
for row, count in enumerate([3, 4, 5, 4, 3]):
    for k in range(count):
        x = (k - (count - 1) / 2) * 1.49
        z = (row - 2) * 1.49 * math.sqrt(3) / 2
        y = z - (0.6 + 1.36 * 1.02) / math.tan(math.radians(50))
        samples = []
        # A patch on the lid, away from its central pipe; 6 half-res sheet pixels = 6 game pixels.
        for frame in range(16):
            left = round(w / 2 + (x - dx) * 32) + 2 + frame % cols * w
            top = round(h / 2 + (y - dy) * 32) - 3 + frame // cols * h
            samples.append(sum(sum(alpha[j*w*cols+left:j*w*cols+left+6]) for j in range(top, top+6)) / 36)
        ranges.append(max(samples) - min(samples))
print('Fog brightness swing across the 19 lids (0–255):', [round(r) for r in ranges])
assert statistics.median(ranges) >= 18 and min(ranges) >= 6, 'Fog looks stationary across the vat lids'

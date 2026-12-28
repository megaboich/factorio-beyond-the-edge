// A GIF palette that keeps small vivid parts, such as colored trim on a gray building: k-means over the
// recording's colors, where a color counts by the square root of its pixels, and more the more vivid it is.
// ffmpeg's palettegen goes by pixels alone and averages such parts into their surroundings.

const COLORS = 255; // the 256th entry stays transparent, for the unchanged parts of a frame
const ROUNDS = 30;

/**
 * @param {number[][]} bins [red sum, green sum, blue sum, pixels] of each group of similar colors
 * @returns {Buffer} 16 x 16 RGBA pixels, as ffmpeg's paletteuse takes them
 */
export function vividPalette(bins) {
  const colors = bins.map(([r, g, b, n]) => {
    const c = [r / n, g / n, b / n];
    return { c, weight: Math.sqrt(n) * (1 + (Math.max(...c) - Math.min(...c)) / 40) };
  });
  // Start from evenly spaced steps through the total weight, along the brightness.
  colors.sort((p, q) => p.c[0] + p.c[1] + p.c[2] - q.c[0] - q.c[1] - q.c[2]);
  const total = colors.reduce((sum, { weight }) => sum + weight, 0);
  let centers = [], passed = 0;
  for (const { c, weight } of colors) {
    passed += weight;
    while (centers.length < COLORS && passed >= (centers.length + 0.5) * total / COLORS) centers.push(c);
  }
  for (let round = 0; round < ROUNDS; round++) {
    const sums = centers.map(() => [0, 0, 0, 0]);
    for (const { c, weight } of colors) {
      let best = 0, distance = Infinity;
      for (let i = 0; i < centers.length; i++) {
        const k = centers[i], d = (c[0] - k[0]) ** 2 + (c[1] - k[1]) ** 2 + (c[2] - k[2]) ** 2;
        if (d < distance) { distance = d; best = i; }
      }
      const s = sums[best];
      for (let i = 0; i < 3; i++) s[i] += c[i] * weight;
      s[3] += weight;
    }
    centers = centers.map((k, i) => sums[i][3] ? sums[i].slice(0, 3).map((v) => v / sums[i][3]) : k);
  }
  const palette = Buffer.alloc(256 * 4);
  centers.forEach((c, i) => palette.set([...c.map(Math.round), 255], i * 4));
  return palette;
}

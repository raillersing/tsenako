// Générateur d'icônes PWA Tsenako — encodeur PNG minimal (zlib natif, zéro dépendance).
import { deflateSync } from 'zlib';
import { writeFileSync } from 'fs';

const table = Array.from({ length: 256 }, (_, n) => {
  let c = n;
  for (let k = 0; k < 8; k++) c = c & 1 ? 0xedb88320 ^ (c >>> 1) : c >>> 1;
  return c >>> 0;
});
function crc32(buf) {
  let c = 0xffffffff;
  for (const b of buf) c = table[(c ^ b) & 0xff] ^ (c >>> 8);
  return (c ^ 0xffffffff) >>> 0;
}
function chunk(type, data) {
  const len = Buffer.alloc(4);
  len.writeUInt32BE(data.length);
  const body = Buffer.concat([Buffer.from(type, 'ascii'), data]);
  const crc = Buffer.alloc(4);
  crc.writeUInt32BE(crc32(body));
  return Buffer.concat([len, body, crc]);
}
function png(w, h, rgba) {
  const ihdr = Buffer.alloc(13);
  ihdr.writeUInt32BE(w, 0);
  ihdr.writeUInt32BE(h, 4);
  ihdr[8] = 8; ihdr[9] = 6; // 8-bit RGBA
  const raw = Buffer.alloc((w * 4 + 1) * h);
  for (let y = 0; y < h; y++) {
    raw[y * (w * 4 + 1)] = 0;
    rgba.copy(raw, y * (w * 4 + 1) + 1, y * w * 4, (y + 1) * w * 4);
  }
  return Buffer.concat([
    Buffer.from([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]),
    chunk('IHDR', ihdr),
    chunk('IDAT', deflateSync(raw, { level: 9 })),
    chunk('IEND', Buffer.alloc(0)),
  ]);
}

const BG = [14, 59, 38, 255]; // #0e3b26
const GLYPH = [198, 242, 78, 255]; // #c6f24e

function draw(size, maskable) {
  const buf = Buffer.alloc(size * size * 4, 0);
  const set = (x, y, c) => {
    const i = (y * size + x) * 4;
    buf[i] = c[0]; buf[i + 1] = c[1]; buf[i + 2] = c[2]; buf[i + 3] = c[3];
  };
  for (let y = 0; y < size; y++) for (let x = 0; x < size; x++) set(x, y, BG);

  const frac = (f) => Math.round(size * f);
  // T : barre horizontale + fût vertical, glyph confiné à ~50% du centre (maskable-safe)
  const barY0 = frac(maskable ? 0.34 : 0.30), barY1 = frac(maskable ? 0.44 : 0.42);
  const barX0 = frac(maskable ? 0.30 : 0.26), barX1 = frac(maskable ? 0.70 : 0.74);
  const legX0 = frac(maskable ? 0.455 : 0.445), legX1 = frac(maskable ? 0.545 : 0.555);
  const legY1 = frac(maskable ? 0.68 : 0.74);
  for (let y = barY0; y < barY1; y++) for (let x = barX0; x < barX1; x++) set(x, y, GLYPH);
  for (let y = barY0; y < legY1; y++) for (let x = legX0; x < legX1; x++) set(x, y, GLYPH);
  return png(size, size, buf);
}

for (const s of [192, 512]) {
  writeFileSync(`public/icon-${s}.png`, draw(s, false));
  writeFileSync(`public/icon-maskable-${s}.png`, draw(s, true));
}
console.log('icons ok');

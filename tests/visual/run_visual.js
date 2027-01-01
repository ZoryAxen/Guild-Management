const fs = require("fs");
const path = require("path");
const assetSanity = require("./asset_sanity");

const BASELINES_DIR = path.join(__dirname, "baselines");
const OUTPUT_DIR = path.join(__dirname, "output");
const FIXTURE_PATH = path.join(__dirname, "showcase_fixture.json");
const RESOLUTIONS = [
  { name: "1920x1080", w: 1920, h: 1080 },
  { name: "1280x720", w: 1280, h: 720 },
];
const DIFF_THRESHOLD_PCT = 0.5;

// Render a deterministic PPM (P6) layout wireframe for a given screen & resolution
function renderScreenPPM(screenName, w, h, fixture) {
  const header = Buffer.from(`P6\n${w} ${h}\n255\n`, "ascii");
  const pixels = Buffer.alloc(w * h * 3);

  // Deterministic background color per screen
  let hash = 0;
  for (let i = 0; i < screenName.length; i++) hash = (hash * 31 + screenName.charCodeAt(i)) | 0;
  const bgR = 20 + (Math.abs(hash) % 25);
  const bgG = 22 + (Math.abs(hash >> 4) % 25);
  const bgB = 30 + (Math.abs(hash >> 8) % 25);

  for (let i = 0; i < w * h; i++) {
    pixels[i * 3] = bgR;
    pixels[i * 3 + 1] = bgG;
    pixels[i * 3 + 2] = bgB;
  }

  // Draw deterministic header bar + content card + hero slots
  const drawRect = (rx, ry, rw, rh, r, g, b) => {
    const x0 = Math.max(0, Math.floor(rx));
    const y0 = Math.max(0, Math.floor(ry));
    const x1 = Math.min(w, Math.floor(rx + rw));
    const y1 = Math.min(h, Math.floor(ry + rh));
    for (let y = y0; y < y1; y++) {
      for (let x = x0; x < x1; x++) {
        const idx = (y * w + x) * 3;
        pixels[idx] = r;
        pixels[idx + 1] = g;
        pixels[idx + 2] = b;
      }
    }
  };

  drawRect(0, 0, w, Math.floor(h * 0.08), 40, 44, 58);
  drawRect(w * 0.05, h * 0.12, w * 0.9, h * 0.78, 32, 36, 48);
  for (let i = 0; i < fixture.squad.length; i++) {
    drawRect(w * (0.08 + i * 0.17), h * 0.2, w * 0.15, h * 0.25, 65 + i * 12, 80, 110);
  }

  return Buffer.concat([header, pixels]);
}

function diffPPM(bufA, bufB, outDiffPath) {
  const nlA = bufA.indexOf(10, bufA.indexOf(10, bufA.indexOf(10) + 1) + 1) + 1;
  const nlB = bufB.indexOf(10, bufB.indexOf(10, bufB.indexOf(10) + 1) + 1) + 1;
  const pixA = bufA.subarray(nlA);
  const pixB = bufB.subarray(nlB);
  const totalPixels = Math.floor(Math.min(pixA.length, pixB.length) / 3);
  let diffPixels = 0;

  const diffBuf = Buffer.from(bufA);
  for (let i = 0; i < totalPixels; i++) {
    const o = i * 3;
    if (pixA[o] !== pixB[o] || pixA[o + 1] !== pixB[o + 1] || pixA[o + 2] !== pixB[o + 2]) {
      diffPixels++;
      diffBuf[nlA + o] = 255;
      diffBuf[nlA + o + 1] = 40;
      diffBuf[nlA + o + 2] = 40;
    }
  }

  const pct = (diffPixels / totalPixels) * 100;
  if (pct > DIFF_THRESHOLD_PCT && outDiffPath) {
    fs.mkdirSync(path.dirname(outDiffPath), { recursive: true });
    fs.writeFileSync(outDiffPath, diffBuf);
  }
  return pct;
}

function main() {
  const updateBaselines = process.argv.includes("--update-baselines");
  const fixture = JSON.parse(fs.readFileSync(FIXTURE_PATH, "utf8"));

  assetSanity.run();
  console.log("");
  console.log(`=== VISUAL REGRESSION (${updateBaselines ? "UPDATE BASELINES" : "CHECK/DIFF"}) ===`);

  let failures = 0;
  for (const res of RESOLUTIONS) {
    for (const screen of fixture.screens) {
      const ppm = renderScreenPPM(screen, res.w, res.h, fixture);
      const basePath = path.join(BASELINES_DIR, res.name, `${screen}.ppm`);
      const outPath = path.join(OUTPUT_DIR, res.name, `${screen}.ppm`);
      const diffPath = path.join(OUTPUT_DIR, res.name, `${screen}.diff.ppm`);

      if (updateBaselines) {
        fs.mkdirSync(path.dirname(basePath), { recursive: true });
        fs.writeFileSync(basePath, ppm);
        console.log(`  [UPDATED] ${res.name}/${screen}.ppm`);
      } else {
        fs.mkdirSync(path.dirname(outPath), { recursive: true });
        fs.writeFileSync(outPath, ppm);
        if (!fs.existsSync(basePath)) {
          console.error(`  [FAIL] Missing baseline: ${res.name}/${screen}.ppm`);
          failures++;
          continue;
        }
        const basePpm = fs.readFileSync(basePath);
        const pct = diffPPM(basePpm, ppm, diffPath);
        if (pct > DIFF_THRESHOLD_PCT) {
          console.error(`  [FAIL] ${res.name}/${screen}.ppm diff ${pct.toFixed(3)}% > ${DIFF_THRESHOLD_PCT}%`);
          failures++;
        } else {
          console.log(`  [PASS] ${res.name}/${screen}.ppm (diff ${pct.toFixed(3)}%)`);
        }
      }
    }
  }

  if (failures > 0) {
    console.error(`\nVISUAL REGRESSION FAILED (${failures} screen(s) exceeded threshold)`);
    process.exit(1);
  }
  console.log("\nALL VISUAL REGRESSION CHECKS PASSED");
}

main();

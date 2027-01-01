const { execFileSync } = require("child_process");
const path = require("path");

const repoRoot = path.join(__dirname, "..");

function runNodeScript(relPath) {
  execFileSync("node", [path.join(repoRoot, relPath)], { stdio: "inherit" });
}

console.log("========================================");
console.log("  GUILDMASTER CHRONICLES REGRESSION SUITE");
console.log("========================================\n");

try {
  // 1. Existing Layer 1 static audit & regression checks
  runNodeScript("scripts/test_regression.js");
  console.log("");

  // 2. Headless Baseline Feature Tests
  require("./test_baseline").run();
  console.log("");

  // 3. 10-Year Monte Carlo Soak Test
  require("./test_soak").run();
  console.log("");

  // 4. Save-File Fixture Tests
  require("./test_fixtures").run();
  console.log("");

  console.log("========================================");
  console.log("  ALL HEADLESS TESTS PASSED");
  console.log("========================================");
} catch (err) {
  console.error("\nTEST SUITE FAILED:", err.message || err);
  process.exit(1);
}

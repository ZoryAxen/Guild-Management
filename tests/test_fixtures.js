const assert = require("assert");
const fs = require("fs");
const path = require("path");
const { CONFIG, getYearAndDay } = require("./lib/sim");

function validateFixture(filePath) {
  const raw = fs.readFileSync(filePath, "utf8");
  const data = JSON.parse(raw);

  assert.strictEqual(data.SchemaVersion, 2, "Expected SchemaVersion 2");
  assert.ok(typeof data.GuildName === "string" && data.GuildName.length > 0, "Invalid GuildName");
  assert.ok(Number.isFinite(data.Gold) && data.Gold >= 0, "Invalid Gold");
  assert.ok(Number.isInteger(data.CurrentDay) && data.CurrentDay >= 1, "Invalid CurrentDay");

  const yd = getYearAndDay(data.CurrentDay);
  assert.ok(yd.year >= 1 && yd.day >= 1 && yd.day <= CONFIG.DAYS_PER_YEAR, "Invalid calendar state");

  assert.ok(data.Roster && typeof data.Roster === "object", "Missing Roster");
  for (const [id, adv] of Object.entries(data.Roster)) {
    assert.strictEqual(id, adv.Id);
    for (const statVal of Object.values(adv.Stats)) {
      assert.ok(statVal >= CONFIG.STAT_MIN && statVal <= CONFIG.STAT_MAX, `Stat out of 1-20 range: ${statVal}`);
    }
    assert.ok(adv.Hp >= 0 && adv.Hp <= adv.MaxHp, "Invalid Hp");
    assert.strictEqual(adv.AssignedExpeditionId, null, "Saved roster should not have stale expedition lock");
  }

  assert.ok(Array.isArray(data.Inventory), "Inventory must be an array");
}

function run() {
  console.log("=== SAVE-FILE FIXTURE TESTS ===");
  const fixturesDir = path.join(__dirname, "fixtures");
  const files = ["mid_year_save.json", "post_combat_injured_save.json"];
  for (const f of files) {
    validateFixture(path.join(fixturesDir, f));
    console.log(`  [PASS] Loaded & validated ${f}`);
  }
  return files.length;
}

if (require.main === module) {
  run();
}

module.exports = { run };

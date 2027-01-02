const assert = require("assert");
const {
  CONFIG,
  createInitialState,
  getYearAndDay,
  advanceDay,
  scoutMarketListing,
  buyArmoryItem,
  sellInventoryItem,
  sanitizeFormation,
  runExpedition,
} = require("./lib/sim");

function run() {
  let passed = 0;
  const test = (name, fn) => {
    fn();
    console.log(`  [PASS] ${name}`);
    passed++;
  };

  console.log("=== BASELINE SEEDED FEATURE TESTS ===");

  test("Determinism: identical seeds produce identical initial state", () => {
    const a = createInitialState(42);
    const b = createInitialState(42);
    assert.deepStrictEqual(a.Roster.adv_1.Stats, b.Roster.adv_1.Stats);
    assert.strictEqual(a.Roster.adv_1.WeeklyWage, b.Roster.adv_1.WeeklyWage);
  });

  test("Calendar advancement & Years/Days rollover (120-day year)", () => {
    const st = createInitialState(100);
    for (let i = 0; i < CONFIG.DAYS_PER_YEAR; i++) {
      advanceDay(st);
    }
    const yd = getYearAndDay(st.CurrentDay);
    assert.strictEqual(st.CurrentDay, 121);
    assert.strictEqual(yd.year, 2);
    assert.strictEqual(yd.day, 1);
  });

  test("Weekly wages/upkeep deducted on day 7", () => {
    const st = createInitialState(100);
    const startGold = st.Gold;
    let totalWages = 0;
    for (let i = 0; i < 6; i++) {
      const res = advanceDay(st);
      totalWages += res.wagesPaid;
    }
    assert.ok(totalWages > 0, "Wages should be paid on day 7");
    assert.strictEqual(st.Gold, startGold - totalWages);
  });

  test("Scouting reveal unlocks hidden potential", () => {
    const st = createInitialState(100);
    const res = scoutMarketListing(st, "mkt_1");
    assert.strictEqual(res.ok, true);
    assert.strictEqual(st.MarketListings[0].Scouted, true);
    assert.strictEqual(res.potential, "A");
  });

  test("Market buy & sell updates gold and inventory", () => {
    const st = createInitialState(100);
    const goldBefore = st.Gold;
    const buyRes = buyArmoryItem(st, "arm_1");
    assert.strictEqual(buyRes.ok, true);
    assert.strictEqual(st.Gold, goldBefore - 250);

    const sellRes = sellInventoryItem(st, buyRes.item.Id);
    assert.strictEqual(sellRes.ok, true);
    assert.strictEqual(st.Gold, goldBefore - 250 + 125);
  });

  test("Retreat behavior triggers when HP drops below threshold", () => {
    const st = createInitialState(777);
    st.Roster.adv_1.Hp = 40; // drops below 50% without hitting 0 HP
    const res = runExpedition(st, ["adv_1", "adv_2"], { retreatHpPct: 50 });
    assert.strictEqual(res.ok, true);
    assert.strictEqual(res.outcome, "Retreat");
    assert.strictEqual(st.Roster.adv_1.AssignedExpeditionId, null);
  });

  test("Deathblow/permadeath & Defeat gear destruction invariant", () => {
    const st = createInitialState(999);
    const invBefore = st.Inventory.length;
    st.Roster.adv_1.Equipment.Weapon = { Id: "eq_1", Name: "Relic Sword", Slot: "Weapon", Value: 500, Power: 20 };
    const res = runExpedition(st, ["adv_1"], { forceLethal: true });
    assert.strictEqual(res.ok, true);
    assert.strictEqual(res.outcome, "Defeat");
    assert.strictEqual(st.Roster.adv_1.Alive, false);
    assert.strictEqual(st.Roster.adv_1.Equipment.Weapon, null);
    assert.strictEqual(st.Inventory.length, invBefore, "Defeat must destroy party gear");
  });

  test("4-hero party cap rejects 5-hero squad and accepts 4-hero squad", () => {
    const st = createInitialState(505);
    const res5 = runExpedition(st, ["adv_1", "adv_2", "adv_3", "adv_4", "adv_5"]);
    assert.strictEqual(res5.ok, false);
    const res4 = runExpedition(st, ["adv_1", "adv_2", "adv_3", "adv_4"]);
    assert.strictEqual(res4.ok, true);
  });

  test("Formation cap enforces 2 Frontline / 2 Backline for 4-hero squad", () => {
    const st = createInitialState(606);
    const form = sanitizeFormation(st, ["adv_1", "adv_2", "adv_3", "adv_4"], {
      adv_1: "Front",
      adv_2: "Front",
      adv_3: "Front",
      adv_4: "Front",
    });
    const rows = Object.values(form);
    const front = rows.filter((r) => r === "Front").length;
    const back = rows.filter((r) => r === "Back").length;
    assert.strictEqual(front, 2);
    assert.strictEqual(back, 2);
  });

  return passed;
}

if (require.main === module) {
  run();
}

module.exports = { run };

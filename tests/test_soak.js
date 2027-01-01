const assert = require("assert");
const {
  CONFIG,
  createInitialState,
  makeAdventurer,
  advanceDay,
  scoutMarketListing,
  sellInventoryItem,
  runExpedition,
} = require("./lib/sim");

function assertValidState(state) {
  assert.ok(Number.isFinite(state.Gold) && state.Gold >= 0, `Invalid Gold: ${state.Gold}`);
  assert.ok(Number.isFinite(state.Prestige), `Invalid Prestige: ${state.Prestige}`);
  assert.ok(Number.isFinite(state.CurrentDay) && state.CurrentDay >= 1, `Invalid CurrentDay: ${state.CurrentDay}`);

  const seenHeroIds = new Set();
  for (const [key, adv] of Object.entries(state.Roster)) {
    assert.strictEqual(key, adv.Id, "Roster key mismatch");
    assert.ok(!seenHeroIds.has(adv.Id), `Duplicate hero ID: ${adv.Id}`);
    seenHeroIds.add(adv.Id);
    assert.ok(Number.isFinite(adv.Hp) && adv.Hp >= 0 && adv.Hp <= adv.MaxHp, `Invalid Hp for ${adv.Id}: ${adv.Hp}`);
  }

  const seenItemIds = new Set();
  for (const item of state.Inventory) {
    assert.ok(!seenItemIds.has(item.Id), `Duplicate item ID: ${item.Id}`);
    seenItemIds.add(item.Id);
  }
}

function run() {
  console.log("=== MONTE CARLO SOAK TEST (10 YEARS x 120 DAYS = 1,200 DAYS) ===");
  const YEARS = 10;
  const TOTAL_DAYS = YEARS * CONFIG.DAYS_PER_YEAR;
  const state = createInitialState(20270101);

  for (let step = 0; step < TOTAL_DAYS; step++) {
    const prevDay = state.CurrentDay;

    // Automated bot takes legal random actions
    const living = Object.values(state.Roster).filter((a) => a.Alive && !a.AssignedExpeditionId);

    // 1. Recruit if roster is low and gold allows
    if (living.length < 4 && state.Gold >= 300) {
      const id = `bot_adv_${state.SeedCounter++}`;
      const cls = state.rng.pick(["Tank", "Warrior", "Mage", "Cleric", "Ranger"]);
      state.Roster[id] = makeAdventurer(state.rng, id, cls);
      state.Gold -= 300;
    }

    // 2. Occasionally scout
    const unscouted = state.MarketListings.find((l) => !l.Scouted);
    if (unscouted && state.Gold >= 50 && state.rng.next() < 0.1) {
      scoutMarketListing(state, unscouted.Id);
    }

    // 3. Occasionally sell surplus inventory
    if (state.Inventory.length > 4 && state.rng.next() < 0.25) {
      sellInventoryItem(state, state.Inventory[0].Id);
    }

    // 4. Send a squad on an expedition if healthy heroes are available
    const healthy = living.filter((a) => a.Hp >= a.MaxHp * 0.5 && a.InjuredDays === 0);
    if (healthy.length >= 2 && state.rng.next() < 0.25) {
      const squad = healthy.slice(0, Math.min(3, healthy.length)).map((a) => a.Id);
      runExpedition(state, squad, { retreatHpPct: 25 });
    }

    // 5. Advance calendar
    advanceDay(state);
    assert.strictEqual(state.CurrentDay, prevDay + 1, "Calendar must advance by exactly 1 day");
    assertValidState(state);
  }

  console.log(`  [PASS] Completed ${TOTAL_DAYS} days (${YEARS} years) with 0 invariant violations`);
  return 1;
}

if (require.main === module) {
  run();
}

module.exports = { run };

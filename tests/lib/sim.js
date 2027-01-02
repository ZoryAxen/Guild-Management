// Deterministic headless simulation of core Guildmaster Chronicles invariants
// Mirrors GameConfig.luau & Types.luau for fast, seeded Node.js regression & soak testing.
const { createRng } = require("./rng");

const CONFIG = {
  DAYS_PER_WEEK: 7,
  DAYS_PER_YEAR: 120,
  STARTING_GOLD: 2500,
  STAT_MIN: 1,
  STAT_MAX: 20,
  MARKET_REFRESH_COST: 150,
  ROSTER_CAP: 12,
  MAX_PARTY_SIZE: 4,
  MAX_FRONTLINE: 2,
  MAX_BACKLINE: 2,
};

function makeAdventurer(rng, id, cls = "Warrior") {
  const stat = () => rng.int(CONFIG.STAT_MIN, CONFIG.STAT_MAX);
  const str = stat();
  const vit = stat();
  const maxHp = 60 + vit * 6;
  return {
    Id: id,
    Name: `Hero_${id}`,
    ClassId: cls,
    Hp: maxHp,
    MaxHp: maxHp,
    Alive: true,
    InjuredDays: 0,
    AssignedExpeditionId: null,
    DelvesObserved: 0,
    MentalRevealStage: 0,
    WeeklyWage: 40 + str * 3,
    Stats: { STR: str, DEX: stat(), INT: stat(), VIT: vit, SPD: stat() },
    MentalStats: { Composure: stat(), Bravery: stat(), Resolve: stat() },
    Equipment: { Weapon: null, Armor: null, Trinket: null },
  };
}

function createInitialState(seed = 12345) {
  const rng = createRng(seed);
  const classes = ["Tank", "Warrior", "Mage", "Cleric", "Ranger"];
  const roster = {};
  for (let i = 0; i < classes.length; i++) {
    const id = `adv_${i + 1}`;
    roster[id] = makeAdventurer(rng, id, classes[i]);
  }
  return {
    SchemaVersion: 2,
    GuildName: "Ironheart Guild",
    Gold: CONFIG.STARTING_GOLD,
    Prestige: 100,
    GuildTier: 1,
    CurrentDay: 1,
    SeedCounter: 1,
    Roster: roster,
    Inventory: [
      { Id: "item_sword_1", Name: "Iron Blade", Slot: "Weapon", Value: 180, Power: 8 },
      { Id: "item_mail_1", Name: "Scale Mail", Slot: "Armor", Value: 160, Power: 6 },
    ],
    MarketListings: [
      { Id: "mkt_1", ClassId: "Rogue", Cost: 320, Scouted: false, HiddenPotential: "A" },
      { Id: "mkt_2", ClassId: "Mage", Cost: 280, Scouted: false, HiddenPotential: "B" },
    ],
    ArmoryOffers: [
      { Id: "arm_1", Name: "Steel Halberd", Slot: "Weapon", Price: 250, Value: 125, Power: 12 },
    ],
    ActiveExpeditions: [],
    Inbox: [],
    FallenMemorial: [],
    rng,
  };
}

function getYearAndDay(totalDays) {
  const year = Math.floor((totalDays - 1) / CONFIG.DAYS_PER_YEAR) + 1;
  const day = ((totalDays - 1) % CONFIG.DAYS_PER_YEAR) + 1;
  return { year, day };
}

function advanceDay(state) {
  state.CurrentDay += 1;
  let wagesPaid = 0;

  // Heal injured heroes
  for (const adv of Object.values(state.Roster)) {
    if (adv.Alive && adv.InjuredDays > 0) {
      adv.InjuredDays -= 1;
      if (adv.InjuredDays === 0) {
        adv.Hp = adv.MaxHp;
      }
    }
  }

  // Weekly wages on every 7th day
  if (state.CurrentDay % CONFIG.DAYS_PER_WEEK === 0) {
    for (const adv of Object.values(state.Roster)) {
      if (adv.Alive) {
        wagesPaid += adv.WeeklyWage;
      }
    }
    state.Gold = Math.max(0, state.Gold - wagesPaid);
  }

  return { currentDay: state.CurrentDay, wagesPaid };
}

function scoutMarketListing(state, listingId) {
  const listing = state.MarketListings.find((l) => l.Id === listingId);
  if (!listing) return { ok: false, reason: "Listing not found" };
  if (listing.Scouted) return { ok: false, reason: "Already scouted" };
  if (state.Gold < 50) return { ok: false, reason: "Insufficient gold" };
  state.Gold -= 50;
  listing.Scouted = true;
  return { ok: true, potential: listing.HiddenPotential };
}

function buyArmoryItem(state, offerId) {
  const idx = state.ArmoryOffers.findIndex((o) => o.Id === offerId);
  if (idx === -1) return { ok: false, reason: "Offer not found" };
  const offer = state.ArmoryOffers[idx];
  if (state.Gold < offer.Price) return { ok: false, reason: "Insufficient gold" };
  state.Gold -= offer.Price;
  state.ArmoryOffers.splice(idx, 1);
  const item = { Id: `inv_${state.SeedCounter++}`, Name: offer.Name, Slot: offer.Slot, Value: offer.Value, Power: offer.Power };
  state.Inventory.push(item);
  return { ok: true, item };
}

function sellInventoryItem(state, itemId) {
  const idx = state.Inventory.findIndex((i) => i.Id === itemId);
  if (idx === -1) return { ok: false, reason: "Item not found" };
  const [item] = state.Inventory.splice(idx, 1);
  state.Gold += item.Value;
  return { ok: true, goldGained: item.Value };
}

function runExpedition(state, partyIds, options = {}) {
  const { retreatHpPct = 25, forceLethal = false } = options;
  const expId = `exp_${state.SeedCounter++}`;
  const party = partyIds.map((id) => state.Roster[id]).filter(Boolean);
  if (party.length === 0) return { ok: false, reason: "Empty party" };
  if (party.length > CONFIG.MAX_PARTY_SIZE) return { ok: false, reason: "Party exceeds max size" };

  for (const adv of party) {
    if (!adv.Alive || adv.AssignedExpeditionId) {
      return { ok: false, reason: "Hero unavailable" };
    }
    adv.AssignedExpeditionId = expId;
  }

  let outcome = "Victory";
  const deadIds = [];

  for (const adv of party) {
    const dmg = forceLethal ? adv.Hp + 50 : state.rng.int(10, Math.floor(adv.MaxHp * 0.6));
    adv.Hp = Math.max(0, adv.Hp - dmg);
    const hpPct = (adv.Hp / adv.MaxHp) * 100;

    if (adv.Hp === 0) {
      // Deathblow check
      const deathblow = forceLethal || state.rng.next() < 0.5;
      if (deathblow) {
        adv.Alive = false;
        deadIds.push(adv.Id);
        state.FallenMemorial.push({ Id: adv.Id, Name: adv.Name, Day: state.CurrentDay });
      } else {
        adv.Hp = 1;
        adv.InjuredDays = 3;
      }
    } else if (hpPct <= retreatHpPct) {
      outcome = "Retreat";
      break;
    }
  }

  if (deadIds.length === party.length) {
    outcome = "Defeat";
  }

  // Permadeath gear invariant:
  // Victory/Retreat returns dead heroes' equipped items to Inventory;
  // Defeat destroys all equipped items on every party member brought into the run.
  for (const adv of party) {
    adv.AssignedExpeditionId = null;
    if (outcome === "Defeat") {
      adv.Equipment = { Weapon: null, Armor: null, Trinket: null };
    } else if (!adv.Alive) {
      for (const slot of ["Weapon", "Armor", "Trinket"]) {
        if (adv.Equipment[slot]) {
          state.Inventory.push(adv.Equipment[slot]);
          adv.Equipment[slot] = null;
        }
      }
    }
  }

  if (outcome === "Victory") {
    state.Gold += 250;
    state.Prestige += 10;
  }

  return { ok: true, outcome, deadIds };
}

function sanitizeFormation(state, partyIds, rawFormation) {
  const out = {};
  let frontCount = 0;
  let backCount = 0;
  const maxFront = CONFIG.MAX_FRONTLINE;
  const maxBack = CONFIG.MAX_BACKLINE;
  if (rawFormation) {
    for (const id of partyIds) {
      const req = rawFormation[id];
      if (req === "Front" && frontCount < maxFront) {
        out[id] = "Front";
        frontCount++;
      } else if (req === "Back" && backCount < maxBack) {
        out[id] = "Back";
        backCount++;
      }
    }
  }
  for (const id of partyIds) {
    if (!out[id]) {
      const adv = state.Roster[id];
      const preferFront = adv && (adv.ClassId === "Tank" || adv.ClassId === "Warrior");
      if (preferFront && frontCount < maxFront) {
        out[id] = "Front";
        frontCount++;
      } else if (backCount < maxBack) {
        out[id] = "Back";
        backCount++;
      } else if (frontCount < maxFront) {
        out[id] = "Front";
        frontCount++;
      } else {
        out[id] = "Back";
        backCount++;
      }
    }
  }
  return out;
}

module.exports = {
  CONFIG,
  createInitialState,
  makeAdventurer,
  getYearAndDay,
  advanceDay,
  scoutMarketListing,
  buyArmoryItem,
  sellInventoryItem,
  sanitizeFormation,
  runExpedition,
};

--!strict

local GameConfig = {
	DAYS_PER_WEEK = 7,
	DAYS_PER_YEAR = 120,

	STARTING_GOLD = 2500,
	STARTING_GUILD_NAME = "Ironheart Guild",
	STARTING_ROSTER_SIZE = 6,

	MIN_PARTY_SIZE = 1,
	MAX_PARTY_SIZE = 4,
	RECOMMENDED_PARTY_SIZE = 4,
	MAX_FRONTLINE = 2,
	MAX_BACKLINE = 2,

	STAT_MIN = 1,
	STAT_MAX = 20,
	STAT_INTERNAL_SCALE = 5,

	LOAN_MAX_PRINCIPAL = 1500,
	LOAN_INTEREST_RATE = 0.20,
	LOAN_PRESTIGE_PENALTY = 15,
	LOAN_AUTO_REPAY_RATE = 0.25,

	SALVAGE_DURATION_DAYS = 10,
	VANGUARD_DAYS = { 30, 60, 90 },
	CALAMITY_RAID_DAY = 120,
	TRAINING_CYCLE_DAYS = 4,

	MAX_CHRONICLE_ITEMS = 60,
	CHEAP_RECRUIT_PRICE_CAP = 220,
	CHEAP_MERC_FEE_CAP = 120,

	AGE_MIN_RECRUIT = 17,
	AGE_MAX_RECRUIT = 31,
	AGE_PEAK_START = 23,
	AGE_PEAK_END = 29,
	AGE_DECLINE_START = 30,
	AGE_RETIRE_PROMPT = 34,
	AGE_FORCE_RETIRE = 39,

	POTENTIAL_MULTIPLIERS = {
		D = 0.85,
		C = 1.0,
		B = 1.18,
		A = 1.42,
		S = 1.75,
	},

	POTENTIAL_CAPS = {
		D = 62,
		C = 72,
		B = 82,
		A = 91,
		S = 99,
	},

	MARKET_LISTING_COUNT = 8,
	MERCENARY_LISTING_COUNT = 4,
	ARMORY_OFFER_COUNT = 6,
	MARKET_REFRESH_COST = 150,
	MARKET_AUTO_REFRESH_DAYS = 14,

	MAX_INBOX_ITEMS = 40,
	MAX_CONSUMABLES_PER_RUN = 3,

	RARITY_COLORS = {
		Common = Color3.fromRGB(190, 195, 205),
		Uncommon = Color3.fromRGB(108, 204, 132),
		Rare = Color3.fromRGB(88, 166, 255),
		Epic = Color3.fromRGB(186, 122, 255),
		Legendary = Color3.fromRGB(245, 190, 68),
	},

	HIDDEN_TRAITS = {
		InjuryProne = { Name = "Injury-Prone", Negative = true, Desc = "+35% injury severity risk" },
		IronBody = { Name = "Iron Body", Negative = false, Desc = "-30% injury duration & death risk" },
		Greedy = { Name = "Greedy", Negative = true, Desc = "Higher wage demands & poach risk" },
		Loyal = { Name = "Loyal", Negative = false, Desc = "Rarely complains, resists poaching" },
		BigGame = { Name = "Big-Game Hero", Negative = false, Desc = "+12% performance vs Elites & Bosses" },
		Choker = { Name = "Shaky Nerves", Negative = true, Desc = "-10% performance vs Bosses" },
		Prodigy = { Name = "Prodigy", Negative = false, Desc = "+25% XP & faster breakthrough chance" },
		LootSense = { Name = "Loot Sense", Negative = false, Desc = "+10% dungeon gold & artifact find" },
	},
}

return GameConfig

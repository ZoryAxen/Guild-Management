--!strict

local Types = require(script.Parent.Parent.Types)

export type CalamityLordDef = {
	Id: Types.CalamityLordId,
	Name: string,
	Title: string,
	ArchetypeSummary: string,
	CounterHint: string,
	PrimaryDamage: string,
	DungeonId: string,
	Stage1Label: string,
	Stage2Label: string,
	Stage1Enemies: { string },
	BossName: string,
	Aspects: {
		{
			Id: string,
			Name: string,
			EffectSummary: string,
			SabotageTitle: string,
			SabotageDesc: string,
		}
	},
}

local CalamityConfig: {
	Order: { Types.CalamityLordId },
	Defs: { [Types.CalamityLordId]: CalamityLordDef },
	EnragedDesperation: {
		Name: string,
		Description: string,
		AtkMult: number,
		HpMult: number,
	},
	VanguardTemplates: {
		[number]: {
			Title: string,
			RiskRating: "Low" | "Moderate" | "High",
			RecommendedOvr: number,
			GoldReward: number,
			XpReward: number,
			DungeonId: string,
			Description: string,
		}
	},
} = {
	Order = { "iron_warlord", "mire_sovereign", "hollow_choir" },
	Defs = {
		iron_warlord = {
			Id = "iron_warlord",
			Name = "The Iron Warlord",
			Title = "Siege of the Ash Bastion",
			ArchetypeSummary = "Physical siege & armor attrition. Rewards Tanks, Warriors, and sturdy plate.",
			CounterHint = "Neutralize Iron Phalanx or Siege Forges to break his armor wall.",
			PrimaryDamage = "Physical / Siege",
			DungeonId = "milestone_ashen_stronghold",
			Stage1Label = "Outer Gate Siege",
			Stage2Label = "Warlord's Throne Room",
			Stage1Enemies = { "Iron Halberdier", "Siege Sapper", "Bastion Shieldbearer" },
			BossName = "Iron Warlord Kaelen",
			Aspects = {
				{
					Id = "iron_phalanx",
					Name = "Iron Phalanx",
					EffectSummary = "Armored vanguard adds & +22% Boss Defense.",
					SabotageTitle = "Sabotage Phalanx Supply",
					SabotageDesc = "Ambush the Warlord's armory wagons to strip his heavy shields.",
				},
				{
					Id = "siege_forges",
					Name = "Siege Forges",
					EffectSummary = "Heavy cleave hits & +18% armor-shred damage.",
					SabotageTitle = "Quench the Siege Forges",
					SabotageDesc = "Strike the foundry kilns before his blades are tempered.",
				},
				{
					Id = "war_horns",
					Name = "War Horns",
					EffectSummary = "Periodic rallying roar buffs enemy attack every 3 rounds.",
					SabotageTitle = "Silence the Horn Towers",
					SabotageDesc = "Topple the signal spires so reinforcements cannot coordinate.",
				},
			},
		},
		mire_sovereign = {
			Id = "mire_sovereign",
			Name = "The Mire Sovereign",
			Title = "Tide of the Sunken Blight",
			ArchetypeSummary = "Relentless poison & healing tax. Rewards Clerics, high VIT, and cleansing gear.",
			CounterHint = "Drain Plague Censers or shatter the Blood Ward before the finale.",
			PrimaryDamage = "Poison / Decay",
			DungeonId = "moss_ruins",
			Stage1Label = "Flooded Causeway",
			Stage2Label = "Sovereign's Sanctum",
			Stage1Enemies = { "Blight Leech", "Rot Stalker", "Mire Acolyte" },
			BossName = "Sovereign Morvath",
			Aspects = {
				{
					Id = "plague_censers",
					Name = "Plague Censers",
					EffectSummary = "Party-wide poison attrition DoT every round.",
					SabotageTitle = "Destroy Plague Censers",
					SabotageDesc = "Smash the fuming braziers choking the outer causeway.",
				},
				{
					Id = "blighted_wells",
					Name = "Blighted Wells",
					EffectSummary = "Reduces all incoming party healing by 30%.",
					SabotageTitle = "Purify Blighted Wells",
					SabotageDesc = "Consecrate the fouled springs to restore full Cleric potency.",
				},
				{
					Id = "blood_ward",
					Name = "Blood Ward",
					EffectSummary = "Revives the Sovereign once at 35% HP in Stage 2.",
					SabotageTitle = "Break the Blood Ward",
					SabotageDesc = "Shatter the ritual phylactery feeding his rebirth curse.",
				},
			},
		},
		hollow_choir = {
			Id = "hollow_choir",
			Name = "The Hollow Choir",
			Title = "Night of the Pale Bell",
			ArchetypeSummary = "Dread & Composure terror. Rewards high Composure, Bravery, and Bards.",
			CounterHint = "Cut the Dirge Bells or Shroud of Doubt to prevent cascading panic.",
			PrimaryDamage = "Dread / Psychic",
			DungeonId = "milestone_frost_catacombs",
			Stage1Label = "Bellfry Cloister",
			Stage2Label = "Nave of Echoes",
			Stage1Enemies = { "Pale Cantor", "Bell Thrall", "Mourning Shade" },
			BossName = "Arch-Cantor Vaelis",
			Aspects = {
				{
					Id = "dirge_bells",
					Name = "Dirge Bells",
					EffectSummary = "Forces Composure dread checks on all heroes every 2 rounds.",
					SabotageTitle = "Crack the Dirge Bells",
					SabotageDesc = "Scale the cloister tower to shatter the resonating iron bells.",
				},
				{
					Id = "shroud_of_doubt",
					Name = "Shroud of Doubt",
					EffectSummary = "Drains mana & reduces party critical strike efficiency.",
					SabotageTitle = "Disperse the Shroud",
					SabotageDesc = "Burn the cursed incense censers clouding your squad's focus.",
				},
				{
					Id = "choir_crescendo",
					Name = "Choir Crescendo",
					EffectSummary = "Massive AoE dread blast unless resisted by Composure.",
					SabotageTitle = "Sever the Choir Chants",
					SabotageDesc = "Disrupt the outer hymn circles weakening the finale chord.",
				},
			},
		},
	},
	EnragedDesperation = {
		Name = "Enraged Desperation",
		Description = "All 3 Aspects were neutralized! Cornered and desperate, the Calamity Lord gains +20% ATK and +15% HP for a brutal final stand.",
		AtkMult = 1.20,
		HpMult = 1.15,
	},
	VanguardTemplates = {
		[30] = {
			Title = "Day 30 Vanguard: Scout Column",
			RiskRating = "Low",
			RecommendedOvr = 52,
			GoldReward = 450,
			XpReward = 140,
			DungeonId = "cellar_crypts",
			Description = "Intercept an advance scouting column along the border road. Optional 7-day window.",
		},
		[60] = {
			Title = "Day 60 Vanguard: Siege Engineers",
			RiskRating = "Moderate",
			RecommendedOvr = 62,
			GoldReward = 780,
			XpReward = 220,
			DungeonId = "moss_ruins",
			Description = "Raid the forward camp before heavy engines fortify the outer gate. Optional 7-day window.",
		},
		[90] = {
			Title = "Day 90 Vanguard: Banner Lieutenant",
			RiskRating = "High",
			RecommendedOvr = 70,
			GoldReward = 1200,
			XpReward = 320,
			DungeonId = "milestone_ashen_stronghold",
			Description = "Challenge the Calamity Lord's lieutenant to rally guild morale before Day 120.",
		},
	},
}

return CalamityConfig

--!strict

local Types = require(script.Parent.Parent.Types)

export type FacilityDef = {
	Id: Types.FacilityId,
	Name: string,
	ShortDesc: string,
	MaxLevel: number,
	UpgradeCosts: { number },
	WeeklyUpkeep: { number },
	StaffBonusLabel: string,
	StaffHireCost: number,
	StaffWeeklySalary: number,
	BonusByLevel: { string },
}

local FacilitiesConfig: {
	Order: { Types.FacilityId },
	Defs: { [Types.FacilityId]: FacilityDef },
} = {
	Order = { "Quarters", "TrainingGrounds", "Infirmary", "ScoutingBureau", "Treasury" },
	Defs = {
		Quarters = {
			Id = "Quarters",
			Name = "Guild Quarters",
			ShortDesc = "Roster cap, concurrent squads, wage efficiency & morale baseline.",
			MaxLevel = 5,
			UpgradeCosts = { 0, 900, 1800, 3200, 5200 },
			WeeklyUpkeep = { 40, 80, 140, 220, 320 },
			StaffBonusLabel = "Steward: -12% wage/upkeep friction & +8 Morale baseline",
			StaffHireCost = 650,
			StaffWeeklySalary = 65,
			BonusByLevel = {
				"Cap 10 | 2 Squads | Morale 55",
				"Cap 14 | 2 Squads | Morale 62",
				"Cap 18 | 3 Squads | Morale 69",
				"Cap 22 | 3 Squads | Morale 76",
				"Cap 25 | 3 Squads | Morale 82",
			},
		},
		TrainingGrounds = {
			Id = "TrainingGrounds",
			Name = "Training Grounds",
			ShortDesc = "Expedition XP, focused training cycles & breakthrough odds.",
			MaxLevel = 5,
			UpgradeCosts = { 0, 1000, 2000, 3500, 5600 },
			WeeklyUpkeep = { 45, 90, 155, 240, 350 },
			StaffBonusLabel = "Drillmaster: +15% XP, +4% breakthrough & -1d cycle",
			StaffHireCost = 750,
			StaffWeeklySalary = 75,
			BonusByLevel = {
				"1.00x XP | +0% Breakthrough",
				"1.12x XP | +3% Breakthrough",
				"1.25x XP | +6% Breakthrough",
				"1.38x XP | +10% Breakthrough",
				"1.52x XP | +15% Breakthrough",
			},
		},
		Infirmary = {
			Id = "Infirmary",
			Name = "Infirmary",
			ShortDesc = "Faster injury recovery & high-stakes death-save mitigation.",
			MaxLevel = 5,
			UpgradeCosts = { 0, 850, 1750, 3000, 4800 },
			WeeklyUpkeep = { 35, 75, 130, 205, 300 },
			StaffBonusLabel = "Chief Physician: +20% recovery & +12% death-save",
			StaffHireCost = 700,
			StaffWeeklySalary = 70,
			BonusByLevel = {
				"1.00x Heal | +0% Death Save",
				"1.18x Heal | +8% Death Save",
				"1.36x Heal | +16% Death Save",
				"1.55x Heal | +24% Death Save",
				"1.75x Heal | +32% Death Save",
			},
		},
		ScoutingBureau = {
			Id = "ScoutingBureau",
			Name = "Scouting Bureau",
			ShortDesc = "Lifts market fog-of-war clarity, speed & early mental insight.",
			MaxLevel = 5,
			UpgradeCosts = { 0, 950, 1900, 3300, 5100 },
			WeeklyUpkeep = { 40, 85, 145, 225, 325 },
			StaffBonusLabel = "Spymaster: +12% clarity, +15% speed & early mental reveal",
			StaffHireCost = 720,
			StaffWeeklySalary = 72,
			BonusByLevel = {
				"28% Base Clarity | 1.0x Speed",
				"38% Base Clarity | 1.25x Speed",
				"48% Base Clarity | 1.50x Speed",
				"58% Base Clarity | 1.80x Speed",
				"68% Base Clarity | 2.15x Speed",
			},
		},
		Treasury = {
			Id = "Treasury",
			Name = "Treasury & Vault",
			ShortDesc = "Artifact appraisal bonus & passive weekly guild income.",
			MaxLevel = 5,
			UpgradeCosts = { 0, 1100, 2200, 3800, 6000 },
			WeeklyUpkeep = { 30, 60, 105, 165, 240 },
			StaffBonusLabel = "Appraiser: +10% sale value & +140g/wk",
			StaffHireCost = 800,
			StaffWeeklySalary = 80,
			BonusByLevel = {
				"1.00x Appraisal | +120g/wk",
				"1.08x Appraisal | +240g/wk",
				"1.16x Appraisal | +400g/wk",
				"1.25x Appraisal | +620g/wk",
				"1.35x Appraisal | +900g/wk",
			},
		},
	},
}

return FacilitiesConfig

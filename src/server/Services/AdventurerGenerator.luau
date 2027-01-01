--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Types = require(ReplicatedStorage.Shared.Types)
local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local ClassesConfig = require(ReplicatedStorage.Shared.Config.ClassesConfig)
local ItemsConfig = require(ReplicatedStorage.Shared.Config.ItemsConfig)
local StatCalculator = require(ReplicatedStorage.Shared.Util.StatCalculator)

local AdventurerGenerator = {}

local FIRST_NAMES = {
	"Alden", "Bram", "Cedric", "Daria", "Elara", "Fiora", "Garrick", "Helena",
	"Isolde", "Joren", "Kael", "Lyra", "Marek", "Nadia", "Orin", "Petra",
	"Quentin", "Rowan", "Sera", "Theron", "Ulric", "Vesper", "Wren", "Ysolda",
	"Zane", "Corin", "Talia", "Dorian", "Freya", "Gideon", "Mira", "Soren",
}

local LAST_NAMES = {
	"Ashford", "Blackwood", "Cinder", "Duskwell", "Emberfall", "Frostholm",
	"Graymane", "Highspire", "Ironvale", "Kestrel", "Lowell", "Moorland",
	"Nightbreeze", "Oakenshield", "Ravencrest", "Stonebridge", "Thorn", "Valen",
	"Weston", "Redthorne", "Hawthorne", "Brightwater", "Goldsmith", "Vane",
}

local CLASS_LIST: { Types.AdventurerClass } = {
	"Tank", "Warrior", "Mage", "Cleric", "Ranger", "Summoner", "Bard",
}

local TRAIT_LIST: { Types.HiddenTraitId } = {
	"InjuryProne", "IronBody", "Greedy", "Loyal", "BigGame", "Choker", "Prodigy", "LootSense",
}

local POTENTIAL_GRADES: { Types.PotentialGrade } = { "D", "C", "B", "A", "S" }

local idCounter = 100
local function nextId(prefix: string): string
	idCounter += 1
	return string.format("%s_%d_%d", prefix, math.floor(os.clock() * 1000) % 100000, idCounter)
end

local function pickRandom<T>(list: { T }): T
	return list[math.random(1, #list)]
end

local function rollPotential(tier: number, youthBias: boolean): Types.PotentialGrade
	local roll = math.random()
	if youthBias then
		if roll < 0.08 + tier * 0.02 then return "S" end
		if roll < 0.30 + tier * 0.04 then return "A" end
		if roll < 0.65 then return "B" end
		if roll < 0.90 then return "C" end
		return "D"
	else
		if roll < 0.04 + tier * 0.02 then return "S" end
		if roll < 0.18 + tier * 0.04 then return "A" end
		if roll < 0.48 then return "B" end
		if roll < 0.82 then return "C" end
		return "D"
	end
end

local function buildItemFromTemplate(templateId: string): Types.ItemData
	local tpl = ItemsConfig.ById[templateId]
	local bonuses: { [string]: number } = {}
	for k, v in pairs(tpl.StatBonuses) do
		bonuses[k] = v
	end
	return {
		Id = nextId("itm"),
		TemplateId = tpl.TemplateId,
		Name = tpl.Name,
		Slot = tpl.Slot,
		Rarity = tpl.Rarity,
		BaseValue = tpl.BaseValue,
		StatBonuses = bonuses,
		PassiveId = tpl.PassiveId,
		PassiveDescription = tpl.PassiveDescription,
		Description = tpl.Description,
	}
end

function AdventurerGenerator.CreateItem(templateId: string): Types.ItemData
	return buildItemFromTemplate(templateId)
end

function AdventurerGenerator.RollRandomItem(tier: number, preferArtifact: boolean): Types.ItemData
	local pool: { string } = {}
	for _, tpl in ipairs(ItemsConfig.Templates) do
		local rarityWeight = 1
		if tpl.Rarity == "Common" then
			rarityWeight = math.max(1, 5 - tier)
		elseif tpl.Rarity == "Uncommon" then
			rarityWeight = 3
		elseif tpl.Rarity == "Rare" then
			rarityWeight = if tier >= 2 then 3 else 1
		elseif tpl.Rarity == "Epic" then
			rarityWeight = if tier >= 3 then 3 elseif tier >= 2 then 2 else 1
		elseif tpl.Rarity == "Legendary" then
			rarityWeight = if tier >= 4 then 3 elseif tier >= 3 then 2 else 0
		end
		if preferArtifact and tpl.Slot == "Artifact" then
			rarityWeight = rarityWeight * 3
		elseif not preferArtifact and tpl.Slot ~= "Artifact" then
			rarityWeight = rarityWeight * 2
		end
		for _ = 1, rarityWeight do
			table.insert(pool, tpl.TemplateId)
		end
	end
	if #pool == 0 then
		return buildItemFromTemplate("art_lucky_coin")
	end
	return buildItemFromTemplate(pickRandom(pool))
end

export type GenOptions = {
	ClassId: Types.AdventurerClass?,
	Age: number?,
	IsMercenary: boolean?,
	YouthProspect: boolean?,
	CurrentDay: number?,
	ForcedPotential: Types.PotentialGrade?,
}

function AdventurerGenerator.GenerateAdventurer(tier: number, options: GenOptions?): Types.AdventurerData
	local opts = options or {}
	local currentDay = opts.CurrentDay or 1
	local classId = opts.ClassId or pickRandom(CLASS_LIST)
	local classDef = ClassesConfig[classId]
	local youth = opts.YouthProspect == true
	local isMerc = opts.IsMercenary == true

	local age = opts.Age
	if not age then
		if youth then
			age = math.random(17, 20)
		elseif isMerc then
			age = math.random(23, 32)
		else
			age = math.random(GameConfig.AGE_MIN_RECRUIT, GameConfig.AGE_MAX_RECRUIT)
		end
	end

	local potential: Types.PotentialGrade = opts.ForcedPotential or rollPotential(tier, youth)
	local cap = (GameConfig.POTENTIAL_CAPS :: any)[potential] or 72

	-- Exact 1-20 core stats (10 ~ average, 14+ ~ strong, 18-20 ~ elite)
	local baseCenter20 = 8 + tier * 2
	if youth then
		baseCenter20 -= 1
	elseif isMerc then
		baseCenter20 += 1
	end
	local cap20 = math.clamp(math.floor(cap / GameConfig.STAT_INTERNAL_SCALE), 11, 20)
	baseCenter20 = math.clamp(baseCenter20, 7, math.min(17, cap20 - 1))

	local function rollStat(weight: number): number
		local favoredBonus = if weight >= 0.30 then 2 elseif weight >= 0.20 then 1 else -1
		local val = baseCenter20 + favoredBonus + math.random(-2, 2)
		return math.clamp(val, 4, GameConfig.STAT_MAX - 1)
	end

	local stats: Types.CoreStats = {
		STR = rollStat(classDef.Weights.STR),
		DEX = rollStat(classDef.Weights.DEX),
		INT = rollStat(classDef.Weights.INT),
		VIT = rollStat(classDef.Weights.VIT),
		WIS = rollStat(classDef.Weights.WIS),
		LCK = rollStat(classDef.Weights.LCK),
	}

	local mentalStats: Types.HiddenMentalStats = {
		Bravery = math.clamp(9 + tier + math.random(-4, 5), 4, GameConfig.STAT_MAX),
		Tactics = math.clamp(8 + tier + math.random(-4, 5), 4, GameConfig.STAT_MAX),
		Composure = math.clamp(8 + tier + math.random(-4, 5), 4, GameConfig.STAT_MAX),
	}

	local overall = StatCalculator.CalculateOverall(stats, classId)
	local passive = pickRandom(classDef.PassivePool)

	local traitCount = if math.random() < 0.55 then 1 else 2
	local traits: { Types.HiddenTraitId } = {}
	local usedTrait: { [string]: boolean } = {}
	for _ = 1, traitCount do
		local t = pickRandom(TRAIT_LIST)
		if not usedTrait[t] then
			usedTrait[t] = true
			table.insert(traits, t)
		end
	end

	local contractYears = if isMerc then 0 else math.random(2, 4)
	local rolePromise: Types.SquadRolePromise = "Rotation"
	if overall >= 68 then
		rolePromise = "Star"
	elseif overall >= 58 then
		rolePromise = "Regular"
	elseif age <= 20 then
		rolePromise = "Prospect"
	end

	local weeklyWage = StatCalculator.CalculateWeeklyWage(overall, potential, age)
	local skills: { string } = {}
	for _, s in ipairs(classDef.StarterSkills) do
		table.insert(skills, s)
	end

	local adv: Types.AdventurerData = {
		Id = nextId(if isMerc then "merc" else "adv"),
		Name = pickRandom(FIRST_NAMES) .. " " .. pickRandom(LAST_NAMES),
		ClassId = classId,
		Age = age,
		Tier = tier,
		Stats = stats,
		MentalStats = mentalStats,
		Overall = overall,
		Potential = potential,
		PotentialCap = cap,
		HiddenTraits = traits,
		PassiveName = passive.Name,
		PassiveDescription = passive.Desc,
		ActiveSkills = skills,
		LegendarySkill = nil,
		Equipment = {
			Weapon = nil,
			Armor = nil,
			Artifact = nil,
		},
		Morale = math.random(62, 78),
		Condition = math.random(86, 100),
		Xp = 0,
		Level = math.max(1, math.floor((overall - 30) / 8)),
		Fame = math.random(0, tier * 18),
		Valuation = 0,
		Contract = {
			WeeklyWage = weeklyWage,
			YearsRemaining = contractYears,
			ExpiryDay = currentDay + contractYears * GameConfig.DAYS_PER_YEAR,
			RolePromise = rolePromise,
			BuyoutClause = nil,
		},
		Injury = nil,
		IsDead = false,
		TransferListed = false,
		AskingPrice = nil,
		IsMercenary = isMerc,
		MercenaryFee = if isMerc then math.floor((overall * 6.5) / 10 + 0.5) * 10 else nil,
		MercenaryLootCut = if isMerc then math.clamp(math.floor(overall * 0.22), 10, 22) else nil,
		AssignedExpeditionId = nil,
		TrainingTaskId = nil,
		LastRating = nil,
		ExpeditionsCompleted = if isMerc then math.random(5, 18) else 0,
		UnmetPromiseCount = 0,
		RetirementPrompted = false,
		LastDeployedDay = currentDay,
		JoinedDay = currentDay,
		Scars = {},
		KillCount = 0,
		ClutchSaves = 0,
		Bonds = {},
		DelvesObserved = if isMerc then 2 else 0,
		MentalRevealStage = if isMerc then 2 else 0,
	}

	adv.Valuation = StatCalculator.CalculateValuation(adv, currentDay)
	adv.Contract.BuyoutClause = math.floor(adv.Valuation * 1.45 / 10 + 0.5) * 10
	return adv
end

function AdventurerGenerator.GenerateStarterRoster(currentDay: number): ({ [string]: Types.AdventurerData }, { [string]: Types.ItemData })
	local roster: { [string]: Types.AdventurerData } = {}
	local inventory: { [string]: Types.ItemData } = {}

	local starterClasses: { Types.AdventurerClass } = {
		"Tank", "Warrior", "Mage", "Cleric", "Ranger", "Bard",
	}

	for i, classId in ipairs(starterClasses) do
		local adv = AdventurerGenerator.GenerateAdventurer(1, {
			ClassId = classId,
			Age = if i == 5 then 19 elseif i == 6 then 28 else math.random(21, 27),
			YouthProspect = (i == 5),
			ForcedPotential = if i == 1 then "A" elseif i == 5 then "S" else nil,
			CurrentDay = currentDay,
		})
		-- Starter roster begins vetted so core mental rules are immediately legible
		adv.DelvesObserved = 2
		adv.MentalRevealStage = 2
		roster[adv.Id] = adv
	end

	-- Give a few starter gear items so equipment slot management works immediately
	local w1 = buildItemFromTemplate("wpn_iron_blade")
	local w2 = buildItemFromTemplate("wpn_ash_bow")
	local a1 = buildItemFromTemplate("arm_leather_jerkin")
	local art1 = buildItemFromTemplate("art_lucky_coin")
	inventory[w1.Id] = w1
	inventory[w2.Id] = w2
	inventory[a1.Id] = a1
	inventory[art1.Id] = art1

	return roster, inventory
end

-- Deterministic pseudo-hash so fog-of-war ranges don't jitter wildly between refreshes
local function deterministicOffset(id: string, key: string): number
	local sum = 0
	local combined = id .. ":" .. key
	for i = 1, #combined do
		sum = (sum + string.byte(combined, i) * (i + 3)) % 97
	end
	return (sum / 96) * 2 - 1 -- -1..1
end

local function potentialRangeText(grade: Types.PotentialGrade, clarity: number): string
	if clarity >= 0.72 then
		return grade
	end
	local idx = table.find(POTENTIAL_GRADES, grade) or 3
	local spread = if clarity >= 0.48 then 1 else 2
	local lo = math.max(1, idx - spread)
	local hi = math.min(#POTENTIAL_GRADES, idx + spread)
	if lo == hi then
		return POTENTIAL_GRADES[lo]
	end
	return POTENTIAL_GRADES[lo] .. "–" .. POTENTIAL_GRADES[hi] .. "?"
end

-- SERVER-ENFORCED FOG-OF-WAR VIEW BUILDER
function AdventurerGenerator.BuildScoutedView(
	adv: Types.AdventurerData,
	scoutingLevel: number,
	scoutProgress: number,
	isOwned: boolean,
	askingPriceOverride: number?,
	clarityBonus: number?,
	earlyMentalBonus: number?
): Types.ScoutedAdventurerView
	local clarity = 1.0
	if not isOwned then
		clarity = math.clamp(0.18 + scoutingLevel * 0.10 + scoutProgress * 0.72 + (clarityBonus or 0), 0.18, 1.0)
	end

	local mBonus = earlyMentalBonus or 0
	local exactStatsVisible = isOwned or clarity >= 0.80
	local mentalStage = 0
	local mentalWarnings: { string } = {}
	if isOwned then
		mentalStage = adv.MentalRevealStage or 2
		if mentalStage >= 1 then
			mentalWarnings = StatCalculator.GetMentalWarnings(adv.MentalStats)
		else
			mentalWarnings = { "Unblooded (Run 1 delve or spar)" }
		end
	else
		if clarity >= math.max(0.45, 0.75 - mBonus) then
			mentalStage = 2
			mentalWarnings = StatCalculator.GetMentalWarnings(adv.MentalStats)
		elseif clarity >= math.max(0.28, 0.45 - mBonus) then
			mentalStage = 1
			mentalWarnings = StatCalculator.GetMentalWarnings(adv.MentalStats)
		end
	end
	local mentalVisible = (mentalStage >= 2)
	local skillsVisible = isOwned or clarity >= 0.65
	local traitsVisible = isOwned or clarity >= math.max(0.60, 0.85 - mBonus)

	local exactStats: Types.CoreStats? = nil
	local statRanges: { [string]: { Min: number, Max: number } }? = nil
	local exactOverall: number? = nil
	local overallRange: { Min: number, Max: number }? = nil

	if exactStatsVisible then
		exactStats = StatCalculator.DeepCopy(adv.Stats)
		exactOverall = adv.Overall
	else
		local spread = math.max(1, math.floor((1.0 - clarity) * 4 + 0.5))
		local ranges: { [string]: { Min: number, Max: number } } = {}
		local keys: { Types.CoreStatKey } = { "STR", "DEX", "INT", "VIT", "WIS", "LCK" }
		for _, k in ipairs(keys) do
			local trueVal = (adv.Stats :: any)[k]
			local shift = math.floor(deterministicOffset(adv.Id, k) * spread * 0.4)
			ranges[k] = {
				Min = math.clamp(trueVal - spread + shift, GameConfig.STAT_MIN, GameConfig.STAT_MAX),
				Max = math.clamp(trueVal + spread + shift, GameConfig.STAT_MIN, GameConfig.STAT_MAX),
			}
		end
		statRanges = ranges

		local ovrSpread = math.max(2, math.floor((1.0 - clarity) * 14 + 0.5))
		local ovrShift = math.floor(deterministicOffset(adv.Id, "OVR") * ovrSpread * 0.35)
		overallRange = {
			Min = math.clamp(adv.Overall - ovrSpread + ovrShift, 10, 99),
			Max = math.clamp(adv.Overall + ovrSpread + ovrShift, 10, 99),
		}
	end

	local exactPot: Types.PotentialGrade? = nil
	local potRange: string? = nil
	if isOwned or clarity >= 0.72 then
		exactPot = adv.Potential
	else
		potRange = potentialRangeText(adv.Potential, clarity)
	end

	return {
		Id = adv.Id,
		Name = adv.Name,
		ClassId = adv.ClassId,
		Age = adv.Age,
		Tier = adv.Tier,
		IsOwned = isOwned,
		IsMercenary = adv.IsMercenary,
		ScoutProgress = if isOwned then 1 else scoutProgress,
		Clarity = clarity,
		ExactStats = exactStats,
		StatRanges = statRanges,
		ExactOverall = exactOverall,
		OverallRange = overallRange,
		ExactPotential = exactPot,
		PotentialRange = potRange,
		MentalStats = if mentalVisible then StatCalculator.DeepCopy(adv.MentalStats) else nil,
		MentalStatsRevealed = mentalVisible,
		MentalRevealStage = mentalStage,
		MentalWarnings = mentalWarnings,
		HiddenTraits = if traitsVisible then StatCalculator.DeepCopy(adv.HiddenTraits) else nil,
		TraitsRevealed = traitsVisible,
		PassiveName = if skillsVisible then adv.PassiveName else nil,
		PassiveDescription = if skillsVisible then adv.PassiveDescription else nil,
		ActiveSkills = if skillsVisible then StatCalculator.DeepCopy(adv.ActiveSkills) else nil,
		SkillsRevealed = skillsVisible,
		LegendarySkill = if skillsVisible then adv.LegendarySkill else nil,
		Equipment = StatCalculator.DeepCopy(adv.Equipment),
		Morale = adv.Morale,
		Condition = adv.Condition,
		Level = adv.Level,
		Fame = adv.Fame,
		Valuation = adv.Valuation,
		AskingPrice = askingPriceOverride or adv.AskingPrice or adv.Valuation,
		Contract = StatCalculator.DeepCopy(adv.Contract),
		Injury = if adv.Injury then StatCalculator.DeepCopy(adv.Injury) else nil,
		IsDead = adv.IsDead,
		TransferListed = adv.TransferListed,
		MercenaryFee = adv.MercenaryFee,
		MercenaryLootCut = adv.MercenaryLootCut,
		AssignedExpeditionId = adv.AssignedExpeditionId,
		TrainingTaskId = adv.TrainingTaskId,
		LastRating = adv.LastRating,
		ExpeditionsCompleted = adv.ExpeditionsCompleted,
		JoinedDay = adv.JoinedDay or 1,
		Scars = if adv.Scars then StatCalculator.DeepCopy(adv.Scars) else {},
		KillCount = adv.KillCount or 0,
		ClutchSaves = adv.ClutchSaves or 0,
		Bonds = if adv.Bonds then StatCalculator.DeepCopy(adv.Bonds) else {},
		DelvesObserved = adv.DelvesObserved or 0,
	}
end

return AdventurerGenerator

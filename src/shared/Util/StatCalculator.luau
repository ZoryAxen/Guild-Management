--!strict

local Types = require(script.Parent.Parent.Types)
local GameConfig = require(script.Parent.Parent.Config.GameConfig)
local ClassesConfig = require(script.Parent.Parent.Config.ClassesConfig)

local StatCalculator = {}

function StatCalculator.ToInternal(stat20: number): number
	return math.clamp(stat20, 1, 25) * GameConfig.STAT_INTERNAL_SCALE
end

function StatCalculator.ToDisplay(rawVal: number): number
	return math.clamp(math.floor(rawVal / GameConfig.STAT_INTERNAL_SCALE + 0.5), GameConfig.STAT_MIN, GameConfig.STAT_MAX)
end

function StatCalculator.CalculateOverall(stats: Types.CoreStats, classId: Types.AdventurerClass): number
	local def = ClassesConfig[classId]
	local w = def.Weights
	local s = GameConfig.STAT_INTERNAL_SCALE
	local raw = (stats.STR * s) * w.STR
		+ (stats.DEX * s) * w.DEX
		+ (stats.INT * s) * w.INT
		+ (stats.VIT * s) * w.VIT
		+ (stats.WIS * s) * w.WIS
		+ (stats.LCK * s) * w.LCK
	return math.clamp(math.floor(raw + 0.5), 1, 99)
end

function StatCalculator.CalculateEffectiveStats(
	adv: Types.AdventurerData,
	inventory: { [string]: Types.ItemData }
): (Types.CoreStats, { string })
	-- Exact 1-20 base stats + exact 1-20 gear bonuses (capped at 25 with legendary gear)
	local eff: Types.CoreStats = {
		STR = adv.Stats.STR,
		DEX = adv.Stats.DEX,
		INT = adv.Stats.INT,
		VIT = adv.Stats.VIT,
		WIS = adv.Stats.WIS,
		LCK = adv.Stats.LCK,
	}
	local passives: { string } = {}
	local slots: { Types.EquipmentSlot } = { "Weapon", "Armor", "Artifact" }
	for _, slot in ipairs(slots) do
		local itemId = (adv.Equipment :: any)[slot]
		if itemId then
			local item = inventory[itemId]
			if item then
				for statKey, bonus in pairs(item.StatBonuses) do
					if (eff :: any)[statKey] ~= nil then
						(eff :: any)[statKey] = math.min(25, (eff :: any)[statKey] + bonus)
					end
				end
				if item.PassiveId then
					table.insert(passives, item.PassiveId)
				end
			end
		end
	end

	return eff, passives
end

function StatCalculator.CalculateUnitCombatPower(
	adv: Types.AdventurerData,
	inventory: { [string]: Types.ItemData }
): { MaxHp: number, Atk: number, Def: number, Heal: number, CritChance: number, EffOvr: number }
	local def = ClassesConfig[adv.ClassId]
	local eff = StatCalculator.CalculateEffectiveStats(adv, inventory)
	local effOvr = StatCalculator.CalculateOverall(eff, adv.ClassId)

	-- Apply morale/condition multipliers after scaling 1-20 -> internal (x5) so display stats stay exact integers
	local moraleMult = 0.94 + (math.clamp(adv.Morale, 0, 100) / 100) * 0.10
	local condMult = if adv.Condition < 40 then 0.92 else 1.0
	local mult = moraleMult * condMult * GameConfig.STAT_INTERNAL_SCALE

	local iStr = eff.STR * mult
	local iDex = eff.DEX * mult
	local iInt = eff.INT * mult
	local iVit = eff.VIT * mult
	local iWis = eff.WIS * mult
	local iLck = eff.LCK * mult

	local maxHp = math.floor(def.BaseHp + iVit * 2.4 + adv.Level * 8)
	local atk = math.floor(
		def.BaseAtk
			+ iStr * (def.Weights.STR * 1.45)
			+ iDex * (def.Weights.DEX * 1.45)
			+ iInt * (def.Weights.INT * 1.55)
			+ iWis * (def.Weights.WIS * 0.9)
	)
	local defense = math.floor(def.BaseDef + iVit * 0.35 + iDex * 0.18 + iWis * 0.12)
	local heal = math.floor(def.HealFactor * (14 + iWis * 0.85 + iInt * 0.35))
	local crit = math.clamp(0.06 + (iLck * 0.0022) + (iDex * 0.0012), 0.05, 0.45)

	return {
		MaxHp = maxHp,
		Atk = atk,
		Def = defense,
		Heal = heal,
		CritChance = crit,
		EffOvr = effOvr,
	}
end

function StatCalculator.GetMentalWarnings(mental: Types.HiddenMentalStats): { string }
	local warnings: { string } = {}
	if mental.Bravery <= 8 then
		table.insert(warnings, "Shaken Under Pressure")
	elseif mental.Bravery >= 15 then
		table.insert(warnings, "Fearless Heart")
	end
	if mental.Tactics <= 8 then
		table.insert(warnings, "Erratic Tactician")
	elseif mental.Tactics >= 15 then
		table.insert(warnings, "Sharp Tactician")
	end
	if mental.Composure <= 8 then
		table.insert(warnings, "Rattled by Chaos")
	elseif mental.Composure >= 15 then
		table.insert(warnings, "Iron Composure")
	end
	return warnings
end

function StatCalculator.CalculateWeeklyWage(
	ovr: number,
	potential: Types.PotentialGrade,
	age: number
): number
	local potMult = (GameConfig.POTENTIAL_MULTIPLIERS :: any)[potential] or 1.0
	local ageMult = if age >= GameConfig.AGE_DECLINE_START then 0.88 elseif age <= 20 then 0.78 else 1.0
	local raw = (math.max(25, ovr) ^ 1.85) * 0.055 * potMult * ageMult
	return math.max(25, math.floor(raw / 5 + 0.5) * 5)
end

function StatCalculator.CalculateValuation(adv: Types.AdventurerData, currentDay: number): number
	local potMult = (GameConfig.POTENTIAL_MULTIPLIERS :: any)[adv.Potential] or 1.0
	local ageMult = 1.0
	if adv.Age <= 21 then
		ageMult = 1.24
	elseif adv.Age <= 26 then
		ageMult = 1.12
	elseif adv.Age <= 29 then
		ageMult = 1.0
	elseif adv.Age <= 33 then
		ageMult = 0.74
	else
		ageMult = 0.45
	end
	local fameMult = 1.0 + math.min(0.65, adv.Fame * 0.004)
	local daysLeft = math.max(0, adv.Contract.ExpiryDay - currentDay)
	local yearsLeft = daysLeft / GameConfig.DAYS_PER_YEAR
	local contractMult = 0.65 + math.min(0.55, yearsLeft * 0.22)
	local raw = (math.max(30, adv.Overall) ^ 2.32) * 0.075 * potMult * ageMult * fameMult * contractMult
	return math.max(120, math.floor(raw / 10 + 0.5) * 10)
end

function StatCalculator.GetYearAndDay(totalDay: number): (number, number)
	local safeDay = math.max(1, totalDay)
	local year = math.floor((safeDay - 1) / GameConfig.DAYS_PER_YEAR) + 1
	local dayOfYear = ((safeDay - 1) % GameConfig.DAYS_PER_YEAR) + 1
	return year, dayOfYear
end

function StatCalculator.FormatDate(totalDay: number): string
	local year, dayOfYear = StatCalculator.GetYearAndDay(totalDay)
	return string.format("Year %d, Day %d", year, dayOfYear)
end

function StatCalculator.FormatNumber(amount: number): string
	local rounded = math.floor(amount + 0.5)
	local sign = if rounded < 0 then "-" else ""
	local s = tostring(math.abs(rounded))
	local out = s:reverse():gsub("(%d%d%d)", "%1,"):reverse()
	if out:sub(1, 1) == "," then
		out = out:sub(2)
	end
	return sign .. out
end

function StatCalculator.FormatGold(amount: number): string
	return StatCalculator.FormatNumber(amount) .. " Gold"
end

function StatCalculator.DeepCopy<T>(orig: T): T
	if type(orig) ~= "table" then
		return orig
	end
	local copy: any = {}
	for k, v in pairs(orig :: any) do
		copy[k] = StatCalculator.DeepCopy(v)
	end
	return copy :: T
end

return StatCalculator

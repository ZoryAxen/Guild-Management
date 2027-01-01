--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Types = require(ReplicatedStorage.Shared.Types)
local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local ClassesConfig = require(ReplicatedStorage.Shared.Config.ClassesConfig)
local FacilitiesConfig = require(ReplicatedStorage.Shared.Config.FacilitiesConfig)
local StatCalculator = require(ReplicatedStorage.Shared.Util.StatCalculator)

local FacilityService = {}

local SPECIALIST_NAMES = {
	"Master Aldric", "Sister Maren", "Captain Torin", "Scholar Vael",
	"Quartermaster Bram", "Lady Isolde", "Brother Gideon", "Steward Corin",
}

local function pushChronicle(state: Types.GuildState, tag: "Rival" | "Calamity" | "Guild" | "World", text: string)
	if not state.Chronicle then
		state.Chronicle = {}
	end
	table.insert(state.Chronicle, 1, {
		Id = string.format("chr_%d_%d", state.CurrentDay, math.random(1000, 9999)),
		Day = state.CurrentDay,
		Tag = tag,
		Text = text,
	})
	while #state.Chronicle > GameConfig.MAX_CHRONICLE_ITEMS do
		table.remove(state.Chronicle)
	end
end

function FacilityService.CreateInitialFacilities(): { [Types.FacilityId]: Types.FacilityState }
	local out: { [Types.FacilityId]: Types.FacilityState } = {}
	for _, id in ipairs(FacilitiesConfig.Order) do
		out[id] = {
			Id = id,
			Level = 1,
			Staff = nil,
		}
	end
	return out
end

function FacilityService.GetGuildModifiers(state: Types.GuildState): Types.GuildModifiers
	local qLvl = state.Facilities.Quarters.Level
	local tLvl = state.Facilities.TrainingGrounds.Level
	local iLvl = state.Facilities.Infirmary.Level
	local sLvl = state.Facilities.ScoutingBureau.Level
	local trLvl = state.Facilities.Treasury.Level

	local qStaff = state.Facilities.Quarters.Staff ~= nil
	local tStaff = state.Facilities.TrainingGrounds.Staff ~= nil
	local iStaff = state.Facilities.Infirmary.Staff ~= nil
	local sStaff = state.Facilities.ScoutingBureau.Staff ~= nil
	local trStaff = state.Facilities.Treasury.Staff ~= nil

	local rosterCaps = { 10, 14, 18, 22, 25 }
	local squadCaps = { 2, 2, 3, 3, 3 }
	local moraleBases = { 55, 62, 69, 76, 82 }
	local xpMults = { 1.00, 1.12, 1.25, 1.38, 1.52 }
	local btBonus = { 0.00, 0.03, 0.06, 0.10, 0.15 }
	local healMults = { 1.00, 1.18, 1.36, 1.55, 1.75 }
	local deathSave = { 0.00, 0.08, 0.16, 0.24, 0.32 }
	local scoutClarity = { 0.28, 0.38, 0.48, 0.58, 0.68 }
	local scoutSpeed = { 1.00, 1.25, 1.50, 1.80, 2.15 }
	local appraisal = { 1.00, 1.08, 1.16, 1.25, 1.35 }
	local passiveGold = { 120, 240, 400, 620, 900 }

	local wageUpkeepMult = if qStaff then 0.88 else 1.0
	local upkeep = 0
	for _, id in ipairs(FacilitiesConfig.Order) do
		local fac = state.Facilities[id]
		local def = FacilitiesConfig.Defs[id]
		upkeep += def.WeeklyUpkeep[fac.Level] or 40
		if fac.Staff then
			upkeep += fac.Staff.WeeklySalary
		end
	end
	upkeep = math.floor(upkeep * wageUpkeepMult + 0.5)

	return {
		RosterCap = rosterCaps[qLvl] or 10,
		MaxConcurrentSquads = squadCaps[qLvl] or 2,
		MoraleBaseline = (moraleBases[qLvl] or 55) + (if qStaff then 8 else 0),
		WageUpkeepMult = wageUpkeepMult,
		XpMultiplier = (xpMults[tLvl] or 1.0) + (if tStaff then 0.15 else 0),
		BreakthroughBonus = (btBonus[tLvl] or 0) + (if tStaff then 0.04 else 0),
		InjuryRecoveryMult = (healMults[iLvl] or 1.0) + (if iStaff then 0.20 else 0),
		DeathSaveBonus = (deathSave[iLvl] or 0) + (if iStaff then 0.12 else 0),
		ScoutingClarity = math.min(0.95, (scoutClarity[sLvl] or 0.28) + (if sStaff then 0.12 else 0)),
		ScoutingSpeed = (scoutSpeed[sLvl] or 1.0) + (if sStaff then 0.15 else 0),
		EarlyMentalRevealBonus = if sStaff then 0.25 else 0,
		AppraisalMult = (appraisal[trLvl] or 1.0) + (if trStaff then 0.10 else 0),
		PassiveWeeklyGold = (passiveGold[trLvl] or 120) + (if trStaff then 140 else 0),
		WeeklyFacilityUpkeep = upkeep,
	}
end

function FacilityService.UpgradeFacility(state: Types.GuildState, facilityId: Types.FacilityId): (boolean, string)
	local fac = state.Facilities[facilityId]
	local def = FacilitiesConfig.Defs[facilityId]
	if not fac or not def then
		return false, "Invalid facility."
	end
	if fac.Level >= def.MaxLevel then
		return false, def.Name .. " is already at max level."
	end
	local cost = def.UpgradeCosts[fac.Level + 1]
	if state.Gold < cost then
		return false, "Not enough gold to upgrade " .. def.Name .. "."
	end
	state.Gold -= cost
	fac.Level += 1
	return true, string.format("Upgraded %s to Level %d.", def.Name, fac.Level)
end

function FacilityService.HireSpecialistStaff(state: Types.GuildState, facilityId: Types.FacilityId): (boolean, string)
	local fac = state.Facilities[facilityId]
	local def = FacilitiesConfig.Defs[facilityId]
	if not fac or not def then
		return false, "Invalid facility."
	end
	if state.Gold < def.StaffHireCost then
		return false, "Not enough gold to hire specialist."
	end
	state.Gold -= def.StaffHireCost
	local name = SPECIALIST_NAMES[math.random(1, #SPECIALIST_NAMES)]
	fac.Staff = {
		Id = "stf_" .. tostring(math.floor(os.clock() * 1000) % 100000),
		Name = name,
		Role = facilityId,
		Rating = math.random(70, 88),
		WeeklySalary = def.StaffWeeklySalary,
		IsRetiredVeteran = false,
		SourceAdventurerName = nil,
	}
	return true, string.format("Hired %s to lead %s.", name, def.Name)
end

function FacilityService.AssignRetiredVeteranAsStaff(
	state: Types.GuildState,
	adv: Types.AdventurerData,
	facilityId: Types.FacilityId
): (boolean, string)
	local fac = state.Facilities[facilityId]
	local def = FacilitiesConfig.Defs[facilityId]
	if not fac or not def then
		return false, "Invalid facility."
	end
	fac.Staff = {
		Id = "stf_vet_" .. adv.Id,
		Name = adv.Name .. " (Vet)",
		Role = facilityId,
		Rating = math.clamp(adv.Overall + 12, 65, 99),
		WeeklySalary = math.max(30, math.floor(def.StaffWeeklySalary * 0.7)),
		IsRetiredVeteran = true,
		SourceAdventurerName = adv.Name,
	}
	return true, string.format("%s retired into %s staff.", adv.Name, def.Name)
end

function FacilityService.AssignTraining(
	state: Types.GuildState,
	advId: string,
	focusStat: Types.CoreStatKey | "Sparring"
): (boolean, string)
	local adv = state.Roster[advId]
	if not adv or adv.IsDead then
		return false, "Adventurer not found."
	end
	if adv.IsMercenary then
		return false, "Mercenaries cannot enter Training Grounds cycles."
	end
	if adv.AssignedExpeditionId then
		return false, adv.Name .. " is currently deployed on an expedition."
	end
	if adv.Injury then
		return false, adv.Name .. " is recovering from an injury."
	end
	if adv.TrainingTaskId then
		return false, adv.Name .. " is already in a training cycle."
	end
	if not state.ActiveTraining then
		state.ActiveTraining = {}
	end
	local tLvl = state.Facilities.TrainingGrounds.Level
	local maxSlots = if tLvl >= 3 then 3 else 2
	if #state.ActiveTraining >= maxSlots then
		return false, string.format("Training Grounds full (%d/%d). Upgrade to expand slots.", #state.ActiveTraining, maxSlots)
	end
	local hasDrillmaster = state.Facilities.TrainingGrounds.Staff ~= nil
	local days = math.max(2, GameConfig.TRAINING_CYCLE_DAYS - (if hasDrillmaster then 1 else 0))
	local taskId = string.format("tr_%s_%d", advId, state.CurrentDay)
	adv.TrainingTaskId = taskId
	table.insert(state.ActiveTraining, {
		Id = taskId,
		AdvId = advId,
		FocusStat = focusStat,
		StartedDay = state.CurrentDay,
		DaysRemaining = days,
		TotalDays = days,
	})
	return true, string.format("Assigned %s to %d-day %s training.", adv.Name, days, tostring(focusStat))
end

function FacilityService.CancelTraining(state: Types.GuildState, advId: string): (boolean, string)
	local list = state.ActiveTraining or {}
	for i, tr in ipairs(list) do
		if tr.AdvId == advId then
			table.remove(list, i)
			local adv = state.Roster[advId]
			if adv then adv.TrainingTaskId = nil end
			return true, "Training cycle canceled."
		end
	end
	return false, "No active training found for that hero."
end

function FacilityService.TickTrainingCycles(state: Types.GuildState): { string }
	local completed: { string } = {}
	if not state.ActiveTraining or #state.ActiveTraining == 0 then
		return completed
	end
	local mods = FacilityService.GetGuildModifiers(state)
	for i = #state.ActiveTraining, 1, -1 do
		local tr = state.ActiveTraining[i]
		tr.DaysRemaining -= 1
		if tr.DaysRemaining <= 0 then
			table.remove(state.ActiveTraining, i)
			local adv = state.Roster[tr.AdvId]
			if adv and not adv.IsDead then
				adv.TrainingTaskId = nil
				local xpGain = math.floor(85 * mods.XpMultiplier)
				adv.Xp += xpGain
				local note = string.format("%s finished %s training (+%d XP)", adv.Name, tostring(tr.FocusStat), xpGain)

				-- Progressive Mental Reveal through safe sparring
				adv.DelvesObserved = (adv.DelvesObserved or 0) + 1
				if adv.MentalRevealStage < 1 and adv.DelvesObserved >= 1 then
					adv.MentalRevealStage = 1
					note ..= " — early temperament observed!"
				elseif adv.MentalRevealStage < 2 and adv.DelvesObserved >= 2 then
					adv.MentalRevealStage = 2
					note ..= " — exact Mental Stats revealed!"
				end

				-- Chance to bump exact 1-20 stat
				if tr.FocusStat ~= "Sparring" and adv.Overall < adv.PotentialCap then
					local gainChance = 0.55 + mods.BreakthroughBonus + (if table.find(adv.HiddenTraits, "Prodigy") then 0.20 else 0)
					if math.random() < gainChance then
						local key = tr.FocusStat :: Types.CoreStatKey
						local cur = (adv.Stats :: any)[key]
						if cur < GameConfig.STAT_MAX then
							(adv.Stats :: any)[key] = cur + 1
							adv.Overall = StatCalculator.CalculateOverall(adv.Stats, adv.ClassId)
							note ..= string.format(" [+1 %s!]", key)
						end
					end
				end

				-- Check XP level-up
				local needed = 120 + adv.Level * 55
				while adv.Xp >= needed and adv.Level < 25 do
					adv.Xp -= needed
					adv.Level += 1
					if adv.Overall < adv.PotentialCap then
						local def = ClassesConfig[adv.ClassId]
						local bestKey: Types.CoreStatKey = "STR"
						local bestW = 0
						for k, w in pairs(def.Weights) do
							if w > bestW then
								bestW = w
								bestKey = k :: Types.CoreStatKey
							end
						end
						(adv.Stats :: any)[bestKey] = math.min(GameConfig.STAT_MAX, (adv.Stats :: any)[bestKey] + 1)
						adv.Overall = StatCalculator.CalculateOverall(adv.Stats, adv.ClassId)
					end
					needed = 120 + adv.Level * 55
				end
				adv.Valuation = StatCalculator.CalculateValuation(adv, state.CurrentDay)
				pushChronicle(state, "Guild", note)
				table.insert(completed, adv.Name)
			end
		end
	end
	return completed
end

return FacilityService

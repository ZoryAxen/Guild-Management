--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Types = require(ReplicatedStorage.Shared.Types)
local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local ClassesConfig = require(ReplicatedStorage.Shared.Config.ClassesConfig)
local StatCalculator = require(ReplicatedStorage.Shared.Util.StatCalculator)

local FacilityService = require(script.Parent.FacilityService)
local MarketService = require(script.Parent.MarketService)
local DungeonEngine = require(script.Parent.DungeonEngine)
local EventService = require(script.Parent.EventService)
local CalamityService = require(script.Parent.CalamityService)
local RivalGuildService = require(script.Parent.RivalGuildService)

local DayCycleService = {}

export type InterruptInfo = {
	Interrupted: boolean,
	Reason: string?,
	Category: string?,
}

function DayCycleService.AdvanceDay(userId: number, state: Types.GuildState): (boolean, string, InterruptInfo)
	-- Off-Season: wages/upkeep frozen until player opts into Year N+1
	if state.Calamity and state.Calamity.InOffSeason then
		return false, "Off-Season — open War Ledger to begin Year " .. tostring(state.Calamity.YearNumber + 1) .. ".", {
			Interrupted = true,
			Reason = "Off-Season active (wages frozen)",
			Category = "Calamity",
		}
	end

	-- Block if urgent Priority Inbox item requires response
	for _, ev in ipairs(state.Inbox) do
		if ev.RequiresResponse and not ev.Resolved then
			return false, "Priority Inbox writ requires your response before advancing!", {
				Interrupted = true,
				Reason = "Priority Writ: " .. ev.Title,
				Category = "Inbox",
			}
		end
	end

	state.CurrentDay += 1
	local mods = FacilityService.GetGuildModifiers(state)
	local year, dayOfYear = StatCalculator.GetYearAndDay(state.CurrentDay)

	local interrupt: InterruptInfo = { Interrupted = false, Reason = nil, Category = nil }
	local function setInterrupt(category: string, reason: string)
		if not interrupt.Interrupted then
			interrupt.Interrupted = true
			interrupt.Category = category
			interrupt.Reason = reason
		end
	end

	-- 0. Tick Campaign Scar recovery
	if state.Calamity and state.Calamity.CampaignScarDaysLeft > 0 then
		state.Calamity.CampaignScarDaysLeft -= 1
	end

	-- 1. Daily recovery, morale drift, and passive prospect training
	local healedNames: { string } = {}
	for _, adv in pairs(state.Roster) do
		if not adv.IsDead then
			if not adv.AssignedExpeditionId then
				adv.Condition = math.min(100, adv.Condition + 12)
			end
			if adv.Injury then
				local healStep = mods.InjuryRecoveryMult
				adv.Injury.DaysRemaining -= math.max(1, math.floor(healStep + (if math.random() < (healStep % 1) then 1 else 0)))
				if adv.Injury.DaysRemaining <= 0 then
					local injName = adv.Injury.Name
					adv.Injury = nil
					table.insert(healedNames, adv.Name)
					EventService.PushChronicle(state, "Guild", string.format("%s recovered from %s and is cleared to deploy.", adv.Name, injName))
				end
			end
			if adv.Morale < mods.MoraleBaseline then
				adv.Morale = math.min(mods.MoraleBaseline, adv.Morale + 2)
			elseif adv.Morale > mods.MoraleBaseline + 20 then
				adv.Morale = math.max(mods.MoraleBaseline + 20, adv.Morale - 1)
			end
			-- Gentle passive development for youth (exact 1-20 scale)
			if not adv.AssignedExpeditionId and adv.Age <= 23 and adv.Overall < adv.PotentialCap then
				local growChance = 0.015 * mods.XpMultiplier + (if table.find(adv.HiddenTraits, "Prodigy") then 0.012 else 0)
				if math.random() < growChance then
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
			end
			adv.Valuation = StatCalculator.CalculateValuation(adv, state.CurrentDay)
		end
	end
	if #healedNames > 0 and state.InterruptPrefs and state.InterruptPrefs.PauseOnInjuryRecovered then
		setInterrupt("Injury", "Cleared to deploy: " .. table.concat(healedNames, ", "))
	end

	-- 2. Tick Training Grounds cycles
	local finishedTraining = FacilityService.TickTrainingCycles(state)
	if #finishedTraining > 0 then
		setInterrupt("Training", "Training complete: " .. table.concat(finishedTraining, ", "))
	end

	-- 3. Advance Market Scouting (pauses Smart Clock when full scout report completes)
	local scoutDone = MarketService.AdvanceScouting(state)
	if #scoutDone > 0 then
		setInterrupt("Scout", "Scout report complete: " .. table.concat(scoutDone, ", "))
	end

	-- 4. Offline Rival Guild Activity (non-blocking Chronicle feed)
	RivalGuildService.TickDailyRivalActivity(state)

	-- 5. Auto-Refresh Open Market every 14 days
	if state.CurrentDay - state.LastMarketRefreshDay >= GameConfig.MARKET_AUTO_REFRESH_DAYS then
		MarketService.RefreshMarket(state, true)
		EventService.PushChronicle(state, "World", "Transfer Ledger listings rotated with fresh guild recruits.")
	end

	-- 6. Check Salvage Contract expirations
	if state.SalvageContracts then
		for i = #state.SalvageContracts, 1, -1 do
			local sal = state.SalvageContracts[i]
			local left = sal.ExpiresOnDay - state.CurrentDay
			if left <= 0 then
				EventService.PushChronicle(state, "Guild", string.format("Salvage expired: %d fallen item(s) lost permanently in %s.", #sal.Items, sal.DungeonName))
				table.remove(state.SalvageContracts, i)
			elseif left == 1 then
				setInterrupt("Salvage", string.format("Salvage expires tomorrow in %s!", sal.DungeonName))
			end
		end
	end

	-- 7. Advance Auto-Resolve Expeditions
	local finishedExps = DungeonEngine.AdvanceAutoExpeditions(userId, state)
	if #finishedExps > 0 then
		setInterrupt("Expedition", "Expedition resolved: " .. table.concat(finishedExps, ", "))
	end

	-- 8. Refresh Side Contracts board gently
	CalamityService.RefreshSideContracts(state, false)

	-- 9. Weekly Financial Settlement (with Steward WageUpkeepMult & loan auto-repay)
	if state.CurrentDay % GameConfig.DAYS_PER_WEEK == 0 then
		local wages = 0
		for _, adv in pairs(state.Roster) do
			if not adv.IsDead and not adv.IsMercenary then
				wages += math.floor(adv.Contract.WeeklyWage * mods.WageUpkeepMult + 0.5)
			end
		end
		local totalExpense = wages + mods.WeeklyFacilityUpkeep
		local income = mods.PassiveWeeklyGold
		local loanPaid = MarketService.ApplyLoanAutoRepayment(state, income)
		state.Gold += (income - loanPaid - totalExpense)
		state.WeeklyLastIncome = income
		state.WeeklyLastExpense = totalExpense

		local insolventNote = if state.Gold < 0 then "\nWARNING: Treasury in deficit! Open Guildhall -> Ledger for an Emergency Bailout." else ""
		EventService.PushChronicle(
			state,
			"Guild",
			string.format("Weekly Ledger: +%s income, -%s wages/upkeep (Net %s).", StatCalculator.FormatGold(income), StatCalculator.FormatGold(totalExpense), StatCalculator.FormatGold(income - loanPaid - totalExpense))
		)
		if state.Gold < 0 then
			setInterrupt("Finance", "Insolvency warning! Treasury dropped to " .. StatCalculator.FormatGold(state.Gold))
			table.insert(state.Inbox, 1, {
				Id = "evt_fin_" .. tostring(state.CurrentDay),
				Day = state.CurrentDay,
				Category = "Finance",
				Title = "Insolvency Warning — " .. StatCalculator.FormatDate(state.CurrentDay),
				Body = string.format(
					"Treasury Income: +%s\nRoster Wages: -%s\nFacility & Staff Upkeep: -%s\nCurrent Balance: %s%s",
					StatCalculator.FormatGold(income),
					StatCalculator.FormatGold(wages),
					StatCalculator.FormatGold(mods.WeeklyFacilityUpkeep),
					StatCalculator.FormatGold(state.Gold),
					insolventNote
				),
				Read = false,
				RequiresResponse = false,
				Resolved = true,
				ExpiresOnDay = nil,
				Choices = nil,
				Meta = nil,
				Report = nil,
			})
		else
			setInterrupt("Finance", "Wage Day settled (" .. StatCalculator.FormatGold(state.Gold) .. " remaining)")
		end
	end

	-- 10. New Year Aging Rollover
	if dayOfYear == 1 and year > 1 then
		for _, adv in pairs(state.Roster) do
			if not adv.IsDead and not adv.IsMercenary then
				adv.Age += 1
				adv.Contract.YearsRemaining = math.max(0, math.floor((adv.Contract.ExpiryDay - state.CurrentDay) / GameConfig.DAYS_PER_YEAR + 0.5))
				if adv.Age >= GameConfig.AGE_DECLINE_START then
					adv.Stats.VIT = math.max(4, adv.Stats.VIT - 1)
					adv.Overall = StatCalculator.CalculateOverall(adv.Stats, adv.ClassId)
				end
				adv.Valuation = StatCalculator.CalculateValuation(adv, state.CurrentDay)
			end
		end
		EventService.PushChronicle(state, "World", string.format("Year %d dawns. Adventurers have aged by 1 year.", year))
	end

	-- 11. Check Vanguard Checkpoints (Days 30, 60, 90) & Day 120 Calamity Raid
	local calHit, calMsg = CalamityService.CheckVanguardMilestone(state)
	if calHit and calMsg then
		setInterrupt("Calamity", calMsg)
	end

	-- 12. Expire overdue Priority writs & evaluate new daily events
	EventService.ExpireOverdueInbox(state)
	local evtHit, evtMsg = EventService.EvaluateDailyEvents(state)
	if evtHit and evtMsg then
		setInterrupt("Inbox", evtMsg)
	end

	return true, StatCalculator.FormatDate(state.CurrentDay), interrupt
end

return DayCycleService

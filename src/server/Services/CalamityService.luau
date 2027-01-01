--!strict

-- Strictly single-player PvE Calamity Raid, War Ledger, Side Contracts & Horizon Deadlines.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Types = require(ReplicatedStorage.Shared.Types)
local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local CalamityConfig = require(ReplicatedStorage.Shared.Config.CalamityConfig)
local StatCalculator = require(ReplicatedStorage.Shared.Util.StatCalculator)

local CalamityService = {}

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

local function pickNextLordId(prevLordId: Types.CalamityLordId?): Types.CalamityLordId
	if not prevLordId then
		return CalamityConfig.Order[1]
	end
	for i, id in ipairs(CalamityConfig.Order) do
		if id == prevLordId then
			local nextIdx = (i % #CalamityConfig.Order) + 1
			return CalamityConfig.Order[nextIdx]
		end
	end
	return CalamityConfig.Order[1]
end

function CalamityService.CreateInitialCalamity(
	yearNumber: number,
	prevLordId: Types.CalamityLordId?,
	ironman: boolean?
): Types.CalamityState
	local lordId = pickNextLordId(prevLordId)
	local def = CalamityConfig.Defs[lordId]
	local aspects: { Types.CalamityAspectState } = {}
	for _, a in ipairs(def.Aspects) do
		table.insert(aspects, {
			Id = a.Id,
			Name = a.Name,
			EffectSummary = a.EffectSummary,
			Neutralized = false,
			NeutralizedDay = nil,
		})
	end
	return {
		YearNumber = yearNumber,
		LordId = lordId,
		LordName = def.Name,
		LordTitle = def.Title,
		RaidDay = yearNumber * GameConfig.CALAMITY_RAID_DAY,
		Aspects = aspects,
		EnragedDesperation = false,
		VanguardStatus = {
			[30] = "Pending",
			[60] = "Pending",
			[90] = "Pending",
		},
		Relay = nil,
		CampaignOutcome = nil,
		CampaignScarDaysLeft = 0,
		IronmanMode = ironman == true,
		InOffSeason = false,
		VictoriesCount = 0,
	}
end

function CalamityService.NeutralizeAspect(state: Types.GuildState, aspectId: string): (boolean, string)
	local cal = state.Calamity
	local neutralizedCount = 0
	local targetName: string? = nil
	for _, a in ipairs(cal.Aspects) do
		if a.Id == aspectId and not a.Neutralized then
			a.Neutralized = true
			a.NeutralizedDay = state.CurrentDay
			targetName = a.Name
		end
		if a.Neutralized then
			neutralizedCount += 1
		end
	end
	if not targetName then
		return false, "Aspect already neutralized or not found."
	end
	pushChronicle(state, "Calamity", string.format("Sabotage succeeded! %s has been neutralized on the War Ledger (%d/3).", targetName, neutralizedCount))

	if neutralizedCount >= 3 and not cal.EnragedDesperation then
		cal.EnragedDesperation = true
		table.insert(state.Inbox, 1, {
			Id = "evt_enraged_" .. tostring(state.CurrentDay),
			Day = state.CurrentDay,
			Category = "Calamity",
			Title = "Warning: Enraged Desperation Triggered",
			Body = string.format(
				"All 3 Aspects of %s have been shattered! Cornered and furious, the Calamity Lord gains +20%% ATK and +15%% HP for the Day %d finale.",
				cal.LordName,
				cal.RaidDay
			),
			Read = false,
			RequiresResponse = false,
			Resolved = true,
			ExpiresOnDay = nil,
			Choices = nil,
			Meta = nil,
			Report = nil,
		})
	end
	return true, string.format("Neutralized Aspect: %s (%d/3).", targetName, neutralizedCount)
end

function CalamityService.RefreshSideContracts(state: Types.GuildState, force: boolean?)
	if not state.SideContracts then
		state.SideContracts = {}
	end
	-- Keep active Vanguard or non-expired incomplete contracts unless forced
	local kept: { Types.SideContract } = {}
	for _, c in ipairs(state.SideContracts) do
		if c.Category == "Vanguard" and not c.Completed and c.ExpiresOnDay >= state.CurrentDay then
			table.insert(kept, c)
		elseif (not force) and (not c.Completed) and c.ExpiresOnDay >= state.CurrentDay then
			table.insert(kept, c)
		end
	end

	local cal = state.Calamity
	local lordDef = CalamityConfig.Defs[cal.LordId]
	local hasPowerUp = 0
	local hasSabotage = 0
	for _, c in ipairs(kept) do
		if c.Category == "PowerUp" then hasPowerUp += 1 end
		if c.Category == "Sabotage" then hasSabotage += 1 end
	end

	local tier = math.max(1, state.GuildTier or 1)
	-- Ensure 2 Power-Up contracts (gold/XP/relic progression)
	local powerTemplates = {
		{ Title = "Border Road Bounty", DungeonId = "cellar_crypts", Days = 2, Risk = "Low", Ovr = 48, Gold = 360, Xp = 120, Desc = "Clear restless bone patrols to refill guild coffers.", Impact = "Gold & Prospect XP" },
		{ Title = "Relic Recovery Sweep", DungeonId = "moss_ruins", Days = 3, Risk = "Moderate", Ovr = 56, Gold = 580, Xp = 175, Desc = "Secure sunken shrine caches ahead of rival guilds.", Impact = "Relic & Gold Boost" },
		{ Title = "Veteran Drill Contract", DungeonId = "milestone_ashen_stronghold", Days = 3, Risk = "High", Ovr = 64, Gold = 950, Xp = 290, Desc = "Battle-harden your core squad in a fortified stronghold.", Impact = "High XP & Prestige" },
	}
	for i = hasPowerUp + 1, 2 do
		local tpl = powerTemplates[math.clamp(i + (if tier >= 2 then 1 else 0), 1, #powerTemplates)]
		table.insert(kept, {
			Id = string.format("sc_pwr_%d_%d", state.CurrentDay, i),
			Title = tpl.Title,
			Category = "PowerUp",
			DungeonId = tpl.DungeonId,
			DurationDays = tpl.Days,
			RiskRating = tpl.Risk :: any,
			RecommendedOvr = tpl.Ovr,
			GoldReward = math.floor(tpl.Gold * (1 + (cal.YearNumber - 1) * 0.25)),
			XpReward = math.floor(tpl.Xp * (1 + (cal.YearNumber - 1) * 0.20)),
			TargetAspectId = nil,
			ExpiresOnDay = state.CurrentDay + 14,
			Description = tpl.Desc,
			ImpactLabel = tpl.Impact,
			Completed = false,
		})
	end

	-- Ensure up to 2 Sabotage contracts tied to un-neutralized Calamity Aspects
	if hasSabotage < 2 then
		for _, aspect in ipairs(cal.Aspects) do
			if hasSabotage >= 2 then break end
			if not aspect.Neutralized then
				local alreadyListed = false
				for _, c in ipairs(kept) do
					if c.TargetAspectId == aspect.Id then
						alreadyListed = true
						break
					end
				end
				if not alreadyListed then
					local aspectDef: any = nil
					for _, ad in ipairs(lordDef.Aspects) do
						if ad.Id == aspect.Id then aspectDef = ad break end
					end
					if aspectDef then
						hasSabotage += 1
						table.insert(kept, {
							Id = string.format("sc_sab_%s_%d", aspect.Id, state.CurrentDay),
							Title = aspectDef.SabotageTitle,
							Category = "Sabotage",
							DungeonId = lordDef.DungeonId,
							DurationDays = 3,
							RiskRating = if cal.YearNumber >= 2 then "High" else "Moderate",
							RecommendedOvr = 54 + (cal.YearNumber - 1) * 10,
							GoldReward = 480 * cal.YearNumber,
							XpReward = 210 * cal.YearNumber,
							TargetAspectId = aspect.Id,
							ExpiresOnDay = state.CurrentDay + 16,
							Description = aspectDef.SabotageDesc,
							ImpactLabel = "Neutralizes: " .. aspect.Name,
							Completed = false,
						})
					end
				end
			end
		end
	end

	state.SideContracts = kept
end

function CalamityService.CheckVanguardMilestone(state: Types.GuildState): (boolean, string?)
	local cal = state.Calamity
	if cal.InOffSeason then
		return false, nil
	end
	local _, dayOfYear = StatCalculator.GetYearAndDay(state.CurrentDay)

	-- Check if any active Vanguard contract expired without being completed
	for i = #state.SideContracts, 1, -1 do
		local c = state.SideContracts[i]
		if c.Category == "Vanguard" and not c.Completed and state.CurrentDay > c.ExpiresOnDay then
			table.remove(state.SideContracts, i)
			for _, vDay in ipairs(GameConfig.VANGUARD_DAYS) do
				if cal.VanguardStatus[vDay] == "Active" then
					cal.VanguardStatus[vDay] = "Skipped"
				end
			end
			for _, adv in pairs(state.Roster) do
				if not adv.IsDead then
					adv.Morale = math.max(10, adv.Morale - 5)
				end
			end
			pushChronicle(state, "Calamity", "A Vanguard Checkpoint passed uncontested (-5 Guild Morale). Enemy scouts pressed closer.")
		end
	end

	-- Trigger new Vanguard Checkpoint on Days 30, 60, 90
	for _, vDay in ipairs(GameConfig.VANGUARD_DAYS) do
		if dayOfYear == vDay and cal.VanguardStatus[vDay] == "Pending" then
			cal.VanguardStatus[vDay] = "Active"
			local tpl = CalamityConfig.VanguardTemplates[vDay]
			if tpl then
				table.insert(state.SideContracts, 1, {
					Id = string.format("sc_van_%d_%d", cal.YearNumber, vDay),
					Title = tpl.Title,
					Category = "Vanguard",
					DungeonId = tpl.DungeonId,
					DurationDays = 2,
					RiskRating = tpl.RiskRating,
					RecommendedOvr = tpl.RecommendedOvr + (cal.YearNumber - 1) * 10,
					GoldReward = tpl.GoldReward * cal.YearNumber,
					XpReward = tpl.XpReward * cal.YearNumber,
					TargetAspectId = nil,
					ExpiresOnDay = state.CurrentDay + 7,
					Description = tpl.Description,
					ImpactLabel = "Optional 7d Skirmish (+Morale)",
					Completed = false,
				})
				local msg = string.format("Vanguard Checkpoint reached (Day %d): %s is available for 7 days.", vDay, tpl.Title)
				table.insert(state.Inbox, 1, {
					Id = string.format("evt_van_%d_%d", cal.YearNumber, vDay),
					Day = state.CurrentDay,
					Category = "Calamity",
					Title = tpl.Title,
					Body = tpl.Description .. "\n\nClearing it awards gold, relics, and +6 morale. Skipping is permitted with a mild -5 morale dip.",
					Read = false,
					RequiresResponse = false,
					Resolved = true,
					ExpiresOnDay = state.CurrentDay + 7,
					Choices = nil,
					Meta = nil,
					Report = nil,
				})
				return true, msg
			end
		end
	end

	-- Check Day 120 Calamity Raid Arrival
	if state.CurrentDay >= cal.RaidDay and not cal.CampaignOutcome and not cal.Relay then
		local msg = string.format("Day %d arrived! %s awaits at the War Ledger for the 2-Stage Relay Raid.", cal.RaidDay, cal.LordName)
		table.insert(state.Inbox, 1, {
			Id = string.format("evt_raid_ready_%d", cal.YearNumber),
			Day = state.CurrentDay,
			Category = "Calamity",
			Title = string.format("Calamity Raid: %s", cal.LordName),
			Body = string.format(
				"The 120-day prep horizon has ended. Open the War Ledger to launch Stage 1 (%s) -> Bench Swap -> Stage 2 (%s).",
				CalamityConfig.Defs[cal.LordId].Stage1Label,
				CalamityConfig.Defs[cal.LordId].Stage2Label
			),
			Read = false,
			RequiresResponse = false,
			Resolved = true,
			ExpiresOnDay = nil,
			Choices = nil,
			Meta = nil,
			Report = nil,
		})
		return true, msg
	end

	return false, nil
end

function CalamityService.GetCombatModifiersForRaid(state: Types.GuildState): {
	BossAtkMult: number,
	BossDefMult: number,
	BossHpMult: number,
	PoisonDotPct: number,
	HealingMult: number,
	BossReviveOnce: boolean,
	DreadCheckEvery2: boolean,
	ManaDrain: boolean,
	CrescendoAoE: boolean,
	WarHornBuff: boolean,
	Enraged: boolean,
}
	local cal = state.Calamity
	local mods = {
		BossAtkMult = 1.0 + (cal.YearNumber - 1) * 0.14,
		BossDefMult = 1.0 + (cal.YearNumber - 1) * 0.10,
		BossHpMult = 1.0 + (cal.YearNumber - 1) * 0.18,
		PoisonDotPct = 0,
		HealingMult = 1.0,
		BossReviveOnce = false,
		DreadCheckEvery2 = false,
		ManaDrain = false,
		CrescendoAoE = false,
		WarHornBuff = false,
		Enraged = cal.EnragedDesperation,
	}

	for _, a in ipairs(cal.Aspects) do
		if not a.Neutralized then
			if a.Id == "iron_phalanx" then mods.BossDefMult += 0.22
			elseif a.Id == "siege_forges" then mods.BossAtkMult += 0.18
			elseif a.Id == "war_horns" then mods.WarHornBuff = true
			elseif a.Id == "plague_censers" then mods.PoisonDotPct += 0.06
			elseif a.Id == "blighted_wells" then mods.HealingMult = 0.70
			elseif a.Id == "blood_ward" then mods.BossReviveOnce = true
			elseif a.Id == "dirge_bells" then mods.DreadCheckEvery2 = true
			elseif a.Id == "shroud_of_doubt" then mods.ManaDrain = true
			elseif a.Id == "choir_crescendo" then mods.CrescendoAoE = true
			end
		end
	end

	if cal.EnragedDesperation then
		mods.BossAtkMult *= CalamityConfig.EnragedDesperation.AtkMult
		mods.BossHpMult *= CalamityConfig.EnragedDesperation.HpMult
	end

	return mods
end

function CalamityService.ApplyCampaignOutcome(state: Types.GuildState, won: boolean): string
	local cal = state.Calamity
	cal.Relay = nil
	cal.InOffSeason = true

	if won then
		cal.CampaignOutcome = "Victory"
		cal.VictoriesCount = (cal.VictoriesCount or 0) + 1
		local goldPrize = 2200 * cal.YearNumber
		state.Gold += goldPrize
		state.Prestige += 260 * cal.YearNumber
		state.GuildTier = math.min(4, math.max(state.GuildTier, cal.YearNumber + 1))
		for _, adv in pairs(state.Roster) do
			if not adv.IsDead then
				adv.Morale = math.min(100, adv.Morale + 18)
				adv.Fame += 35
			end
		end
		local msg = string.format("CAMPAIGN VICTORY! %s has fallen! (+%s, +%d Prestige). Entering Off-Season.", cal.LordName, StatCalculator.FormatGold(goldPrize), 260 * cal.YearNumber)
		pushChronicle(state, "Calamity", msg)
		return msg
	else
		cal.CampaignOutcome = "Defeat"
		if cal.IronmanMode then
			local msg = string.format("IRONMAN CAMPAIGN LOST. %s broke the guild banner on Day %d.", cal.LordName, state.CurrentDay)
			pushChronicle(state, "Calamity", msg)
			return msg
		end
		-- Non-Ironman: apply Campaign Scar penalty instead of deleting save
		cal.CampaignScarDaysLeft = 30
		for _, adv in pairs(state.Roster) do
			if not adv.IsDead then
				local comp = adv.MentalStats.Composure or 10
				local trauma = if comp >= 14 then 6 elseif comp <= 8 then 18 else 12
				adv.Morale = math.max(10, adv.Morale - trauma)
			end
		end
		local msg = string.format("Calamity Defeat — Campaign Scar applied (30d market surcharge & Composure trauma). Your guild enters Off-Season to regroup.")
		pushChronicle(state, "Calamity", msg)
		return msg
	end
end

function CalamityService.BeginNextYearCampaign(state: Types.GuildState): (boolean, string)
	local cal = state.Calamity
	if not cal.InOffSeason then
		return false, "Next year campaign can only begin during Off-Season."
	end
	local prevWins = cal.VictoriesCount or 0
	local nextYear = cal.YearNumber + 1
	local prevLord = cal.LordId
	local ironman = cal.IronmanMode
	local scarDays = cal.CampaignScarDaysLeft

	local nextCal = CalamityService.CreateInitialCalamity(nextYear, prevLord, ironman)
	nextCal.VictoriesCount = prevWins
	nextCal.CampaignScarDaysLeft = scarDays
	nextCal.RaidDay = state.CurrentDay + GameConfig.CALAMITY_RAID_DAY
	state.Calamity = nextCal
	CalamityService.RefreshSideContracts(state, true)

	local msg = string.format("Year %d Campaign begun! Approaching Calamity: %s (Raid on Day %d).", nextYear, nextCal.LordName, nextCal.RaidDay)
	pushChronicle(state, "Calamity", msg)
	return true, msg
end

function CalamityService.ComputeHorizonDeadlines(state: Types.GuildState): ({ Types.PinnedDeadline }, { Types.PinnedDeadline })
	local all: { Types.PinnedDeadline } = {}
	local d = state.CurrentDay

	-- 1. Wage Day (every 7 days)
	local daysToWage = GameConfig.DAYS_PER_WEEK - (d % GameConfig.DAYS_PER_WEEK)
	if daysToWage == 0 then daysToWage = 7 end
	if not state.Calamity.InOffSeason then
		table.insert(all, {
			Id = "dl_wage",
			Label = "Wage Day",
			TargetDay = d + daysToWage,
			DaysLeft = daysToWage,
			Kind = "Wage",
		})
	end

	-- 2. Day 120 Calamity Raid
	if not state.Calamity.InOffSeason and not state.Calamity.CampaignOutcome then
		local left = math.max(0, state.Calamity.RaidDay - d)
		table.insert(all, {
			Id = "dl_calamity",
			Label = state.Calamity.LordName .. " Raid",
			TargetDay = state.Calamity.RaidDay,
			DaysLeft = left,
			Kind = "Calamity",
		})
	end

	-- 3. Next Vanguard Checkpoint
	local _, doy = StatCalculator.GetYearAndDay(d)
	for _, vDay in ipairs(GameConfig.VANGUARD_DAYS) do
		if state.Calamity.VanguardStatus[vDay] == "Pending" and vDay >= doy then
			table.insert(all, {
				Id = "dl_van_" .. tostring(vDay),
				Label = string.format("Vanguard (D%d)", vDay),
				TargetDay = d + (vDay - doy),
				DaysLeft = vDay - doy,
				Kind = "Vanguard",
			})
			break
		end
	end

	-- 4. Salvage Contract Expiries
	for _, sal in ipairs(state.SalvageContracts or {}) do
		local left = math.max(0, sal.ExpiresOnDay - d)
		table.insert(all, {
			Id = "dl_sal_" .. sal.Id,
			Label = "Salvage: " .. sal.DungeonName,
			TargetDay = sal.ExpiresOnDay,
			DaysLeft = left,
			Kind = "Salvage",
		})
	end

	-- 5. Active Expeditions
	for _, exp in pairs(state.ActiveExpeditions) do
		table.insert(all, {
			Id = "dl_exp_" .. exp.Id,
			Label = "Quest: " .. exp.DungeonName,
			TargetDay = d + math.max(0, exp.DaysRemaining),
			DaysLeft = math.max(0, exp.DaysRemaining),
			Kind = "Quest",
		})
	end

	-- 6. Active Training Cycles
	for _, tr in ipairs(state.ActiveTraining or {}) do
		local adv = state.Roster[tr.AdvId]
		table.insert(all, {
			Id = "dl_tr_" .. tr.Id,
			Label = "Training: " .. (if adv then adv.Name else tr.AdvId),
			TargetDay = d + math.max(0, tr.DaysRemaining),
			DaysLeft = math.max(0, tr.DaysRemaining),
			Kind = "Training",
		})
	end

	-- 7. Active Contract Expirations (within 25 days)
	for _, adv in pairs(state.Roster) do
		if not adv.IsDead and not adv.IsMercenary then
			local left = adv.Contract.ExpiryDay - d
			if left >= 0 and left <= 25 then
				table.insert(all, {
					Id = "dl_con_" .. adv.Id,
					Label = "Contract: " .. adv.Name,
					TargetDay = adv.Contract.ExpiryDay,
					DaysLeft = left,
					Kind = "Contract",
				})
			end
		end
	end

	table.sort(all, function(a, b)
		if a.DaysLeft == b.DaysLeft then
			return a.Label < b.Label
		end
		return a.DaysLeft < b.DaysLeft
	end)

	-- Pinned HUD deadlines: keep uncluttered (top 3 only, prioritizing Salvage/Calamity/Wage/Vanguard)
	local pinned: { Types.PinnedDeadline } = {}
	for _, dl in ipairs(all) do
		if #pinned >= 3 then break end
		table.insert(pinned, dl)
	end

	return pinned, all
end

return CalamityService

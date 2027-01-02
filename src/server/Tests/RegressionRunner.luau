--!strict

-- Layer 2 Server-Side Live Regression Suite (callable via Studio execute_luau)
-- Usage: require(game.ServerScriptService.Server.Tests.RegressionRunner).RunAll()

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Types = require(ReplicatedStorage.Shared.Types)
local DungeonsConfig = require(ReplicatedStorage.Shared.Config.DungeonsConfig)
local AdventurerGenerator = require(ServerScriptService.Server.Services.AdventurerGenerator)
local DungeonEngine = require(ServerScriptService.Server.Services.DungeonEngine)
local EventService = require(ServerScriptService.Server.Services.EventService)
local CalamityService = require(ServerScriptService.Server.Services.CalamityService)
local MarketService = require(ServerScriptService.Server.Services.MarketService)
local FacilityService = require(ServerScriptService.Server.Services.FacilityService)
local RivalGuildService = require(ServerScriptService.Server.Services.RivalGuildService)
local SaveService = require(ServerScriptService.Server.Services.SaveService)
local DayCycleService = require(ServerScriptService.Server.Services.DayCycleService)

local RegressionRunner = {}

local function makeFreshMockState(): Types.GuildState
	local roster: { [string]: Types.AdventurerData } = {}
	local classes: { Types.AdventurerClass } = { "Tank", "Warrior", "Mage", "Cleric", "Ranger" }
	for i, cls in ipairs(classes) do
		local adv = AdventurerGenerator.GenerateAdventurer(1, { ClassId = cls, CurrentDay = 1 })
		adv.Id = "reg_adv_" .. tostring(i)
		adv.DelvesObserved = 2
		adv.MentalRevealStage = 2
		roster[adv.Id] = adv
	end
	local state: Types.GuildState = {
		SchemaVersion = 2,
		GuildName = "Regression Guild",
		Gold = 5000,
		Prestige = 100,
		GuildTier = 1,
		CurrentDay = 1,
		HighestMilestone = 0,
		WeeklyLastIncome = 0,
		WeeklyLastExpense = 0,
		LastMarketRefreshDay = 1,
		SeedCounter = 1,
		Roster = roster,
		Inventory = {},
		Facilities = FacilityService.CreateInitialFacilities(),
		MarketListings = {},
		MercenaryListings = {},
		ArmoryOffers = {},
		ActiveExpeditions = {},
		Inbox = {},
		Chronicle = {},
		SideContracts = {},
		SalvageContracts = {},
		ActiveTraining = {},
		GuildLoan = nil,
		Calamity = CalamityService.CreateInitialCalamity(1, nil, false),
		RivalGuilds = RivalGuildService.CreateInitialRivals(),
		HallOfLegends = {},
		FallenMemorial = {},
		InterruptPrefs = { PauseOnInjuryRecovered = false },
	}
	CalamityService.RefreshSideContracts(state, true)
	MarketService.RefreshMarket(state, true)
	return state
end

function RegressionRunner.RunAll(): { Passed: number, Failed: number, Results: { string } }
	local passed = 0
	local failed = 0
	local results: { string } = {}

	local function check(name: string, ok: boolean, detail: string?)
		if ok then
			passed += 1
			table.insert(results, "[PASS] " .. name)
		else
			failed += 1
			table.insert(results, "[FAIL] " .. name .. (if detail then (" — " .. detail) else ""))
		end
	end

	-- 1. Exact 1-20 Stat Scale check
	local st1 = makeFreshMockState()
	local statsOk = true
	for _, adv in pairs(st1.Roster) do
		if adv.Stats.STR < 1 or adv.Stats.STR > 20 or adv.MentalStats.Composure < 1 or adv.MentalStats.Composure > 20 then
			statsOk = false
		end
	end
	check("Exact 1-20 Core & Mental stats", statsOk)

	-- 2. Auto-Resolve Expedition: Full Turn-by-Turn Log & Consistent Ratings
	local partyIds = { "reg_adv_1", "reg_adv_2", "reg_adv_3", "reg_adv_4" }
	local okCreate, msgCreate, exp = DungeonEngine.CreateExpedition(st1, "cellar_crypts", partyIds, {
		Stance = "Balanced",
		RetreatHpPct = 25,
		Mode = "Auto",
		Formation = {
			reg_adv_1 = "Front",
			reg_adv_2 = "Front",
			reg_adv_3 = "Back",
			reg_adv_4 = "Back",
		},
	})
	check("CreateExpedition 4-man 2F/2B", okCreate and exp ~= nil, msgCreate)
	local stFive = makeFreshMockState()
	local ok5, msg5 = DungeonEngine.CreateExpedition(stFive, "cellar_crypts", { "reg_adv_1", "reg_adv_2", "reg_adv_3", "reg_adv_4", "reg_adv_5" }, {
		Stance = "Balanced",
		RetreatHpPct = 25,
		Mode = "Auto",
	})
	check("CreateExpedition rejects 5-man squad", not ok5, msg5)
	if exp then
		DungeonEngine.AdvanceAutoExpeditions(999, st1)
		local rep: Types.ExpeditionReport? = nil
		for _, ev in ipairs(st1.Inbox) do
			if ev.Report then rep = ev.Report break end
		end
		check("Auto-Resolve produces report", rep ~= nil, "Missing report in Inbox")
		if rep then
			check("Auto-Resolve full LogSummary", #rep.LogSummary >= 5, "LogSummary count=" .. tostring(#rep.LogSummary))
			check("Auto-Resolve TotalRounds > 0", rep.Analytics ~= nil and rep.Analytics.TotalRounds > 0)
		end
	end

	-- 3. Pre-mission Risk Preview
	local preview = DungeonEngine.EstimateExpeditionRisk(st1, "cellar_crypts", partyIds, { Stance = "Balanced", RetreatHpPct = 25, Mode = "Auto" })
	check("EstimateExpeditionRisk returns valid %", preview.WinChancePct >= 15 and preview.WinChancePct <= 96)

	-- 4. Formation Cap Enforcement (max 2 Front / 2 Back)
	local st2 = makeFreshMockState()
	local okF, _, expF = DungeonEngine.CreateExpedition(st2, "cellar_crypts", partyIds, {
		Stance = "Balanced",
		RetreatHpPct = 25,
		Mode = "Auto",
		Formation = {
			reg_adv_1 = "Front",
			reg_adv_2 = "Front",
			reg_adv_3 = "Front",
			reg_adv_4 = "Front",
		},
	})
	local fCnt, bCnt = 0, 0
	if okF and expF and expF.Tactics.Formation then
		for _, row in pairs(expF.Tactics.Formation) do
			if row == "Front" then fCnt += 1 else bCnt += 1 end
		end
	end
	check("Formation cap enforced (2 Front / 2 Back)", fCnt == 2 and bCnt == 2, string.format("got F=%d B=%d", fCnt, bCnt))

	-- 5. Anti-Softlock: Budget recruits & Emergency Loan
	local cheapRecruits = 0
	for _, m in ipairs(st2.MarketListings) do
		if m.AskingPrice <= 220 then cheapRecruits += 1 end
	end
	check("Market guarantees >= 2 cheap recruits (<=220g)", cheapRecruits >= 2, "got " .. tostring(cheapRecruits))
	st2.Gold = 50
	local canLoan, maxLoan = MarketService.CanTakeEmergencyLoan(st2)
	check("Emergency Loan available at low Gold", canLoan and maxLoan >= 200)
	local loanOk = MarketService.TakeEmergencyLoan(st2, 1000)
	check("Emergency Loan deposits funds & debt", loanOk and st2.Gold == 1050 and st2.GuildLoan ~= nil and st2.GuildLoan.RemainingOwed == 1200)

	-- 6. Calamity Sabotage & Enraged Desperation trigger
	local st3 = makeFreshMockState()
	for _, a in ipairs(st3.Calamity.Aspects) do
		CalamityService.NeutralizeAspect(st3, a.Id)
	end
	check("All 3 Aspects neutralized triggers EnragedDesperation", st3.Calamity.EnragedDesperation == true)

	-- 7. Campaign Scar (Defeat non-Ironman) & Off-Season freeze
	local prevLord = st3.Calamity.LordId
	CalamityService.ApplyCampaignOutcome(st3, false)
	check("Defeat applies Campaign Scar & Off-Season", st3.Calamity.InOffSeason == true and st3.Calamity.CampaignScarDaysLeft == 30)
	local okTick, _, intr = DayCycleService.AdvanceDay(999, st3)
	check("Off-Season freezes clock ticking", (not okTick) and intr.Interrupted == true)
	local okNext = CalamityService.BeginNextYearCampaign(st3)
	check("BeginNextYear rotates Calamity Lord archetype", okNext and st3.Calamity.YearNumber == 2 and st3.Calamity.LordId ~= prevLord)

	-- 8. Chronicle is non-blocking & Training cycle reveals hidden mental stats
	local st4 = makeFreshMockState()
	st4.Roster["reg_adv_1"].MentalRevealStage = 0
	st4.Roster["reg_adv_1"].DelvesObserved = 0
	local vHidden = AdventurerGenerator.BuildScoutedView(st4.Roster["reg_adv_1"], 1, 1, true)
	check("Unscouted hire veils MentalStats initially", vHidden.MentalStats == nil and vHidden.MentalRevealStage == 0)
	FacilityService.AssignTraining(st4, "reg_adv_1", "Sparring")
	for _ = 1, 4 do
		FacilityService.TickTrainingCycles(st4)
	end
	check("Sparring training reveals early mental warning", st4.Roster["reg_adv_1"].MentalRevealStage >= 1)

	-- 9. Legacy v1 -> v2 Save Migration
	local legacy = {
		CurrentDay = 10,
		Gold = 500,
		Roster = {
			leg_1 = {
				Id = "leg_1",
				Name = "Old Hero",
				ClassId = "Tank",
				Stats = { STR = 60, DEX = 40, INT = 30, VIT = 70, WIS = 45, LCK = 35 },
				MentalStats = { Bravery = 75, Tactics = 50, Composure = 60 },
				Overall = 55,
				Potential = "B",
				PotentialCap = 82,
				Equipment = {},
				Contract = { WeeklyWage = 60, YearsRemaining = 2, ExpiryDay = 250, RolePromise = "Regular" },
				Morale = 70,
				Condition = 90,
				IsDead = false,
				IsMercenary = false,
			},
		},
		Inventory = {},
		OnlineMarks = 999,
		Echoes = {},
	}
	local mig = SaveService.MigrateState(legacy)
	check("SaveService migrates v1->v2 stats to 1-20 & strips Online", mig.SchemaVersion == 2 and mig.Roster["leg_1"].Stats.STR == 12 and (mig :: any).OnlineMarks == nil)

	-- 10. CleanupPlayer releases Live soft-lock
	st4.Roster["reg_adv_2"].AssignedExpeditionId = "exp_live_reg"
	st4.ActiveExpeditions["exp_live_reg"] = {
		Id = "exp_live_reg",
		PartyIds = { "reg_adv_2" },
		Tactics = { Mode = "Live", Stance = "Balanced", RetreatHpPct = 25 },
	} :: any
	DungeonEngine.CleanupPlayer({ UserId = 42 } :: any, st4)
	check("CleanupPlayer releases Live soft-lock", next(st4.ActiveExpeditions) == nil and st4.Roster["reg_adv_2"].AssignedExpeditionId == nil)

	-- 11. Deployed Hero blocked from Transfer counter & Retirement
	st4.Roster["reg_adv_3"].AssignedExpeditionId = "exp_busy"
	table.insert(st4.Inbox, {
		Id = "evt_reg_t",
		Day = 1,
		Category = "Transfer",
		Title = "Bid",
		Body = "",
		Read = false,
		RequiresResponse = true,
		Resolved = false,
		Meta = { AdvId = "reg_adv_3", Offer = 400 },
	} :: any)
	local tOk = EventService.ResolveInboxChoice(st4, "evt_reg_t", "counter")
	check("Deployed hero blocked from Transfer counter", tOk == false)

	-- 12. All DungeonsConfig DAG NextIds valid
	local dagOk = true
	for _, d in ipairs(DungeonsConfig.List) do
		local ids: { [string]: boolean } = {}
		local topo = d.Topology or {}
		for _, n in ipairs(topo) do ids[n.Id] = true end
		for _, n in ipairs(topo) do
			for _, nxt in ipairs(n.NextIds) do
				if not ids[nxt] then dagOk = false end
			end
		end
	end
	check("All DungeonsConfig DAG NextIds valid", dagOk)

	return { Passed = passed, Failed = failed, Results = results }
end

return RegressionRunner

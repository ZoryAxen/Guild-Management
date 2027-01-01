--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Types = require(ReplicatedStorage.Shared.Types)
local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local CalamityConfig = require(ReplicatedStorage.Shared.Config.CalamityConfig)
local Remotes = require(ReplicatedStorage.Shared.Util.Remotes)
local StatCalculator = require(ReplicatedStorage.Shared.Util.StatCalculator)

local SaveService = require(script.Parent.Services.SaveService)
local AdventurerGenerator = require(script.Parent.Services.AdventurerGenerator)
local FacilityService = require(script.Parent.Services.FacilityService)
local MarketService = require(script.Parent.Services.MarketService)
local DungeonEngine = require(script.Parent.Services.DungeonEngine)
local EventService = require(script.Parent.Services.EventService)
local CalamityService = require(script.Parent.Services.CalamityService)
local RivalGuildService = require(script.Parent.Services.RivalGuildService)
local DayCycleService = require(script.Parent.Services.DayCycleService)

Players.CharacterAutoLoads = false
local remotes = Remotes.CreateRemotes()

local playerStates: { [number]: Types.GuildState } = {}

local function createFreshGuild(): Types.GuildState
	local roster, inventory = AdventurerGenerator.GenerateStarterRoster(1)
	local state: Types.GuildState = {
		SchemaVersion = 2,
		GuildName = GameConfig.STARTING_GUILD_NAME,
		Gold = GameConfig.STARTING_GOLD,
		Prestige = 0,
		GuildTier = 1,
		CurrentDay = 1,
		HighestMilestone = 0,
		Roster = roster,
		Inventory = inventory,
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
		WeeklyLastIncome = 120,
		WeeklyLastExpense = 190,
		LastMarketRefreshDay = 1,
		SeedCounter = 1,
	}
	MarketService.RefreshMarket(state, true)
	CalamityService.RefreshSideContracts(state, true)
	table.insert(state.Inbox, 1, {
		Id = "evt_welcome",
		Day = 1,
		Category = "System",
		Title = "Charter Signed: Year 1 Begins",
		Body = "Your guildhall is open. The Iron Warlord marches in 120 days.\n\nUse the War Ledger to sabotage his 3 Boss Aspects, assign squads to parallel Side Contracts and Training Grounds, and press CONTINUE to advance time cleanly between Priority Interrupts.",
		Read = false,
		RequiresResponse = false,
		Resolved = true,
		ExpiresOnDay = nil,
		Choices = nil,
		Meta = nil,
		Report = nil,
	})
	EventService.PushChronicle(state, "Calamity", "Scouts report The Iron Warlord assembling forces for Day 120.")
	return state
end

local function getOrLoadState(player: Player): Types.GuildState
	local uid = player.UserId
	if playerStates[uid] then
		return playerStates[uid]
	end
	local loaded = SaveService.LoadGuild(uid)
	local state: Types.GuildState
	if loaded then
		state = SaveService.MigrateState(loaded)
		for expId, exp in pairs(state.ActiveExpeditions) do
			if exp.Tactics.Mode == "Live" then
				state.ActiveExpeditions[expId] = nil
			end
		end
		for _, adv in pairs(state.Roster) do
			if adv.AssignedExpeditionId and not state.ActiveExpeditions[adv.AssignedExpeditionId] then
				adv.AssignedExpeditionId = nil
			end
		end
	else
		state = createFreshGuild()
	end
	playerStates[uid] = state
	return state
end

local function buildClientSnapshot(_userId: number, state: Types.GuildState): Types.ClientStateSnapshot
	local mods = FacilityService.GetGuildModifiers(state)
	local year, dayOfYear = StatCalculator.GetYearAndDay(state.CurrentDay)

	local rosterViews: { Types.ScoutedAdventurerView } = {}
	local weeklyWages = 0
	for _, adv in pairs(state.Roster) do
		if not adv.IsDead then
			table.insert(rosterViews, AdventurerGenerator.BuildScoutedView(adv, state.Facilities.ScoutingBureau.Level, 1.0, true, nil, 0, mods.EarlyMentalRevealBonus))
			if not adv.IsMercenary then
				weeklyWages += math.floor(adv.Contract.WeeklyWage * mods.WageUpkeepMult + 0.5)
			end
		end
	end
	table.sort(rosterViews, function(a, b)
		return (a.ExactOverall or 0) > (b.ExactOverall or 0)
	end)

	local invList: { Types.ItemData } = {}
	for _, item in pairs(state.Inventory) do
		table.insert(invList, StatCalculator.DeepCopy(item))
	end
	table.sort(invList, function(a, b)
		return a.BaseValue > b.BaseValue
	end)

	local marketViews: { any } = {}
	for _, listing in ipairs(state.MarketListings) do
		table.insert(marketViews, {
			Id = listing.Id,
			View = AdventurerGenerator.BuildScoutedView(
				listing.Adventurer,
				state.Facilities.ScoutingBureau.Level,
				listing.ScoutProgress,
				false,
				listing.AskingPrice,
				mods.ScoutingClarity,
				mods.EarlyMentalRevealBonus
			),
			AskingPrice = listing.AskingPrice,
			ScoutProgress = listing.ScoutProgress,
			IsScouting = listing.IsScouting,
			SourceGuildName = listing.SourceGuildName,
		})
	end

	local mercViews: { any } = {}
	for _, listing in ipairs(state.MercenaryListings) do
		table.insert(mercViews, {
			Id = listing.Id,
			View = AdventurerGenerator.BuildScoutedView(
				listing.Adventurer,
				state.Facilities.ScoutingBureau.Level,
				0.55,
				false,
				listing.RentalFee,
				mods.ScoutingClarity,
				mods.EarlyMentalRevealBonus
			),
			RentalFee = listing.RentalFee,
			LootCut = listing.LootCut,
		})
	end

	local activeExpList: { Types.ExpeditionState } = {}
	for _, exp in pairs(state.ActiveExpeditions) do
		table.insert(activeExpList, StatCalculator.DeepCopy(exp))
	end

	local hasUrgent = false
	local unread = 0
	for _, ev in ipairs(state.Inbox) do
		if not ev.Read then unread += 1 end
		if ev.RequiresResponse and not ev.Resolved then hasUrgent = true end
	end

	local pinned, allDeadlines = CalamityService.ComputeHorizonDeadlines(state)
	local canLoan, loanMax = MarketService.CanTakeEmergencyLoan(state)

	return {
		GuildName = state.GuildName,
		Gold = state.Gold,
		Prestige = state.Prestige,
		GuildTier = state.GuildTier,
		CurrentDay = state.CurrentDay,
		Year = year,
		DayOfYear = dayOfYear,
		FormattedDate = StatCalculator.FormatDate(state.CurrentDay),
		HighestMilestone = state.HighestMilestone,
		WeeklyWages = weeklyWages,
		WeeklyUpkeep = mods.WeeklyFacilityUpkeep,
		WeeklyPassiveIncome = mods.PassiveWeeklyGold,
		WeeklyLastIncome = state.WeeklyLastIncome,
		WeeklyLastExpense = state.WeeklyLastExpense,
		Modifiers = mods,
		Roster = rosterViews,
		Inventory = invList,
		Facilities = StatCalculator.DeepCopy(state.Facilities),
		MarketListings = marketViews,
		MercenaryListings = mercViews,
		ArmoryOffers = StatCalculator.DeepCopy(state.ArmoryOffers),
		ActiveExpeditions = activeExpList,
		Inbox = StatCalculator.DeepCopy(state.Inbox),
		Chronicle = StatCalculator.DeepCopy(state.Chronicle or {}),
		HasUrgentInbox = hasUrgent,
		UnreadInboxCount = unread,
		PinnedDeadlines = pinned,
		AllDeadlines = allDeadlines,
		SideContracts = StatCalculator.DeepCopy(state.SideContracts or {}),
		SalvageContracts = StatCalculator.DeepCopy(state.SalvageContracts or {}),
		ActiveTraining = StatCalculator.DeepCopy(state.ActiveTraining or {}),
		GuildLoan = if state.GuildLoan then StatCalculator.DeepCopy(state.GuildLoan) else nil,
		CanTakeLoan = canLoan,
		LoanMaxAvailable = loanMax,
		Calamity = StatCalculator.DeepCopy(state.Calamity),
		RivalGuilds = StatCalculator.DeepCopy(state.RivalGuilds or {}),
		HallOfLegends = StatCalculator.DeepCopy(state.HallOfLegends or {}),
		FallenMemorial = StatCalculator.DeepCopy(state.FallenMemorial or {}),
		InterruptPrefs = StatCalculator.DeepCopy(state.InterruptPrefs or { PauseOnInjuryRecovered = false }),
	}
end

local function pushState(player: Player)
	local state = playerStates[player.UserId]
	if state and player.Parent ~= nil then
		remotes.StateUpdated:FireClient(player, buildClientSnapshot(player.UserId, state))
	end
end

remotes.GetState.OnServerInvoke = function(player: Player)
	local state = getOrLoadState(player)
	return buildClientSnapshot(player.UserId, state)
end

remotes.DispatchAction.OnServerInvoke = function(player: Player, action: string, payload: any)
	local state = getOrLoadState(player)
	local data = if type(payload) == "table" then payload else {}
	local ok = false
	local msg = "Unknown action."
	local extra: any = nil

	if action == "AdvanceDay" then
		local interruptInfo: any
		ok, msg, interruptInfo = DayCycleService.AdvanceDay(player.UserId, state)
		extra = interruptInfo
	elseif action == "ResolveInbox" then
		ok, msg = EventService.ResolveInboxChoice(state, tostring(data.EventId or ""), tostring(data.ChoiceId or ""))
	elseif action == "MarkInboxRead" then
		local eid = tostring(data.EventId or "")
		for _, ev in ipairs(state.Inbox) do
			if ev.Id == eid then
				ev.Read = true
				ok, msg = true, ""
				break
			end
		end
	elseif action == "ScoutTarget" then
		ok, msg = MarketService.StartScouting(state, tostring(data.ListingId or ""))
	elseif action == "SignAdventurer" then
		ok, msg = MarketService.SignAdventurer(state, tostring(data.ListingId or ""), tonumber(data.Years), data.RolePromise)
	elseif action == "RentMercenary" then
		ok, msg = MarketService.RentMercenary(state, tostring(data.ListingId or ""))
	elseif action == "RefreshMarket" then
		ok, msg = MarketService.RefreshMarket(state, false)
	elseif action == "EquipItem" then
		ok, msg = MarketService.EquipItem(state, tostring(data.AdvId or ""), tostring(data.ItemId or ""))
	elseif action == "UnequipSlot" then
		ok, msg = MarketService.UnequipSlot(state, tostring(data.AdvId or ""), data.Slot)
	elseif action == "SellItem" then
		ok, msg = MarketService.SellItem(state, tostring(data.ItemId or ""))
	elseif action == "BuyArmoryItem" then
		ok, msg = MarketService.BuyArmoryItem(state, tostring(data.OfferId or ""))
	elseif action == "RenewContract" then
		local adv = state.Roster[tostring(data.AdvId or "")]
		if adv and not adv.IsDead and not adv.IsMercenary then
			local yrs = math.clamp(tonumber(data.Years) or 3, 1, 5)
			local bonus = math.max(100, adv.Contract.WeeklyWage * 2)
			if state.Gold < bonus then
				ok, msg = false, "Need " .. StatCalculator.FormatGold(bonus) .. " signing bonus."
			else
				state.Gold -= bonus
				adv.Contract.YearsRemaining = yrs
				adv.Contract.ExpiryDay = state.CurrentDay + yrs * GameConfig.DAYS_PER_YEAR
				adv.Contract.WeeklyWage = math.floor(adv.Contract.WeeklyWage * 1.08 / 5 + 0.5) * 5
				adv.Morale = math.min(100, adv.Morale + 14)
				adv.Valuation = StatCalculator.CalculateValuation(adv, state.CurrentDay)
				ok, msg = true, string.format("Renewed %s for %d years!", adv.Name, yrs)
			end
		else
			ok, msg = false, "Adventurer unavailable for renewal."
		end
	elseif action == "TransferList" then
		local adv = state.Roster[tostring(data.AdvId or "")]
		if adv and not adv.IsDead and not adv.IsMercenary then
			adv.TransferListed = not adv.TransferListed
			adv.AskingPrice = adv.Valuation
			ok, msg = true, adv.Name .. (if adv.TransferListed then " placed on transfer list." else " removed from transfer list.")
		else
			ok, msg = false, "Adventurer not found."
		end
	elseif action == "UpgradeFacility" then
		ok, msg = FacilityService.UpgradeFacility(state, data.FacilityId)
	elseif action == "HireStaff" then
		ok, msg = FacilityService.HireSpecialistStaff(state, data.FacilityId)
	elseif action == "AssignTraining" then
		ok, msg = FacilityService.AssignTraining(state, tostring(data.AdvId or ""), data.FocusStat or "Sparring")
	elseif action == "CancelTraining" then
		ok, msg = FacilityService.CancelTraining(state, tostring(data.AdvId or ""))
	elseif action == "TakeLoan" then
		ok, msg = MarketService.TakeEmergencyLoan(state, tonumber(data.Amount) or 1000)
	elseif action == "RepayLoan" then
		ok, msg = MarketService.RepayEmergencyLoan(state, tonumber(data.Amount) or 0)
	elseif action == "LaunchExpedition" then
		local exp: Types.ExpeditionState?
		ok, msg, exp = DungeonEngine.CreateExpedition(state, tostring(data.DungeonId or ""), data.PartyIds or {}, data.Tactics or { Stance = "Balanced", RetreatHpPct = 25, Mode = "Auto" })
		if ok and exp and exp.Tactics.Mode == "Live" then
			extra = { LiveExpeditionId = exp.Id }
			DungeonEngine.StartLiveSession(player, player.UserId, state, exp, remotes.LiveExpeditionTick, function()
				pushState(player)
			end)
		end
	elseif action == "LaunchSideContract" then
		local cid = tostring(data.ContractId or "")
		local target: Types.SideContract? = nil
		for _, sc in ipairs(state.SideContracts or {}) do
			if sc.Id == cid and not sc.Completed then
				target = sc
				break
			end
		end
		if not target then
			ok, msg = false, "Side contract not found or already completed."
		else
			local exp: Types.ExpeditionState?
			local ctxKind: Types.ExpeditionContextKind = if target.Category == "Vanguard" then "Vanguard" else "SideContract"
			ok, msg, exp = DungeonEngine.CreateExpedition(state, target.DungeonId, data.PartyIds or {}, data.Tactics or { Stance = "Balanced", RetreatHpPct = 25, Mode = "Auto" }, {
				Kind = ctxKind,
				RefId = target.Id,
				OverrideDays = target.DurationDays,
			})
			if ok and exp and exp.Tactics.Mode == "Live" then
				extra = { LiveExpeditionId = exp.Id }
				DungeonEngine.StartLiveSession(player, player.UserId, state, exp, remotes.LiveExpeditionTick, function()
					pushState(player)
				end)
			end
		end
	elseif action == "LaunchSalvage" then
		local sid = tostring(data.SalvageId or "")
		local target: Types.SalvageContract? = nil
		for _, sal in ipairs(state.SalvageContracts or {}) do
			if sal.Id == sid then
				target = sal
				break
			end
		end
		if not target then
			ok, msg = false, "Salvage contract expired or not found."
		else
			local exp: Types.ExpeditionState?
			ok, msg, exp = DungeonEngine.CreateExpedition(state, target.DungeonId, data.PartyIds or {}, data.Tactics or { Stance = "Balanced", RetreatHpPct = 25, Mode = "Auto" }, {
				Kind = "Salvage",
				RefId = target.Id,
				OverrideDays = 1,
			})
			if ok and exp and exp.Tactics.Mode == "Live" then
				extra = { LiveExpeditionId = exp.Id }
				DungeonEngine.StartLiveSession(player, player.UserId, state, exp, remotes.LiveExpeditionTick, function()
					pushState(player)
				end)
			end
		end
	elseif action == "LaunchCalamityStage" then
		local stage = tostring(data.Stage or "Stage1")
		local lordDef = CalamityConfig.Defs[state.Calamity.LordId]
		if not lordDef then
			ok, msg = false, "Calamity definition missing."
		elseif stage == "Stage1" and state.CurrentDay < state.Calamity.RaidDay then
			ok, msg = false, string.format("Calamity Raid unlocks on Day %d (%dd remaining).", state.Calamity.RaidDay, state.Calamity.RaidDay - state.CurrentDay)
		elseif stage == "Stage2" and (not state.Calamity.Relay or state.Calamity.Relay.Stage ~= "BenchSwap") then
			ok, msg = false, "Complete Stage 1 (Outer Gate) before entering Stage 2."
		else
			local exp: Types.ExpeditionState?
			local ctxKind: Types.ExpeditionContextKind = if stage == "Stage2" then "CalamityStage2" else "CalamityStage1"
			ok, msg, exp = DungeonEngine.CreateExpedition(state, lordDef.DungeonId, data.PartyIds or {}, data.Tactics or { Stance = "Balanced", RetreatHpPct = 25, Mode = "Auto" }, {
				Kind = ctxKind,
				RefId = state.Calamity.LordId,
				OverrideDays = 1,
			})
			if ok and exp and exp.Tactics.Mode == "Live" then
				extra = { LiveExpeditionId = exp.Id }
				DungeonEngine.StartLiveSession(player, player.UserId, state, exp, remotes.LiveExpeditionTick, function()
					pushState(player)
				end)
			end
		end
	elseif action == "BeginNextYear" then
		ok, msg = CalamityService.BeginNextYearCampaign(state)
	elseif action == "ToggleIronman" then
		if state.CurrentDay <= 10 or state.Calamity.InOffSeason then
			state.Calamity.IronmanMode = not state.Calamity.IronmanMode
			ok, msg = true, "Ironman Mode: " .. (if state.Calamity.IronmanMode then "ON (defeat ends campaign)" else "OFF (Campaign Scar recovery)")
		else
			ok, msg = false, "Ironman can only be toggled in Days 1–10 or during Off-Season."
		end
	elseif action == "SetInterruptPrefs" then
		if not state.InterruptPrefs then state.InterruptPrefs = { PauseOnInjuryRecovered = false } end
		if type(data.PauseOnInjuryRecovered) == "boolean" then
			state.InterruptPrefs.PauseOnInjuryRecovered = data.PauseOnInjuryRecovered
		end
		ok, msg = true, "Clock interrupt preferences updated."
	elseif action == "LiveCommand" then
		ok, msg = DungeonEngine.HandleLiveCommand(tostring(data.ExpeditionId or ""), tostring(data.Command or ""), data.Value)
	end

	local snapshot = buildClientSnapshot(player.UserId, state)
	if ok then
		SaveService.SaveGuild(player.UserId, state)
	end
	return {
		Ok = ok,
		Message = msg,
		Extra = extra,
		State = snapshot,
	}
end

Players.PlayerAdded:Connect(function(player: Player)
	getOrLoadState(player)
end)

Players.PlayerRemoving:Connect(function(player: Player)
	local state = playerStates[player.UserId]
	if state then
		DungeonEngine.CleanupPlayer(player, state)
		SaveService.SaveGuild(player.UserId, state)
		playerStates[player.UserId] = nil
	end
end)

game:BindToClose(function()
	for uid, state in pairs(playerStates) do
		SaveService.SaveGuild(uid, state)
	end
end)

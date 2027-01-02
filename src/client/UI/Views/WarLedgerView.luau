--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Types = require(ReplicatedStorage.Shared.Types)
local CalamityConfig = require(ReplicatedStorage.Shared.Config.CalamityConfig)
local StatCalculator = require(ReplicatedStorage.Shared.Util.StatCalculator)

local StateStore = require(script.Parent.Parent.Parent.Controllers.StateStore)
local Theme = require(script.Parent.Parent.Theme)

local WarLedgerView = {}

local subTab: "Calamity" | "Calendar" | "Legends" = "Calamity"
local stageMode: Types.ResolutionMode = "Live"
local benchSelection: { [string]: boolean } = {}

local function ensureBenchSelection(state: Types.ClientStateSnapshot)
	local relay = state.Calamity.Relay
	if relay and relay.Stage == "BenchSwap" and next(benchSelection) == nil then
		local count = 0
		for _, id in ipairs(relay.ExhaustedIds) do
			benchSelection[id] = true
			count += 1
			if count >= 4 then break end
		end
	end
end

local function collectSelectedIds(): { string }
	local out: { string } = {}
	for id, picked in pairs(benchSelection) do
		if picked then
			table.insert(out, id)
		end
	end
	return out
end

function WarLedgerView.Render(
	container: Frame,
	state: Types.ClientStateSnapshot,
	subTabOverride: string?,
	hooks: { OnOpenLive: ((expId: string) -> ())? }?
)
	Theme.ClearChildren(container)
	local sem = Theme.GetSemantic()
	local cal = state.Calamity
	local lordDef = CalamityConfig.Defs[cal.LordId]

	if subTabOverride == "Calamity" or subTabOverride == "Calendar" or subTabOverride == "Legends" then
		subTab = subTabOverride :: any
	end

	-- Top sub-nav tabs
	local tabRow = Theme.MakeFrame(container, UDim2.new(1, 0, 0, 42), nil, Theme.BgPanel, 1)
	local tabs = {
		{ Id = "Calamity", Label = "War Ledger & Aspects" },
		{ Id = "Calendar", Label = "120-Day Schedule (" .. tostring(#state.AllDeadlines) .. ")" },
		{ Id = "Legends", Label = "Legends & Memorial" },
	}
	for i, t in ipairs(tabs) do
		local b = Theme.MakeButton(
			tabRow,
			t.Label,
			UDim2.new(0.325, -4, 0, 40),
			UDim2.new((i - 1) * 0.335, 0, 0, 0),
			if subTab == t.Id then sem.BtnGold else Theme.BgCard,
			14
		)
		b.MouseButton1Click:Connect(function()
			subTab = t.Id :: any
			WarLedgerView.Render(container, StateStore.Get(), nil, hooks)
		end)
	end

	local body = Theme.MakeOrnatePanel(container, UDim2.new(1, 0, 1, -50), UDim2.new(0, 0, 0, 50), Theme.BgPanel, 0.04, false)
	Theme.Padding(body, 14)
	local scroll = Theme.MakeScrollList(body, UDim2.new(1, 0, 1, 0), nil, 10)

	if subTab == "Calamity" then
		-- 1. Calamity Lord Header Banner
		local daysLeft = math.max(0, cal.RaidDay - state.CurrentDay)
		local banner = Theme.MakeOrnatePanel(scroll, UDim2.new(1, 0, 0, 104), nil, if cal.InOffSeason then Theme.BgParchment else Color3.fromRGB(36, 20, 22), 0.02, true)
		banner.LayoutOrder = 1
		Theme.Padding(banner, 14, 10)

		Theme.MakeLabel(
			banner,
			string.format("YEAR %d CALAMITY: %s", cal.YearNumber, cal.LordName:upper()),
			UDim2.new(0.68, 0, 0, 26),
			nil,
			18,
			Theme.GoldBright,
			true,
			Enum.TextXAlignment.Left,
			Theme.FontDisplay
		)
		Theme.MakeLabel(
			banner,
			lordDef.Title .. "  •  " .. lordDef.ArchetypeSummary,
			UDim2.new(0.72, 0, 0, 36),
			UDim2.new(0, 0, 0, 28),
			14,
			Theme.TextSecondary,
			false
		)
		Theme.MakeLabel(
			banner,
			"Counter: " .. lordDef.CounterHint,
			UDim2.new(0.72, 0, 0, 20),
			UDim2.new(0, 0, 0, 64),
			14,
			sem.Info,
			false
		)

		local statusText = if cal.InOffSeason then "OFF-SEASON"
			elseif daysLeft == 0 then "RAID READY"
			else string.format("%dd LEFT", daysLeft)
		Theme.MakeHeraldicBadge(
			banner,
			statusText,
			if cal.InOffSeason then Theme.Gold elseif daysLeft <= 14 then sem.Danger else sem.Warning,
			UDim2.new(1, -138, 0, 8),
			UDim2.new(0, 134, 0, 28),
			"Square"
		)

		local ironBtn = Theme.MakeButton(
			banner,
			"Ironman: " .. (if cal.IronmanMode then "ON" else "OFF"),
			UDim2.new(0, 134, 0, 30),
			UDim2.new(1, -138, 0, 44),
			if cal.IronmanMode then sem.BtnDanger else Theme.BtnNeutral,
			13
		)
		ironBtn.MouseButton1Click:Connect(function()
			StateStore.Dispatch("ToggleIronman", {})
		end)

		-- 2. Campaign Outcome / Off-Season Banner
		if cal.CampaignOutcome then
			local won = (cal.CampaignOutcome == "Victory")
			local outCard = Theme.MakeOrnatePanel(scroll, UDim2.new(1, 0, 0, 96), nil, if won then Color3.fromRGB(22, 46, 32) else Color3.fromRGB(52, 22, 22), 0.02, true)
			outCard.LayoutOrder = 2
			Theme.Padding(outCard, 14, 10)
			Theme.MakeLabel(
				outCard,
				if won then "CAMPAIGN VICTORY — " .. cal.LordName .. " Defeated!"
					elseif cal.IronmanMode then "IRONMAN CAMPAIGN LOST"
					else "CAMPAIGN SCAR APPLIED — Regroup in Off-Season",
				UDim2.new(0.68, 0, 0, 26),
				nil,
				17,
				if won then sem.Positive else sem.Danger,
				true,
				Enum.TextXAlignment.Left,
				Theme.FontDisplay
			)
			Theme.MakeLabel(
				outCard,
				string.format("Fallen Memorial: %d  •  Hall of Legends: %d  •  Total Victories: %d  •  Wages frozen during Off-Season.", #state.FallenMemorial, #state.HallOfLegends, cal.VictoriesCount or 0),
				UDim2.new(0.68, 0, 0, 40),
				UDim2.new(0, 0, 0, 30),
				14,
				Theme.TextPrimary,
				false
			)
			local nextBtn = Theme.MakeButton(
				outCard,
				string.format("Begin Year %d Campaign ›", cal.YearNumber + 1),
				UDim2.new(0, 224, 0, 44),
				UDim2.new(1, -226, 0.5, -22),
				sem.BtnGold,
				14
			)
			nextBtn.MouseButton1Click:Connect(function()
				StateStore.Dispatch("BeginNextYear", {})
			end)
		end

		-- 3. Enraged Desperation Warning (if all 3 Aspects neutralized)
		if cal.EnragedDesperation then
			local enrCard = Theme.MakeFrame(scroll, UDim2.new(1, 0, 0, 52), nil, Color3.fromRGB(68, 18, 20), 0.05)
			enrCard.LayoutOrder = 3
			Theme.Corner(enrCard, 6)
			Theme.Stroke(enrCard, sem.Danger, 2)
			Theme.Padding(enrCard, 12, 6)
			Theme.MakeLabel(enrCard, "ENRAGED DESPERATION ACTIVE: " .. CalamityConfig.EnragedDesperation.Description, UDim2.new(1, 0, 1, 0), nil, 14, Theme.GoldBright, true)
		end

		-- 4. 3 Visible Boss Aspects (crossed out when neutralized!)
		local aspectHdr = Theme.MakeLabel(scroll, "ACTIVE BOSS ASPECTS (Sabotage via Dungeons -> Side Contracts)", UDim2.new(1, 0, 0, 24), nil, 14, Theme.Gold, true, Enum.TextXAlignment.Left, Theme.FontDisplay)
		aspectHdr.LayoutOrder = 4

		local aspectRow = Theme.MakeFrame(scroll, UDim2.new(1, 0, 0, 114), nil, Theme.BgPanel, 1)
		aspectRow.LayoutOrder = 5
		for i, a in ipairs(cal.Aspects) do
			local card = Theme.MakeOrnatePanel(
				aspectRow,
				UDim2.new(0.324, 0, 1, 0),
				UDim2.new((i - 1) * 0.338, 0, 0, 0),
				if a.Neutralized then Color3.fromRGB(22, 34, 28) else Theme.BgCard,
				0.04,
				not a.Neutralized
			)
			Theme.Padding(card, 12, 10)
			local titleLbl = Theme.MakeLabel(card, a.Name, UDim2.new(1, -108, 0, 24), nil, 15, if a.Neutralized then Theme.TextMuted else Theme.TextPrimary, true, Enum.TextXAlignment.Left, Theme.FontDisplay)
			if a.Neutralized then
				local strike = Theme.MakeFrame(titleLbl, UDim2.new(1, 0, 0, 2), UDim2.new(0, 0, 0.5, -1), sem.Positive, 0.1)
				strike.ZIndex = titleLbl.ZIndex + 1
			end
			Theme.MakeHeraldicBadge(
				card,
				if a.Neutralized then "CROSSED OUT" else "ACTIVE",
				if a.Neutralized then sem.Positive else sem.Danger,
				UDim2.new(1, -106, 0, 0),
				UDim2.new(0, 104, 0, 22),
				"Square"
			)
			Theme.MakeLabel(card, a.EffectSummary, UDim2.new(1, 0, 0, 44), UDim2.new(0, 0, 0, 30), 14, if a.Neutralized then Theme.TextMuted else Theme.TextSecondary, false)
			Theme.MakeLabel(
				card,
				if a.Neutralized then ("Neutralized Day " .. tostring(a.NeutralizedDay or "?")) else "Disable via Sabotage Contract",
				UDim2.new(1, 0, 0, 18),
				UDim2.new(0, 0, 1, -20),
				13,
				if a.Neutralized then sem.Positive else Theme.GoldMuted,
				false
			)
		end

		-- 5. Vanguard Checkpoints (Days 30 / 60 / 90)
		local vanHdr = Theme.MakeLabel(scroll, "VANGUARD CHECKPOINTS (Optional 7-Day Skirmishes)", UDim2.new(1, 0, 0, 24), nil, 14, Theme.Gold, true, Enum.TextXAlignment.Left, Theme.FontDisplay)
		vanHdr.LayoutOrder = 6
		local vanRow = Theme.MakeFrame(scroll, UDim2.new(1, 0, 0, 62), nil, Theme.BgPanel, 1)
		vanRow.LayoutOrder = 7
		for i, vDay in ipairs({ 30, 60, 90 }) do
			local st = cal.VanguardStatus[vDay] or "Pending"
			local col = if st == "Cleared" then sem.Positive elseif st == "Active" then sem.Warning elseif st == "Skipped" then Theme.TextMuted else Theme.Border
			local pill = Theme.MakeFrame(vanRow, UDim2.new(0.324, 0, 1, 0), UDim2.new((i - 1) * 0.338, 0, 0, 0), Theme.BgCard, 0)
			Theme.Corner(pill, 6)
			Theme.Stroke(pill, col, if st == "Active" then 2 else 1)
			Theme.Padding(pill, 12, 8)
			Theme.MakeLabel(pill, string.format("Day %d Vanguard", vDay), UDim2.new(0.60, 0, 0, 22), nil, 14, Theme.TextPrimary, true)
			Theme.MakeLabel(pill, st:upper(), UDim2.new(0.38, 0, 0, 22), UDim2.new(0.62, 0, 0, 0), 13, col, true, Enum.TextXAlignment.Right, Theme.FontMono)
			Theme.MakeLabel(pill, if st == "Active" then "Available in Dungeons -> Side Contracts" else "Optional morale & gold boost", UDim2.new(1, 0, 0, 18), UDim2.new(0, 0, 0, 26), 13, Theme.TextMuted, false)
		end

		-- 6. Day 120 2-Stage Relay Control Panel
		local relayHdr = Theme.MakeLabel(scroll, "DAY 120 RELAY GAUNTLET (Stage 1 -> Bench Swap -> Stage 2)", UDim2.new(1, 0, 0, 24), nil, 14, Theme.Gold, true, Enum.TextXAlignment.Left, Theme.FontDisplay)
		relayHdr.LayoutOrder = 8

		local relayBox = Theme.MakeOrnatePanel(scroll, UDim2.new(1, 0, 0, 180), nil, Theme.BgCard, 0.02, true)
		relayBox.LayoutOrder = 9
		Theme.Padding(relayBox, 14, 12)

		local relay = cal.Relay
		if relay and relay.Stage == "BenchSwap" then
			ensureBenchSelection(state)
			Theme.MakeLabel(relayBox, "BENCH SWAP WINDOW — " .. (relay.Stage1Summary or "Prepare Stage 2 Squad"), UDim2.new(0.70, 0, 0, 24), nil, 15, sem.Positive, true, Enum.TextXAlignment.Left, Theme.FontDisplay)
			local pickRow = Theme.MakeFrame(relayBox, UDim2.new(1, 0, 0, 84), UDim2.new(0, 0, 0, 30), Theme.BgInset, 0.2)
			Theme.Padding(pickRow, 8, 6)
			local px = 0
			for _, adv in ipairs(state.Roster) do
				if not adv.IsDead and not adv.Injury and not adv.AssignedExpeditionId then
					local isSel = benchSelection[adv.Id] == true
					local isExh = table.find(relay.ExhaustedIds, adv.Id) ~= nil
					local b = Theme.MakeButton(
						pickRow,
						string.format("%s%s (%s)", adv.Name, if isExh then " [EXH]" else " [FRESH]", adv.ClassId),
						UDim2.new(0, 178, 0, 34),
						UDim2.new(0, px, 0, 0),
						if isSel then sem.BtnGold else Theme.BgCard,
						12
					)
					b.MouseButton1Click:Connect(function()
						if benchSelection[adv.Id] then
							benchSelection[adv.Id] = nil
						elseif #collectSelectedIds() < 4 then
							benchSelection[adv.Id] = true
						end
						WarLedgerView.Render(container, StateStore.Get(), nil, hooks)
					end)
					px += 184
					if px > 920 then break end
				end
			end
			local s2Btn = Theme.MakeButton(relayBox, "Launch Stage 2: " .. lordDef.Stage2Label, UDim2.new(0, 310, 0, 40), UDim2.new(1, -312, 1, -40), sem.BtnDanger, 14)
			s2Btn.MouseButton1Click:Connect(function()
				local ids = collectSelectedIds()
				if #ids == 0 then return end
				local res = StateStore.Dispatch("LaunchCalamityStage", {
					Stage = "Stage2",
					PartyIds = ids,
					Tactics = { Stance = "Balanced", RetreatHpPct = 20, Mode = stageMode },
				})
				if res and res.Ok and res.Extra and res.Extra.LiveExpeditionId and hooks and hooks.OnOpenLive then
					hooks.OnOpenLive(res.Extra.LiveExpeditionId)
				end
			end)
		else
			Theme.MakeLabel(
				relayBox,
				string.format("Stage 1: %s  ->  Bench Swap Window  ->  Stage 2: %s", lordDef.Stage1Label, lordDef.Stage2Label),
				UDim2.new(1, 0, 0, 24),
				nil,
				15,
				Theme.TextPrimary,
				true
			)
			Theme.MakeLabel(
				relayBox,
				if daysLeft > 0
					then string.format("Raid unlocks on Day %d (%d days remaining). Use the prep window to sabotage Aspects and build bench depth.", cal.RaidDay, daysLeft)
					else "The Calamity stands at the gate! Assemble up to 4 heroes and launch Stage 1.",
				UDim2.new(1, 0, 0, 36),
				UDim2.new(0, 0, 0, 28),
				14,
				Theme.TextSecondary,
				false
			)
			local modeBtn = Theme.MakeButton(relayBox, "Mode: " .. stageMode, UDim2.new(0, 150, 0, 38), UDim2.new(0, 0, 1, -40), sem.BtnInfo, 14)
			modeBtn.MouseButton1Click:Connect(function()
				stageMode = if stageMode == "Live" then "Auto" else "Live"
				WarLedgerView.Render(container, StateStore.Get(), nil, hooks)
			end)
			local ready = (daysLeft == 0 and not cal.InOffSeason and not cal.CampaignOutcome)
			local launchBtn = Theme.MakeButton(
				relayBox,
				if ready then "Launch Stage 1: " .. lordDef.Stage1Label else string.format("Locked (%dd left)", daysLeft),
				UDim2.new(0, 310, 0, 38),
				UDim2.new(1, -312, 1, -40),
				if ready then sem.BtnDanger else Theme.BtnNeutral,
				14,
				not ready
			)
			if ready then
				launchBtn.MouseButton1Click:Connect(function()
					local party: { string } = {}
					for _, adv in ipairs(state.Roster) do
						if not adv.IsDead and not adv.Injury and not adv.AssignedExpeditionId then
							table.insert(party, adv.Id)
							if #party >= 4 then break end
						end
					end
					local res = StateStore.Dispatch("LaunchCalamityStage", {
						Stage = "Stage1",
						PartyIds = party,
						Tactics = { Stance = "Balanced", RetreatHpPct = 25, Mode = stageMode },
					})
					if res and res.Ok and res.Extra and res.Extra.LiveExpeditionId and hooks and hooks.OnOpenLive then
						hooks.OnOpenLive(res.Extra.LiveExpeditionId)
					end
				end)
			end
		end

	elseif subTab == "Calendar" then
		Theme.MakeHeaderBanner(scroll, "120-Day Guild Schedule", "All upcoming deadlines, contracts, training cycles, and Calamity milestones.")
		if #state.AllDeadlines == 0 then
			Theme.MakeLabel(scroll, "No scheduled deadlines right now.", UDim2.new(1, 0, 0, 32), nil, 14, Theme.TextMuted, false)
		else
			for i, dl in ipairs(state.AllDeadlines) do
				local col = if dl.Kind == "Calamity" then sem.Danger
					elseif dl.Kind == "Salvage" then sem.Warning
					elseif dl.Kind == "Vanguard" then Theme.Gold
					elseif dl.Kind == "Wage" then Theme.AccentRed
					else sem.Info
				local row = Theme.MakeFrame(scroll, UDim2.new(1, 0, 0, 44), nil, Theme.BgCard, 0)
				row.LayoutOrder = i
				Theme.Corner(row, 5)
				Theme.Stroke(row, col, 1)
				Theme.Padding(row, 12, 6)
				Theme.MakeHeraldicBadge(row, dl.Kind:upper(), col, UDim2.new(0, 0, 0.5, -11), UDim2.new(0, 96, 0, 22), "Square")
				Theme.MakeLabel(row, dl.Label, UDim2.new(0.58, -106, 1, 0), UDim2.new(0, 106, 0, 0), 14, Theme.TextPrimary, true)
				Theme.MakeLabel(row, string.format("Day %d  (%dd left)", dl.TargetDay, dl.DaysLeft), UDim2.new(0.32, 0, 1, 0), UDim2.new(0.68, 0, 0, 0), 14, col, true, Enum.TextXAlignment.Right, Theme.FontMono)
			end
		end

	else
		-- Legends & Fallen Memorial
		Theme.MakeHeaderBanner(scroll, "Hall of Legends", "Retired guild veterans preserved for posterity.")
		if #state.HallOfLegends == 0 then
			Theme.MakeLabel(scroll, "No veterans retired into the Hall of Legends yet.", UDim2.new(1, 0, 0, 32), nil, 14, Theme.TextMuted, false)
		else
			for i, h in ipairs(state.HallOfLegends) do
				local row = Theme.MakeFrame(scroll, UDim2.new(1, 0, 0, 46), nil, Theme.BgCard, 0)
				row.LayoutOrder = i
				Theme.Corner(row, 5)
				Theme.Stroke(row, Theme.GoldMuted, 1)
				Theme.Padding(row, 12, 6)
				Theme.MakeLabel(row, string.format("%s (%s • OVR %d • %s)", h.Name, h.ClassId, h.PeakOverall, h.Potential), UDim2.new(0.65, 0, 1, 0), nil, 14, Theme.GoldBright, true)
				Theme.MakeLabel(row, string.format("Age %d • %d runs • Fame %d", h.RetiredAge, h.ExpeditionsCompleted, h.Fame), UDim2.new(0.35, 0, 1, 0), UDim2.new(0.65, 0, 0, 0), 13, Theme.TextSecondary, false, Enum.TextXAlignment.Right, Theme.FontMono)
			end
		end

		Theme.MakeHeaderBanner(scroll, "Fallen Memorial", "Honoring heroes who perished permanently in the depths.")
		if #state.FallenMemorial == 0 then
			Theme.MakeLabel(scroll, "No guild members have fallen yet.", UDim2.new(1, 0, 0, 32), nil, 14, Theme.TextMuted, false)
		else
			for i, f in ipairs(state.FallenMemorial) do
				local row = Theme.MakeFrame(scroll, UDim2.new(1, 0, 0, 46), nil, Color3.fromRGB(32, 20, 22), 0)
				row.LayoutOrder = 100 + i
				Theme.Corner(row, 5)
				Theme.Stroke(row, sem.Danger, 1)
				Theme.Padding(row, 12, 6)
				Theme.MakeLabel(row, string.format("%s (%s • OVR %d) — %s", f.Name, f.ClassId, f.Overall, f.DungeonName), UDim2.new(0.62, 0, 1, 0), nil, 14, Theme.TextPrimary, true)
				Theme.MakeLabel(row, string.format("%dd tenure • %d kills • %s", f.TenureDays, f.KillCount, f.CauseOfDeath), UDim2.new(0.38, 0, 1, 0), UDim2.new(0.62, 0, 0, 0), 13, Theme.TextMuted, false, Enum.TextXAlignment.Right)
			end
		end
	end
end

return WarLedgerView

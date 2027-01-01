--!strict

-- Guild Dashboard (Phase B Vertical Slice)
-- 2-Column Candlelit War-Room Desk:
--   Left  (63%): Calamity Pulse Strip + Operations Board + Contracts Board (Power-Up vs Sabotage)
--   Right (37%): Priority Inbox Peek (Parchment Card for top urgent writ) + Swappable Ledger

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Types = require(ReplicatedStorage.Shared.Types)
local DungeonsConfig = require(ReplicatedStorage.Shared.Config.DungeonsConfig)
local StatCalculator = require(ReplicatedStorage.Shared.Util.StatCalculator)

local StateStore = require(script.Parent.Parent.Parent.Controllers.StateStore)
local Theme = require(script.Parent.Parent.Theme)
local MedievalKit = require(script.Parent.Parent.Components.MedievalKit)

export type PortalHooks = {
	OnNavigate: (tab: string, subTab: string?, extraId: string?) -> (),
	OpenAdventurer: (advId: string) -> (),
	OpenMissive: (eventId: string) -> (),
	OpenDungeon: (dungeonId: string) -> (),
	OpenCodex: () -> (),
	AdvanceDay: () -> (),
}

type ContractFilter = "All" | "PowerUp" | "Sabotage"
type LedgerTab = "Party" | "Rivals" | "Vault"

local PortalView = {}

local contractFilter: ContractFilter = "All"
local ledgerTab: LedgerTab = "Party"

local function condTone(c: number): MedievalKit.ChipTone
	if c >= 85 then return "Verdant" end
	if c >= 60 then return "Gold" end
	return "Crimson"
end

local function findHeroById(state: Types.ClientStateSnapshot, id: string): Types.ScoutedAdventurerView?
	for _, adv in ipairs(state.Roster) do
		if adv.Id == id then return adv end
	end
	return nil
end

local function pickHeroDungeon(state: Types.ClientStateSnapshot): (any, number)
	local readyOvrs: { number } = {}
	for _, adv in ipairs(state.Roster) do
		if not adv.IsDead and not adv.Injury and not adv.AssignedExpeditionId then
			table.insert(readyOvrs, adv.ExactOverall or 50)
		end
	end
	table.sort(readyOvrs, function(a, b) return a > b end)
	local topN = math.min(4, #readyOvrs)
	local avgOvr = 45
	if topN > 0 then
		local sum = 0
		for i = 1, topN do sum += readyOvrs[i] end
		avgOvr = math.floor(sum / topN + 0.5)
	end
	local best = DungeonsConfig.List[1]
	local bestDiff = math.huge
	for _, d in ipairs(DungeonsConfig.List) do
		local diff = math.abs(d.RecommendedOvr - avgOvr)
		if d.Tier <= state.GuildTier + 1 and diff < bestDiff then
			best = d
			bestDiff = diff
		end
	end
	return best, avgOvr
end

function PortalView.Render(container: Frame, state: Types.ClientStateSnapshot, hooks: PortalHooks)
	Theme.ClearChildren(container)
	local sem = Theme.GetSemantic()

	local leftCol = Theme.MakeFrame(container, UDim2.new(0.63, -6, 1, 0), UDim2.new(0, 0, 0, 0), Theme.DeskObsidian, 1)
	local rightCol = Theme.MakeFrame(container, UDim2.new(0.37, -6, 1, 0), UDim2.new(0.63, 6, 0, 0), Theme.DeskObsidian, 1)

	-- ========================================================================
	-- LEFT 1: CALAMITY CAMPAIGN PULSE STRIP (56px)
	-- ========================================================================
	local cal = state.Calamity
	local pulse = Theme.MakeFrame(leftCol, UDim2.new(1, 0, 0, 56), UDim2.new(0, 0, 0, 0), Theme.ChromeIron, 0)
	Theme.Corner(pulse, Theme.RadiusFrame)
	Theme.Stroke(pulse, Theme.BorderGold, 1.3)
	Theme.Padding(pulse, 12, 8)

	local daysToRaid = math.max(0, (cal and cal.RaidDay or 120) - state.CurrentDay)
	local lordName = if cal then cal.LordName else "The Iron Warlord"
	Theme.MakeLabel(pulse, lordName:upper(), UDim2.new(0.42, 0, 0, 20), UDim2.new(0, 0, 0, 0), 15, Theme.GoldBright, true, Enum.TextXAlignment.Left, Theme.FontDisplay)
	Theme.MakeLabel(pulse, string.format("Year %d Raid  •  %dd remaining", cal and cal.YearNumber or state.Year, daysToRaid), UDim2.new(0.42, 0, 0, 18), UDim2.new(0, 0, 0, 21), 14, Theme.TextMuted, false, Enum.TextXAlignment.Left, Theme.FontMono)

	local aspects = (cal and cal.Aspects) or {}
	local sabotaged = 0
	for i = 1, 3 do
		local a = aspects[i]
		local isDone = a ~= nil and a.Neutralized == true
		if isDone then sabotaged += 1 end
		local pip = Theme.MakeFrame(pulse, UDim2.new(0, 20, 0, 20), UDim2.new(0.44, (i - 1) * 26, 0.5, -10), if isDone then Theme.Verdant else Theme.WaxCrimson, 0)
		Theme.Corner(pip, Theme.RadiusSharp)
		Theme.Stroke(pip, if isDone then Theme.VerdantText else Color3.fromRGB(220, 122, 110), 1.2)
		Theme.MakeLabel(pip, if isDone then "X" else "!", UDim2.new(1, 0, 1, 0), nil, 14, Theme.TextPrimary, true, Enum.TextXAlignment.Center, Theme.FontMono)
	end
	if cal and cal.EnragedDesperation then
		MedievalKit.RiskChip(pulse, "ENRAGED", "Crimson", UDim2.new(0, 108, 0, 24), UDim2.new(0.44, 86, 0.5, -12), false)
	else
		Theme.MakeLabel(pulse, string.format("%d/3 Neutralized", sabotaged), UDim2.new(0, 124, 0, 20), UDim2.new(0.44, 84, 0.5, -10), 14, if sabotaged > 0 then sem.Positive else Theme.TextSecondary, true, Enum.TextXAlignment.Left, Theme.FontMono)
	end

	local warBtn = MedievalKit.ForgedButton(pulse, "War Ledger", UDim2.new(0, 118, 0, 32), UDim2.new(1, -118, 0.5, -16), { Variant = "Primary" })
	warBtn.MouseButton1Click:Connect(function() hooks.OnNavigate("WarLedger", "Calamity", nil) end)

	-- ========================================================================
	-- LEFT 2: CENTRAL OPERATIONS BOARD (Parallel Timed Tracks)
	-- ========================================================================
	local opsPanel, opsHead, opsBody = MedievalKit.LedgerPanel(leftCol, "OPERATIONS BOARD", UDim2.new(1, 0, 0.32, -26), UDim2.new(0, 0, 0, 66), { GoldBorder = false })

	local injuredHeroes: { Types.ScoutedAdventurerView } = {}
	for _, adv in ipairs(state.Roster) do
		if adv.Injury and not adv.IsDead then
			table.insert(injuredHeroes, adv)
		end
	end
	local activeScouts: { any } = {}
	for _, m in ipairs(state.MarketListings) do
		if m.IsScouting then table.insert(activeScouts, m) end
	end
	local trainingList = state.ActiveTraining or {}

	Theme.MakeLabel(
		opsHead,
		string.format("Delve %d/%d • Inj %d • Trn %d • Sct %d", #state.ActiveExpeditions, state.Modifiers.MaxConcurrentSquads, #injuredHeroes, #trainingList, #activeScouts),
		UDim2.new(1, 0, 1, 0),
		nil,
		14,
		Theme.TextMuted,
		false,
		Enum.TextXAlignment.Right,
		Theme.FontMono
	)

	local opsList = Theme.MakeScrollList(opsBody, UDim2.new(1, 0, 1, 0), nil, 6)
	local opOrder = 0

	for _, exp in ipairs(state.ActiveExpeditions) do
		opOrder += 1
		local prog = math.clamp(1 - (exp.DaysRemaining / math.max(1, exp.TotalDays)), 0.08, 1)
		local row = MedievalKit.ProgressTrack(
			opsList,
			"Delve: " .. exp.DungeonName,
			string.format("%d Heroes • %s Mode", #exp.PartyIds, exp.Tactics.Mode),
			prog,
			tostring(exp.DaysRemaining) .. "d left",
			"Crimson",
			UDim2.new(1, 0, 0, 52)
		)
		row.LayoutOrder = opOrder
		local hit = Instance.new("TextButton")
		hit.Size = UDim2.new(1, 0, 1, 0)
		hit.BackgroundTransparency = 1
		hit.Text = ""
		hit.Parent = row
		hit.MouseButton1Click:Connect(function() hooks.OnNavigate("Expeditions", "Active", nil) end)
	end

	for _, adv in ipairs(injuredHeroes) do
		opOrder += 1
		local inj = adv.Injury :: Types.InjuryState
		local prog = math.clamp(1 - (inj.DaysRemaining / math.max(1, inj.DaysRemaining + 2)), 0.15, 0.92)
		local row = MedievalKit.ProgressTrack(
			opsList,
			"Infirmary: " .. adv.Name,
			inj.Name .. " • Recovering",
			prog,
			tostring(inj.DaysRemaining) .. "d left",
			"Crimson",
			UDim2.new(1, 0, 0, 52)
		)
		row.LayoutOrder = opOrder
		local hit = Instance.new("TextButton")
		hit.Size = UDim2.new(1, 0, 1, 0)
		hit.BackgroundTransparency = 1
		hit.Text = ""
		hit.Parent = row
		hit.MouseButton1Click:Connect(function() hooks.OpenAdventurer(adv.Id) end)
	end

	for _, trn in ipairs(trainingList) do
		opOrder += 1
		local adv = findHeroById(state, trn.AdvId)
		local hName = if adv then adv.Name else trn.AdvId
		local prog = math.clamp(1 - (trn.DaysRemaining / math.max(1, trn.TotalDays)), 0.08, 1)
		local row = MedievalKit.ProgressTrack(
			opsList,
			"Training: " .. hName,
			"Drill Focus: " .. trn.FocusStat,
			prog,
			tostring(trn.DaysRemaining) .. "d left",
			"Slate",
			UDim2.new(1, 0, 0, 52)
		)
		row.LayoutOrder = opOrder
	end

	for _, m in ipairs(activeScouts) do
		opOrder += 1
		local row = MedievalKit.ProgressTrack(
			opsList,
			"Scouting: " .. m.View.Name,
			m.View.ClassId .. " • Fog-of-War Probe",
			math.clamp(m.ScoutProgress, 0.08, 1),
			tostring(math.floor(m.ScoutProgress * 100 + 0.5)) .. "%",
			"Slate",
			UDim2.new(1, 0, 0, 52)
		)
		row.LayoutOrder = opOrder
	end

	if opOrder < 2 then
		local standby = Theme.MakeFrame(opsList, UDim2.new(1, 0, 0, 74), nil, Theme.BgInset, 0.35)
		standby.LayoutOrder = opOrder + 1
		Theme.Corner(standby, Theme.RadiusCard)
		Theme.Stroke(standby, Theme.Border, 1)
		Theme.Padding(standby, 10, 8)
		Theme.MakeLabel(standby, "Idle guild capacity ready. Dispatch parallel squads, drills, or scouts:", UDim2.new(1, 0, 0, 20), nil, 14, Theme.TextSecondary, false)

		local dBtn = MedievalKit.ForgedButton(standby, "Prepare Delve", UDim2.new(0.32, -4, 0, 32), UDim2.new(0, 0, 0, 26), { Variant = "Primary" })
		dBtn.MouseButton1Click:Connect(function() hooks.OnNavigate("Expeditions", "Prep", nil) end)

		local tBtn = MedievalKit.ForgedButton(standby, "Training Grounds", UDim2.new(0.34, -4, 0, 32), UDim2.new(0.33, 2, 0, 26), { Variant = "Slate" })
		tBtn.MouseButton1Click:Connect(function() hooks.OnNavigate("Guildhall", "Estate", nil) end)

		local sTarget: any = nil
		for _, m in ipairs(state.MarketListings) do
			if not m.IsScouting and m.ScoutProgress < 1 then sTarget = m break end
		end
		local sBtn = MedievalKit.ForgedButton(standby, if sTarget then "Scout Prospect" else "Transfer Ledger", UDim2.new(0.33, -2, 0, 32), UDim2.new(0.67, 4, 0, 26), { Variant = "Verdant" })
		sBtn.MouseButton1Click:Connect(function()
			if sTarget then
				StateStore.Dispatch("ScoutTarget", { ListingId = sTarget.Id })
			else
				hooks.OnNavigate("Recruitment", "OpenMarket", nil)
			end
		end)
	end
	opsPanel.ZIndex = leftCol.ZIndex + 1

	-- ========================================================================
	-- LEFT 3: CONTRACTS BOARD (Power-Up vs. Sabotage + Salvage)
	-- ========================================================================
	local _, cHead, cBody = MedievalKit.LedgerPanel(leftCol, "CONTRACTS BOARD", UDim2.new(1, 0, 0.68, -48), UDim2.new(0, 0, 0.32, 48), { GoldBorder = false })

	local cTabLayout = Instance.new("UIListLayout")
	cTabLayout.SortOrder = Enum.SortOrder.LayoutOrder
	cTabLayout.FillDirection = Enum.FillDirection.Horizontal
	cTabLayout.HorizontalAlignment = Enum.HorizontalAlignment.Right
	cTabLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	cTabLayout.Padding = UDim.new(0, 6)
	cTabLayout.Parent = cHead

	local filters: { { Id: ContractFilter, Label: string } } = {
		{ Id = "All", Label = "All" },
		{ Id = "PowerUp", Label = "Power-Up" },
		{ Id = "Sabotage", Label = "Sabotage" },
	}
	for i, f in ipairs(filters) do
		local b = MedievalKit.RibbonTab(cHead, f.Label, contractFilter == f.Id, UDim2.new(0, if f.Id == "All" then 54 else 86, 1, 0), nil, { TextSize = 14 })
		b.LayoutOrder = i
		b.MouseButton1Click:Connect(function()
			contractFilter = f.Id
			PortalView.Render(container, StateStore.Get(), hooks)
		end)
	end

	local cList = Theme.MakeScrollList(cBody, UDim2.new(1, 0, 1, 0), nil, 8)
	local cOrder = 0

	for _, sal in ipairs(state.SalvageContracts or {}) do
		cOrder += 1
		local daysLeft = math.max(0, sal.ExpiresOnDay - state.CurrentDay)
		local card = Theme.MakeFrame(cList, UDim2.new(1, 0, 0, 68), nil, Color3.fromRGB(52, 26, 24), 0)
		card.LayoutOrder = cOrder
		Theme.Corner(card, Theme.RadiusCard)
		Theme.Stroke(card, Theme.WaxCrimson, 1.5)
		Theme.Padding(card, 10, 6)
		MedievalKit.RiskChip(card, "SALVAGE", "Crimson", UDim2.new(0, 102, 0, 22), UDim2.new(0, 0, 0, 0), false)
		Theme.MakeLabel(card, sal.DungeonName, UDim2.new(1, -242, 0, 22), UDim2.new(0, 110, 0, 0), 15, Theme.TextPrimary, true, Enum.TextXAlignment.Left, Theme.FontDisplay)
		Theme.MakeLabel(card, string.format("Expires %dd • %d fallen items to recover", daysLeft, #sal.Items), UDim2.new(1, -140, 0, 20), UDim2.new(0, 0, 0, 30), 14, Theme.GoldMuted, false, Enum.TextXAlignment.Left, Theme.FontMono)
		local recBtn = MedievalKit.ForgedButton(card, "Recover", UDim2.new(0, 112, 0, 32), UDim2.new(1, -112, 0.5, -16), { Variant = "Crimson" })
		recBtn.MouseButton1Click:Connect(function() hooks.OnNavigate("Expeditions", "Prep", sal.DungeonId) end)
	end

	for _, sc in ipairs(state.SideContracts or {}) do
		if sc.Completed then continue end
		if contractFilter == "PowerUp" and sc.Category ~= "PowerUp" then continue end
		if contractFilter == "Sabotage" and sc.Category ~= "Sabotage" then continue end
		cOrder += 1
		local tone: MedievalKit.ChipTone = if sc.Category == "Sabotage" then "Crimson" elseif sc.Category == "Vanguard" then "Gold" else "Verdant"
		local card = Theme.MakeFrame(cList, UDim2.new(1, 0, 0, 74), nil, Theme.SlateVellum, 0)
		card.LayoutOrder = cOrder
		Theme.Corner(card, Theme.RadiusCard)
		Theme.Stroke(card, Theme.Border, 1)
		Theme.Padding(card, 10, 6)

		MedievalKit.RiskChip(card, if sc.Category == "PowerUp" then "POWER-UP" else sc.Category:upper(), tone, UDim2.new(0, 118, 0, 22), UDim2.new(0, 0, 0, 0), false)
		Theme.MakeLabel(card, sc.Title, UDim2.new(1, -252, 0, 22), UDim2.new(0, 126, 0, 0), 15, Theme.TextPrimary, true, Enum.TextXAlignment.Left, Theme.FontDisplay)
		local metaRow = Theme.MakeFrame(card, UDim2.new(1, -128, 0, 20), UDim2.new(0, 0, 0, 25), Theme.SlateVellum, 1)
		local mrLay = Instance.new("UIListLayout")
		mrLay.SortOrder = Enum.SortOrder.LayoutOrder
		mrLay.FillDirection = Enum.FillDirection.Horizontal
		mrLay.VerticalAlignment = Enum.VerticalAlignment.Center
		mrLay.Padding = UDim.new(0, 8)
		mrLay.Parent = metaRow
		local mrTxt = Theme.MakeLabel(
			metaRow,
			string.format("%dd • Rec OVR %d • %s •", sc.DurationDays, sc.RecommendedOvr, sc.RiskRating),
			UDim2.new(0, 0, 0, 20),
			nil,
			14,
			Theme.GoldBright,
			false,
			Enum.TextXAlignment.Left,
			Theme.FontUI
		)
		mrTxt.AutomaticSize = Enum.AutomaticSize.X
		mrTxt.TextWrapped = false
		mrTxt.LayoutOrder = 1
		MedievalKit.GoldAmount(metaRow, sc.GoldReward, { SizePx = 15, TextSize = 14, ShowSign = true, Color = Theme.GoldBright }).LayoutOrder = 2
		local imp = Theme.MakeLabel(card, sc.ImpactLabel, UDim2.new(1, -128, 0, 18), UDim2.new(0, 0, 0, 44), 14, Theme.TextMuted, false)
		imp.TextTruncate = Enum.TextTruncate.AtEnd

		local goBtn = MedievalKit.ForgedButton(card, "Prepare", UDim2.new(0, 112, 0, 34), UDim2.new(1, -112, 0.5, -17), { Variant = if sc.Category == "Sabotage" then "Crimson" else "Primary" })
		goBtn.MouseButton1Click:Connect(function() hooks.OnNavigate("Expeditions", "Prep", sc.DungeonId) end)
	end

	if cOrder == 0 then
		local heroDungeon, avgOvr = pickHeroDungeon(state)
		local mCard = Theme.MakeFrame(cList, UDim2.new(1, 0, 0, 116), nil, Theme.SlateVellum, 0)
		Theme.Corner(mCard, Theme.RadiusCard)
		Theme.Stroke(mCard, Theme.BorderGold, 1.2)
		Theme.Padding(mCard, 12, 10)
		MedievalKit.RiskChip(mCard, "TIER " .. tostring(heroDungeon.Tier), "Gold", UDim2.new(0, 88, 0, 22), UDim2.new(0, 0, 0, 0), false)
		Theme.MakeLabel(mCard, heroDungeon.Name, UDim2.new(1, -100, 0, 24), UDim2.new(0, 96, 0, 0), 17, Theme.TextPrimary, true, Enum.TextXAlignment.Left, Theme.FontDisplay)
		Theme.MakeLabel(mCard, string.format("Rec OVR %d vs Party %d  •  Bounty %s", heroDungeon.RecommendedOvr, avgOvr, StatCalculator.FormatGold(heroDungeon.BaseGoldReward)), UDim2.new(1, 0, 0, 20), UDim2.new(0, 0, 0, 32), 14, Theme.GoldMuted, false, Enum.TextXAlignment.Left, Theme.FontMono)
		local pBtn = MedievalKit.ForgedButton(mCard, "Formation", UDim2.new(0, 126, 0, 32), UDim2.new(0, 0, 1, -32), { Variant = "Primary" })
		pBtn.MouseButton1Click:Connect(function() hooks.OnNavigate("Expeditions", "Prep", heroDungeon.Id) end)
		local iBtn = MedievalKit.ForgedButton(mCard, "Scout Dossier", UDim2.new(0, 138, 0, 32), UDim2.new(0, 134, 1, -32), { Variant = "Iron" })
		iBtn.MouseButton1Click:Connect(function() hooks.OpenDungeon(heroDungeon.Id) end)
	end

	-- ========================================================================
	-- RIGHT 1: PRIORITY INBOX PEEK (Top Urgent Writ on Selective Parchment!)
	-- ========================================================================
	local _, inbHead, inbBody = MedievalKit.LedgerPanel(rightCol, "PRIORITY INBOX", UDim2.new(1, 0, 0.50, -5), UDim2.new(0, 0, 0, 0), { GoldBorder = state.HasUrgentInbox })
	local inboxBtn = MedievalKit.ForgedButton(inbHead, "Full Inbox", UDim2.new(0, 108, 1, 0), UDim2.new(1, -108, 0, 0), { Variant = "Iron" })
	inboxBtn.MouseButton1Click:Connect(function() hooks.OnNavigate("Portal", "Inbox", nil) end)

	local urgentEv: Types.InboxEvent? = nil
	for _, ev in ipairs(state.Inbox) do
		if ev.RequiresResponse and not ev.Resolved then
			urgentEv = ev
			break
		end
	end

	local feedTopY = 0
	if urgentEv then
		local expTxt = if urgentEv.ExpiresOnDay then ("  •  " .. tostring(math.max(0, urgentEv.ExpiresOnDay - state.CurrentDay)) .. "d left") else ""
		local _, _, pBody = MedievalKit.ParchmentCard(inbBody, urgentEv.Title, UDim2.new(1, 0, 0, 152), UDim2.new(0, 0, 0, 0), {
			Subtitle = urgentEv.Category:upper() .. expTxt,
			WaxSealText = "!",
			HeaderHeight = 40,
			PaddingX = 12,
			PaddingY = 8,
		})
		local bodyPreview = string.gsub(urgentEv.Body, "\n", " ")
		local pTxt = Theme.MakeLabel(pBody, bodyPreview, UDim2.new(1, 0, 0, 48), nil, 14, Theme.InkSepia, false)
		pTxt.TextTruncate = Enum.TextTruncate.AtEnd
		pTxt.TextStrokeTransparency = 1
		if urgentEv.Choices and #urgentEv.Choices > 0 then
			for ci = 1, math.min(2, #urgentEv.Choices) do
				local ch = urgentEv.Choices[ci]
				local cb = MedievalKit.ForgedButton(pBody, ch.Label, UDim2.new(0.49, -2, 0, 32), UDim2.new((ci - 1) * 0.51, 0, 1, -32), {
					Variant = if ci == 1 then "Verdant" else "Crimson",
				})
				cb.MouseButton1Click:Connect(function()
					StateStore.Dispatch("ResolveInbox", { EventId = urgentEv.Id, ChoiceId = ch.Id })
				end)
			end
		end
		feedTopY = 160
	end

	local miniList = Theme.MakeScrollList(inbBody, UDim2.new(1, 0, 1, -feedTopY), UDim2.new(0, 0, 0, feedTopY), 6)
	local shown = 0
	for _, ev in ipairs(state.Inbox) do
		if urgentEv and ev.Id == urgentEv.Id then continue end
		if shown >= (if urgentEv then 2 else 4) then break end
		shown += 1
		local card = MedievalKit.ForgedButton(miniList, "", UDim2.new(1, 0, 0, 56), nil, { Variant = "Iron" })
		card.LayoutOrder = shown
		local tTone: MedievalKit.ChipTone = if ev.Category == "Expedition" then "Slate" elseif ev.Category == "Finance" then "Verdant" else "Gold"
		MedievalKit.RiskChip(card, ev.Category:upper(), tTone, UDim2.new(0, 108, 0, 20), UDim2.new(0, 8, 0, 6), false)
		Theme.MakeLabel(card, "D" .. tostring(ev.Day), UDim2.new(0, 56, 0, 20), UDim2.new(1, -64, 0, 6), 14, Theme.TextMuted, false, Enum.TextXAlignment.Right, Theme.FontMono)
		local titleLbl = Theme.MakeLabel(card, ev.Title, UDim2.new(1, -16, 0, 22), UDim2.new(0, 8, 0, 28), 14, Theme.TextPrimary, true, Enum.TextXAlignment.Left, Theme.FontDisplay)
		titleLbl.TextTruncate = Enum.TextTruncate.AtEnd
		card.MouseButton1Click:Connect(function() hooks.OpenMissive(ev.Id) end)
	end

	-- Fill Day-1 void purposefully when inbox has few items
	if not urgentEv and shown <= 2 then
		local livingCount, readyCount = 0, 0
		for _, a in ipairs(state.Roster) do
			if not a.IsDead then
				livingCount += 1
				if not a.Injury and not a.AssignedExpeditionId then readyCount += 1 end
			end
		end
		local readyPct = if livingCount > 0 then math.floor((readyCount / livingCount) * 100 + 0.5) else 0
		local wageDays = 7 - ((state.CurrentDay - 1) % 7)
		local wageTotal = state.WeeklyWages + state.WeeklyUpkeep
		local brief = Theme.MakeFrame(miniList, UDim2.new(1, 0, 0, 96), nil, Theme.BgInset, 0.2)
		brief.LayoutOrder = shown + 1
		Theme.Corner(brief, Theme.RadiusCard)
		Theme.Stroke(brief, Theme.Border, 1)
		Theme.Padding(brief, 10, 8)
		Theme.MakeLabel(brief, "DAILY GUILD BRIEF", UDim2.new(1, 0, 0, 18), nil, 14, Theme.GoldBright, true, Enum.TextXAlignment.Left, Theme.FontDisplay)
		Theme.MakeLabel(brief, string.format("Next Wage Day: %dd  •  Upkeep: %s", wageDays, StatCalculator.FormatNumber(wageTotal)), UDim2.new(1, 0, 0, 20), UDim2.new(0, 0, 0, 24), 14, if state.Gold >= wageTotal then Theme.TextPrimary else sem.Danger, false, Enum.TextXAlignment.Left, Theme.FontMono)
		Theme.MakeLabel(brief, string.format("Ready Roster: %d/%d (%d%%)", readyCount, livingCount, readyPct), UDim2.new(1, 0, 0, 20), UDim2.new(0, 0, 0, 46), 14, Theme.VerdantText, false, Enum.TextXAlignment.Left, Theme.FontMono)
		Theme.MakeLabel(brief, "Advance time with CONTINUE to resolve operations.", UDim2.new(1, 0, 0, 18), UDim2.new(0, 0, 0, 66), 14, Theme.TextMuted, false)
	end

	-- ========================================================================
	-- RIGHT 2: SWAPPABLE GUILD LEDGER (Party | Rivals | Vault)
	-- ========================================================================
	local _, lHead, lBody = MedievalKit.LedgerPanel(rightCol, "GUILD LEDGER", UDim2.new(1, 0, 0.50, -5), UDim2.new(0, 0, 0.50, 5), { GoldBorder = false })
	local lTabLayout = Instance.new("UIListLayout")
	lTabLayout.SortOrder = Enum.SortOrder.LayoutOrder
	lTabLayout.FillDirection = Enum.FillDirection.Horizontal
	lTabLayout.HorizontalAlignment = Enum.HorizontalAlignment.Right
	lTabLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	lTabLayout.Padding = UDim.new(0, 6)
	lTabLayout.Parent = lHead

	local lTabs: { LedgerTab } = { "Party", "Rivals", "Vault" }
	for i, lt in ipairs(lTabs) do
		local b = MedievalKit.RibbonTab(lHead, lt, ledgerTab == lt, UDim2.new(0, 64, 1, 0), nil, { TextSize = 14 })
		b.LayoutOrder = i
		b.MouseButton1Click:Connect(function()
			ledgerTab = lt
			PortalView.Render(container, StateStore.Get(), hooks)
		end)
	end

	local lList = Theme.MakeScrollList(lBody, UDim2.new(1, 0, 1, 0), nil, 6)
	if ledgerTab == "Party" then
		local living: { Types.ScoutedAdventurerView } = {}
		for _, a in ipairs(state.Roster) do
			if not a.IsDead then table.insert(living, a) end
		end
		for i = 1, math.min(5, #living) do
			local adv = living[i]
			local row = MedievalKit.ForgedButton(lList, "", UDim2.new(1, 0, 0, 40), nil, { Variant = "Iron" })
			row.LayoutOrder = i
			MedievalKit.PortraitFrame(row, adv.ClassId, 28, UDim2.new(0, 6, 0.5, -14))
			local nLbl = Theme.MakeLabel(row, adv.Name, UDim2.new(0.46, -24, 1, 0), UDim2.new(0, 40, 0, 0), 14, Theme.TextPrimary, true)
			nLbl.TextTruncate = Enum.TextTruncate.AtEnd
			Theme.MakeLabel(row, tostring(adv.Condition) .. "%", UDim2.new(0, 48, 1, 0), UDim2.new(0.56, 0, 0, 0), 14, if adv.Condition >= 85 then sem.Positive elseif adv.Condition >= 60 then Theme.Gold else sem.Danger, true, Enum.TextXAlignment.Right, Theme.FontMono)
			local stText = if adv.Injury then ("INJ " .. tostring(adv.Injury.DaysRemaining) .. "d") elseif adv.AssignedExpeditionId then "DELVE" else "READY"
			MedievalKit.RiskChip(row, stText, if adv.Injury then "Crimson" elseif adv.AssignedExpeditionId then "Slate" else condTone(adv.Condition), UDim2.new(0, 86, 0, 22), UDim2.new(1, -92, 0.5, -11), false)
			row.MouseButton1Click:Connect(function() hooks.OpenAdventurer(adv.Id) end)
		end
	elseif ledgerTab == "Rivals" then
		local rivals = state.RivalGuilds or {}
		local board: { any } = { { Name = state.GuildName, Tier = state.GuildTier, Prestige = state.Prestige, IsPlayer = true } }
		for i = 1, math.min(4, #rivals) do
			table.insert(board, { Name = rivals[i].Name, Tier = rivals[i].Tier, Prestige = rivals[i].Prestige, IsPlayer = false })
		end
		table.sort(board, function(a, b) return a.Prestige > b.Prestige end)
		for rank, row in ipairs(board) do
			local f = Theme.MakeFrame(lList, UDim2.new(1, 0, 0, 36), nil, if row.IsPlayer then Theme.BgParchment else Theme.BgInset, 0)
			f.LayoutOrder = rank
			Theme.Corner(f, Theme.RadiusSharp)
			Theme.Stroke(f, if row.IsPlayer then Theme.BorderGold else Theme.Border, 1)
			Theme.Padding(f, 8, 4)
			Theme.MakeLabel(f, "#" .. tostring(rank), UDim2.new(0, 32, 1, 0), nil, 14, Theme.Gold, true, Enum.TextXAlignment.Left, Theme.FontMono)
			local nm = Theme.MakeLabel(f, row.Name, UDim2.new(1, -138, 1, 0), UDim2.new(0, 36, 0, 0), 14, if row.IsPlayer then Theme.GoldBright else Theme.TextPrimary, row.IsPlayer)
			nm.TextTruncate = Enum.TextTruncate.AtEnd
			Theme.MakeLabel(f, "T" .. tostring(row.Tier), UDim2.new(0, 32, 1, 0), UDim2.new(1, -96, 0, 0), 14, Theme.TextMuted, false, Enum.TextXAlignment.Center, Theme.FontMono)
			Theme.MakeLabel(f, tostring(row.Prestige) .. " P", UDim2.new(0, 62, 1, 0), UDim2.new(1, -62, 0, 0), 14, sem.Info, true, Enum.TextXAlignment.Right, Theme.FontMono)
		end
	else
		local grid = Theme.MakeFrame(lList, UDim2.new(1, 0, 0, 196), nil, Theme.DeskObsidian, 1)
		local netWk = state.WeeklyPassiveIncome - (state.WeeklyWages + state.WeeklyUpkeep)
		local boxes: { { Label: string, Amt: number, Color: Color3, ShowSign: boolean } } = {
			{ Label = "Vault Gold", Amt = state.Gold, Color = Theme.GoldBright, ShowSign = false },
			{ Label = "Weekly Net", Amt = netWk, Color = if netWk >= 0 then sem.Positive else sem.Danger, ShowSign = true },
			{ Label = "Wages / Wk", Amt = -state.WeeklyWages, Color = sem.Danger, ShowSign = true },
			{ Label = "Upkeep / Wk", Amt = -state.WeeklyUpkeep, Color = sem.Danger, ShowSign = true },
			{ Label = "Income / Wk", Amt = state.WeeklyPassiveIncome, Color = sem.Positive, ShowSign = true },
			{ Label = "Last Wk Net", Amt = state.WeeklyLastIncome - state.WeeklyLastExpense, Color = Theme.TextPrimary, ShowSign = true },
		}
		for i, bx in ipairs(boxes) do
			local c = (i - 1) % 2
			local r = math.floor((i - 1) / 2)
			local cell = Theme.MakeFrame(grid, UDim2.new(0.49, -2, 0, 56), UDim2.new(c * 0.51, 0, 0, r * 64), Theme.BgInset, 0)
			Theme.Corner(cell, Theme.RadiusSharp)
			Theme.Stroke(cell, Theme.Border, 1)
			Theme.Padding(cell, 8, 5)
			Theme.MakeLabel(cell, bx.Label, UDim2.new(1, 0, 0, 18), nil, 14, Theme.TextMuted, false)
			MedievalKit.GoldAmount(cell, bx.Amt, { SizePx = 15, TextSize = 15, Color = bx.Color, ShowSign = bx.ShowSign, Pos = UDim2.new(0, 0, 0, 21) })
		end
	end
end

return PortalView

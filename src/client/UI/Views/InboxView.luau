--!strict

-- Herald's Dispatches (Phase B: Priority Inbox vs. Non-Blocking Chronicle Split)
--   Priority / Decree / Poaching writs (Report == nil) -> Warm Aged Parchment (#DFD0B2)
--   Expedition Reports (Report ~= nil)                 -> Dark Slate-Vellum (#2A2521)

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Types = require(ReplicatedStorage.Shared.Types)
local StatCalculator = require(ReplicatedStorage.Shared.Util.StatCalculator)

local StateStore = require(script.Parent.Parent.Parent.Controllers.StateStore)
local Theme = require(script.Parent.Parent.Theme)
local TooltipController = require(script.Parent.Parent.Components.TooltipController)
local MedievalKit = require(script.Parent.Parent.Components.MedievalKit)

local InboxView = {}

type InboxFilter = "Priority" | "Reports" | "Chronicle"

local selectedEventId: string? = nil
local activeFilter: InboxFilter = "Priority"
local reportTab: "DataHub" | "BattleLog" = "DataHub"

local function matchesFilter(ev: Types.InboxEvent, filter: InboxFilter): boolean
	if filter == "Priority" then
		return (ev.RequiresResponse and not ev.Resolved)
			or ev.Category == "Calamity"
			or ev.Category == "System"
			or ev.Category == "Transfer"
			or ev.Category == "Poach"
			or ev.Category == "Morale"
			or ev.Category == "Retirement"
			or ev.Category == "Finance"
	elseif filter == "Reports" then
		return ev.Report ~= nil or ev.Category == "Expedition" or ev.Category == "Milestone"
	end
	return false
end

local function categoryTone(ev: Types.InboxEvent): MedievalKit.ChipTone
	if ev.RequiresResponse and not ev.Resolved then return "Crimson" end
	if ev.Category == "Milestone" or ev.Category == "Calamity" then return "Gold" end
	if ev.Category == "Expedition" then return "Slate" end
	if ev.Category == "Finance" then return "Verdant" end
	return "Neutral"
end

function InboxView.Render(container: Frame, state: Types.ClientStateSnapshot, preselectEventId: string?)
	Theme.ClearChildren(container)
	local sem = Theme.GetSemantic()
	if preselectEventId then
		selectedEventId = preselectEventId
		activeFilter = "Priority"
	end

	local urgentCount = 0
	for _, ev in ipairs(state.Inbox) do
		if ev.RequiresResponse and not ev.Resolved then
			urgentCount += 1
		end
	end

	-- Left Pane: Herald's Dispatches
	local _, leftHead, leftBody = MedievalKit.LedgerPanel(container, "HERALD'S DISPATCHES", UDim2.new(0.38, -6, 1, 0), nil, { GoldBorder = false })
	Theme.MakeLabel(leftHead, string.format("%d writs • %d log", #state.Inbox, #(state.Chronicle or {})), UDim2.new(1, 0, 1, 0), nil, 14, Theme.TextMuted, false, Enum.TextXAlignment.Right, Theme.FontMono)

	local filterRow = Theme.MakeFrame(leftBody, UDim2.new(1, 0, 0, 34), nil, Theme.ChromeIron, 1)
	local filters: { InboxFilter } = { "Priority", "Reports", "Chronicle" }
	for i, fName in ipairs(filters) do
		local pill = MedievalKit.RibbonTab(
			filterRow,
			fName,
			activeFilter == fName,
			UDim2.new(0.32, -2, 0, 30),
			UDim2.new((i - 1) * 0.34, 0, 0, 0),
			{
				TextSize = 14,
				UseWaxCount = fName == "Priority",
				Count = if fName == "Priority" then urgentCount else nil,
			}
		)
		pill.MouseButton1Click:Connect(function()
			activeFilter = fName
			InboxView.Render(container, StateStore.Get())
		end)
	end

	if activeFilter == "Chronicle" then
		local list = Theme.MakeScrollList(leftBody, UDim2.new(1, 0, 1, -42), UDim2.new(0, 0, 0, 42), 8)
		local chr = state.Chronicle or {}
		if #chr == 0 then
			Theme.MakeLabel(list, "No Chronicle entries yet. Advance time to receive world news.", UDim2.new(1, 0, 0, 48), nil, 14, Theme.TextMuted, false)
		else
			for i, entry in ipairs(chr) do
				local c = Theme.MakeFrame(list, UDim2.new(1, 0, 0, 62), nil, Theme.SlateVellum, 0)
				c.LayoutOrder = i
				Theme.Corner(c, Theme.RadiusCard)
				Theme.Stroke(c, Theme.Border, 1)
				Theme.Padding(c, 8, 6)
				local tone: MedievalKit.ChipTone = if entry.Tag == "Calamity" then "Crimson" elseif entry.Tag == "Rival" then "Gold" else "Slate"
				MedievalKit.RiskChip(c, entry.Tag:upper(), tone, UDim2.new(0, 102, 0, 20), UDim2.new(0, 0, 0, 0), false)
				Theme.MakeLabel(c, "D" .. tostring(entry.Day), UDim2.new(0, 56, 0, 20), UDim2.new(1, -56, 0, 0), 14, Theme.TextMuted, true, Enum.TextXAlignment.Right, Theme.FontMono)
				Theme.MakeLabel(c, entry.Text, UDim2.new(1, 0, 0, 28), UDim2.new(0, 0, 0, 22), 14, Theme.TextPrimary, false)
			end
		end

		local _, _, rightBody = MedievalKit.LedgerPanel(container, "CHRONICLE / WORLD FEED", UDim2.new(0.62, -6, 1, 0), UDim2.new(0.38, 6, 0, 0), { GoldBorder = false })
		Theme.MakeLabel(
			rightBody,
			"Chronicle entries log silently and never pause the Smart Clock.\n\nOnly Priority Writs requiring your seal, Wage Day alerts, Vanguard Checkpoints, completed Scouts/Expeditions, and the Day 120 Calamity Raid halt time progression.",
			UDim2.new(1, 0, 0, 160),
			UDim2.new(0, 0, 0, 12),
			15,
			Theme.TextSecondary,
			false
		)
		return
	end

	local list = Theme.MakeScrollList(leftBody, UDim2.new(1, 0, 1, -42), UDim2.new(0, 0, 0, 42), 8)
	local filtered: { Types.InboxEvent } = {}
	for _, ev in ipairs(state.Inbox) do
		if matchesFilter(ev, activeFilter) then
			table.insert(filtered, ev)
		end
	end

	local activeEvent: Types.InboxEvent? = nil
	if selectedEventId then
		for _, ev in ipairs(filtered) do
			if ev.Id == selectedEventId then
				activeEvent = ev
				break
			end
		end
	end
	if not activeEvent and #filtered > 0 then
		activeEvent = filtered[1]
		selectedEventId = activeEvent.Id
	end

	if #filtered == 0 then
		Theme.MakeLabel(list, "No dispatches match this filter.", UDim2.new(1, 0, 0, 48), nil, 15, Theme.TextMuted, false, Enum.TextXAlignment.Center)
	end

	for idx, ev in ipairs(filtered) do
		local isSelected = (activeEvent and ev.Id == activeEvent.Id)
		local isUrgent = ev.RequiresResponse and not ev.Resolved
		local card = Theme.MakeButton(
			list,
			"",
			UDim2.new(1, 0, 0, 78),
			nil,
			if isSelected then Theme.BgCardHover elseif isUrgent then Color3.fromRGB(54, 28, 26) else Theme.SlateVellum,
			14
		)
		card.LayoutOrder = idx
		Theme.Corner(card, Theme.RadiusCard)
		local st = card:FindFirstChildOfClass("UIStroke")
		if st then
			st.Color = if isUrgent then Theme.WaxCrimson elseif isSelected then Theme.BorderGold else Theme.Border
			st.Thickness = if isUrgent or isSelected then 1.6 else 1
		end

		MedievalKit.RiskChip(card, ev.Category:upper(), categoryTone(ev), UDim2.new(0, 114, 0, 20), UDim2.new(0, 8, 0, 7), false)
		local expSuffix = if ev.ExpiresOnDay and not ev.Resolved then (" • " .. tostring(math.max(0, ev.ExpiresOnDay - state.CurrentDay)) .. "d") else ""
		Theme.MakeLabel(
			card,
			StatCalculator.FormatDate(ev.Day) .. expSuffix,
			UDim2.new(1, -134, 0, 20),
			UDim2.new(0, 126, 0, 7),
			14,
			if isUrgent then sem.Danger else Theme.TextMuted,
			isUrgent,
			Enum.TextXAlignment.Right,
			Theme.FontMono
		)
		local tLbl = Theme.MakeLabel(
			card,
			ev.Title,
			UDim2.new(1, -16, 0, 40),
			UDim2.new(0, 8, 0, 30),
			15,
			if ev.Read then Theme.TextSecondary else Theme.TextPrimary,
			not ev.Read,
			Enum.TextXAlignment.Left,
			Theme.FontDisplay
		)
		tLbl.TextTruncate = Enum.TextTruncate.AtEnd

		card.MouseButton1Click:Connect(function()
			selectedEventId = ev.Id
			if not ev.Read then
				StateStore.Dispatch("MarkInboxRead", { EventId = ev.Id })
			else
				InboxView.Render(container, StateStore.Get())
			end
		end)
	end

	-- Right Pane
	if not activeEvent then
		local _, _, emptyBody = MedievalKit.LedgerPanel(container, "DISPATCH VIEW", UDim2.new(0.62, -6, 1, 0), UDim2.new(0.38, 6, 0, 0), { GoldBorder = false })
		Theme.MakeLabel(emptyBody, "Select a dispatch from the ledger to inspect its seal.", UDim2.new(1, 0, 0, 48), nil, 16, Theme.TextMuted, false, Enum.TextXAlignment.Center, Theme.FontDisplay)
		return
	end

	local isUrgentActive = activeEvent.RequiresResponse and not activeEvent.Resolved
	local useParchment = (activeEvent.Report == nil)

	if useParchment then
		-- High-focus document surface: Warm Aged Parchment (#DFD0B2) + Sepia Ink (#261E18)
		local subText = activeEvent.Category:upper() .. "  •  " .. StatCalculator.FormatDate(activeEvent.Day)
		if activeEvent.ExpiresOnDay and not activeEvent.Resolved then
			subText = subText .. string.format("  •  Expires in %dd", math.max(0, activeEvent.ExpiresOnDay - state.CurrentDay))
		end
		local hasChoices = activeEvent.Choices ~= nil and #(activeEvent.Choices :: any) > 0
		local sealText: string? = if isUrgentActive then "!"
			elseif activeEvent.Resolved and hasChoices then "SEALED"
			elseif not hasChoices then "G"
			else nil
		local isStamped = activeEvent.Resolved and hasChoices

		local _, _, rightBody = MedievalKit.ParchmentCard(
			container,
			activeEvent.Title,
			UDim2.new(0.62, -6, 1, 0),
			UDim2.new(0.38, 6, 0, 0),
			{
				Subtitle = subText,
				HeaderHeight = 48,
				WaxSealText = sealText,
				WaxSealStamped = isStamped,
			}
		)

		local bodyScroll = Theme.MakeScrollList(rightBody, UDim2.new(1, 0, 1, -60), nil, 10)
		local bodyLbl = Theme.MakeLabel(bodyScroll, activeEvent.Body, UDim2.new(1, 0, 0, 0), nil, 16, Theme.InkSepia, false, Enum.TextXAlignment.Left, Theme.FontBody)
		bodyLbl.AutomaticSize = Enum.AutomaticSize.Y
		bodyLbl.TextYAlignment = Enum.TextYAlignment.Top
		bodyLbl.TextStrokeTransparency = 1

		if not hasChoices then
			local footerNote = Theme.MakeLabel(
				bodyScroll,
				string.format("— Recorded in the %s Chronicle  •  %s", state.GuildName, StatCalculator.FormatDate(activeEvent.Day)),
				UDim2.new(1, 0, 0, 26),
				nil,
				14,
				Theme.InkSepiaMuted,
				false,
				Enum.TextXAlignment.Left,
				Theme.FontDisplay
			)
			footerNote.TextStrokeTransparency = 1
		end

		local choiceBar = Theme.MakeFrame(rightBody, UDim2.new(1, 0, 0, 50), UDim2.new(0, 0, 1, -50), Theme.SurfaceParchment, 1)
		if activeEvent.Choices and not activeEvent.Resolved then
			local count = #activeEvent.Choices
			local w = 1 / math.max(1, count)
			for i, ch in ipairs(activeEvent.Choices) do
				local variant: MedievalKit.ButtonVariant = if ch.Style == "Success" then "Verdant"
					elseif ch.Style == "Danger" then "Crimson"
					elseif ch.Style == "Primary" then "Slate"
					else "Parchment"
				local btn = MedievalKit.ForgedButton(choiceBar, ch.Label, UDim2.new(w, -8, 0, 44), UDim2.new((i - 1) * w, 4, 0, 3), { Variant = variant })
				if ch.Hint then
					TooltipController.Bind(btn, ch.Label, ch.Hint, "Dispatch Decree")
				end
				btn.MouseButton1Click:Connect(function()
					StateStore.Dispatch("ResolveInbox", { EventId = activeEvent.Id, ChoiceId = ch.Id })
				end)
			end
		elseif activeEvent.Resolved and activeEvent.Choices then
			MedievalKit.RiskChip(choiceBar, "DECREE SEALED", "Verdant", UDim2.new(0, 168, 0, 28), UDim2.new(0, 0, 0, 10), true)
		end
		return
	end

	-- Expedition Reports stay on high-contrast Dark Slate-Vellum (#2A2521)
	local _, rightHead, rightBody = MedievalKit.LedgerPanel(container, activeEvent.Title, UDim2.new(0.62, -6, 1, 0), UDim2.new(0.38, 6, 0, 0), { GoldBorder = true })
	Theme.MakeLabel(rightHead, StatCalculator.FormatDate(activeEvent.Day), UDim2.new(1, 0, 1, 0), nil, 14, Theme.GoldMuted, true, Enum.TextXAlignment.Right, Theme.FontMono)

	local bodyScroll = Theme.MakeScrollList(rightBody, UDim2.new(1, 0, 1, 0), nil, 10)
	local bodyLabel = Theme.MakeLabel(bodyScroll, activeEvent.Body, UDim2.new(1, 0, 0, 0), nil, 15, Theme.TextSecondary, false, Enum.TextXAlignment.Left, Theme.FontBody)
	bodyLabel.AutomaticSize = Enum.AutomaticSize.Y
	bodyLabel.TextYAlignment = Enum.TextYAlignment.Top

	local rep = activeEvent.Report :: Types.ExpeditionReport
	local rBox = Theme.MakeFrame(bodyScroll, UDim2.new(1, 0, 0, 0), nil, Theme.BgInset, 0.05)
	rBox.AutomaticSize = Enum.AutomaticSize.Y
	Theme.Corner(rBox, Theme.RadiusCard)
	Theme.Stroke(rBox, Theme.BorderGold, 1.2)
	Theme.Padding(rBox, 12)
	local rl = Instance.new("UIListLayout")
	rl.Padding = UDim.new(0, 6)
	rl.Parent = rBox

	Theme.MakeLabel(rBox, "EXPEDITION MATCH RATINGS (1.0 - 10.0)", UDim2.new(1, 0, 0, 22), nil, 14, Theme.GoldBright, true, Enum.TextXAlignment.Left, Theme.FontDisplay)
	for _, info in pairs(rep.PartyRatings) do
		local line = Theme.MakeFrame(rBox, UDim2.new(1, 0, 0, 32), nil, Theme.SlateVellum, 0.1)
		Theme.Corner(line, Theme.RadiusSharp)
		local extra = ""
		if info.LevelUp then extra = extra .. " [LVL UP]" end
		if info.Breakthrough then extra = extra .. " [" .. info.Breakthrough .. "]" end
		Theme.MakeLabel(line, string.format("  %s (%s) • +%d XP%s", info.Name, info.ClassId, info.XpGained, extra), UDim2.new(0.82, 0, 1, 0), nil, 14, if info.Breakthrough then Theme.GoldBright else Theme.TextPrimary, info.Breakthrough ~= nil)
		local rCol = if info.Rating >= 8.0 then sem.Positive elseif info.Rating >= 6.5 then Theme.Gold else sem.Warning
		Theme.MakeLabel(line, string.format("%.1f", info.Rating), UDim2.new(0.16, -8, 1, 0), UDim2.new(0.84, 0, 0, 0), 15, rCol, true, Enum.TextXAlignment.Right, Theme.FontMono)
	end

	if #rep.Injuries > 0 then
		Theme.MakeLabel(rBox, "INJURIES SUSTAINED", UDim2.new(1, 0, 0, 20), nil, 14, sem.Warning, true)
		for _, inj in ipairs(rep.Injuries) do
			Theme.MakeLabel(rBox, string.format("- %s: %s (%dd)", inj.Name, inj.InjuryName, inj.Days), UDim2.new(1, 0, 0, 20), nil, 14, Theme.TextSecondary, false)
		end
	end
	if #rep.Deaths > 0 then
		Theme.MakeLabel(rBox, "FALLEN IN BATTLE: " .. table.concat(rep.Deaths, ", "), UDim2.new(1, 0, 0, 22), nil, 14, sem.Danger, true)
	end
	if #rep.Revivals > 0 then
		Theme.MakeLabel(rBox, "SAVED BY RELIC: " .. table.concat(rep.Revivals, ", "), UDim2.new(1, 0, 0, 22), nil, 14, sem.Positive, true)
	end

	if rep.LogSummary and #rep.LogSummary > 0 then
		local rTabBar = Theme.MakeFrame(bodyScroll, UDim2.new(1, 0, 0, 34), nil, Theme.ChromeIron, 1)
		local dhBtn = MedievalKit.RibbonTab(rTabBar, "Data Hub", reportTab == "DataHub", UDim2.new(0.49, -2, 1, 0), nil, { TextSize = 14 })
		local blBtn = MedievalKit.RibbonTab(rTabBar, string.format("Battle Log (%d)", #rep.LogSummary), reportTab == "BattleLog", UDim2.new(0.49, -2, 1, 0), UDim2.new(0.51, 2, 0, 0), { TextSize = 14 })
		dhBtn.MouseButton1Click:Connect(function()
			reportTab = "DataHub"
			InboxView.Render(container, StateStore.Get(), selectedEventId)
		end)
		blBtn.MouseButton1Click:Connect(function()
			reportTab = "BattleLog"
			InboxView.Render(container, StateStore.Get(), selectedEventId)
		end)
	end

	if reportTab == "BattleLog" and rep.LogSummary and #rep.LogSummary > 0 then
		local logBox = Theme.MakeFrame(bodyScroll, UDim2.new(1, 0, 0, 0), nil, Theme.BgInset, 0.04)
		logBox.AutomaticSize = Enum.AutomaticSize.Y
		Theme.Corner(logBox, Theme.RadiusCard)
		Theme.Stroke(logBox, Theme.Border, 1)
		Theme.Padding(logBox, 10)
		local lLayout = Instance.new("UIListLayout")
		lLayout.SortOrder = Enum.SortOrder.LayoutOrder
		lLayout.Padding = UDim.new(0, 4)
		lLayout.Parent = logBox
		for i, entry in ipairs(rep.LogSummary) do
			local tagCol = if entry.Tag == "BRAVERY" then Theme.Ember
				elseif entry.Tag == "TACTICS" then Theme.SlateBlueText
				elseif entry.Tag == "WISDOM" then Theme.SlateBlueText
				elseif entry.Tag == "COMPOSURE" then Theme.GoldBright
				elseif entry.Tag == "DEATH" or entry.Tag == "DEATHBLOW" or entry.Tag == "INJURY" then sem.Danger
				elseif entry.Tag == "CRIT" or entry.Tag == "LEGENDARY" or entry.Tag == "BREAKTHROUGH" or entry.Tag == "LOOT" then Theme.GoldBright
				elseif entry.Tag == "HEAL" then sem.Positive
				else Theme.TextSecondary
			local lbl = Theme.MakeLabel(logBox, string.format("[%s] %s", entry.Tag, entry.Text), UDim2.new(1, 0, 0, 0), nil, 14, tagCol, false, Enum.TextXAlignment.Left, Theme.FontMono)
			lbl.AutomaticSize = Enum.AutomaticSize.Y
			lbl.TextWrapped = true
			lbl.LayoutOrder = i
		end
	elseif rep.Analytics then
		local analytics = rep.Analytics
		local hub = Theme.MakeFrame(bodyScroll, UDim2.new(1, 0, 0, 0), nil, Theme.BgInset, 0.05)
		hub.AutomaticSize = Enum.AutomaticSize.Y
		Theme.Corner(hub, Theme.RadiusCard)
		Theme.Stroke(hub, Theme.Border, 1)
		Theme.Padding(hub, 12)
		local hubLayout = Instance.new("UIListLayout")
		hubLayout.Padding = UDim.new(0, 8)
		hubLayout.Parent = hub

		Theme.MakeLabel(hub, "POST-EXPEDITION DATA HUB", UDim2.new(1, 0, 0, 22), nil, 14, Theme.GoldBright, true, Enum.TextXAlignment.Left, Theme.FontDisplay)
		local verdictLbl = Theme.MakeLabel(hub, "TACTICAL VERDICT: " .. analytics.TacticalVerdict, UDim2.new(1, 0, 0, 0), nil, 14, Theme.TextPrimary, false)
		verdictLbl.AutomaticSize = Enum.AutomaticSize.Y
		verdictLbl.TextWrapped = true

		local function kpiChip(parent: Instance, label: string, value: string, pos: UDim2)
			local chip = Theme.MakeFrame(parent, UDim2.new(0.245, -4, 0, 58), pos, Theme.SlateVellum, 0)
			Theme.Corner(chip, Theme.RadiusSharp)
			Theme.Stroke(chip, Theme.Border, 1)
			Theme.Padding(chip, 6, 4)
			Theme.MakeLabel(chip, label, UDim2.new(1, 0, 0, 18), nil, 14, Theme.TextMuted, false)
			Theme.MakeLabel(chip, value, UDim2.new(1, 0, 0, 22), UDim2.new(0, 0, 0, 20), 15, Theme.TextPrimary, true, Enum.TextXAlignment.Left, Theme.FontMono)
		end

		local r1 = Theme.MakeFrame(hub, UDim2.new(1, 0, 0, 58), nil, Theme.BgInset, 1)
		kpiChip(r1, "ROUNDS", tostring(analytics.TotalRounds), UDim2.new(0, 0, 0, 0))
		kpiChip(r1, "ROOMS", analytics.RoomsCleared .. "/" .. analytics.TotalRooms, UDim2.new(0.255, 0, 0, 0))
		kpiChip(r1, "DAMAGE", tostring(analytics.TotalDamageDealt), UDim2.new(0.51, 0, 0, 0))
		kpiChip(r1, "MITIGATED", tostring(analytics.TotalDamageMitigated), UDim2.new(0.765, 0, 0, 0))

		local r2 = Theme.MakeFrame(hub, UDim2.new(1, 0, 0, 58), nil, Theme.BgInset, 1)
		local totalHeal = analytics.TotalEffectiveHealing + analytics.TotalOverhealing
		local ovrPct = if totalHeal > 0 then math.floor(analytics.TotalOverhealing / totalHeal * 100) else 0
		kpiChip(r2, "EFF. HEAL", analytics.TotalEffectiveHealing .. " (" .. ovrPct .. "%)", UDim2.new(0, 0, 0, 0))
		kpiChip(r2, "SKILLS", tostring(analytics.TotalSkillsCast), UDim2.new(0.255, 0, 0, 0))
		kpiChip(r2, "INTERRUPT", tostring(analytics.InterruptsLanded), UDim2.new(0.51, 0, 0, 0))
		kpiChip(r2, "HAZARDS", tostring(analytics.HazardDamageTaken), UDim2.new(0.765, 0, 0, 0))
	end
end

return InboxView

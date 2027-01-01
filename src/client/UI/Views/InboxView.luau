--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Types = require(ReplicatedStorage.Shared.Types)
local StatCalculator = require(ReplicatedStorage.Shared.Util.StatCalculator)

local StateStore = require(script.Parent.Parent.Parent.Controllers.StateStore)
local Theme = require(script.Parent.Parent.Theme)
local TooltipController = require(script.Parent.Parent.Components.TooltipController)

local InboxView = {}

type InboxFilter = "Priority" | "Reports" | "Chronicle"

local selectedEventId: string? = nil
local activeFilter: InboxFilter = "Priority"
local reportTab: "DataHub" | "BattleLog" = "DataHub"

local function matchesFilter(ev: Types.InboxEvent, filter: InboxFilter): boolean
	if filter == "Priority" then
		return (ev.RequiresResponse and not ev.Resolved) or ev.Category == "Calamity" or ev.Category == "System" or ev.Category == "Transfer" or ev.Category == "Poach" or ev.Category == "Morale" or ev.Category == "Retirement" or ev.Category == "Finance"
	elseif filter == "Reports" then
		return ev.Report ~= nil or ev.Category == "Expedition" or ev.Category == "Milestone"
	end
	return false
end

function InboxView.Render(container: Frame, state: Types.ClientStateSnapshot, preselectEventId: string?)
	Theme.ClearChildren(container)
	local sem = Theme.GetSemantic()
	if preselectEventId then
		selectedEventId = preselectEventId
		activeFilter = "Priority"
	end

	local left = Theme.MakeOrnatePanel(container, UDim2.new(0.38, -6, 1, 0), nil, Theme.BgPanel, 0.04, false)
	Theme.Padding(left, 12)
	Theme.MakeHeaderBanner(left, "Herald's Dispatches", tostring(#state.Inbox) .. " writs • " .. tostring(#(state.Chronicle or {})) .. " chronicle")

	-- Filter Pills (Priority / Reports / Chronicle)
	local filterRow = Theme.MakeFrame(left, UDim2.new(1, 0, 0, 38), UDim2.new(0, 0, 0, 50), Theme.BgPanel, 1)
	local filters: { InboxFilter } = { "Priority", "Reports", "Chronicle" }
	for i, fName in ipairs(filters) do
		local isSel = (activeFilter == fName)
		local pill = Theme.MakeButton(
			filterRow,
			fName,
			UDim2.new(0.32, -4, 0, 36),
			UDim2.new((i - 1) * 0.34, 0, 0, 0),
			if isSel then sem.BtnGold else Theme.BgCard,
			14
		)
		pill.MouseButton1Click:Connect(function()
			activeFilter = fName
			InboxView.Render(container, StateStore.Get())
		end)
	end

	if activeFilter == "Chronicle" then
		local list = Theme.MakeScrollList(left, UDim2.new(1, 0, 1, -96), UDim2.new(0, 0, 0, 96), 8)
		local chr = state.Chronicle or {}
		if #chr == 0 then
			Theme.MakeLabel(list, "No Chronicle entries yet. Advance time to receive world news.", UDim2.new(1, 0, 0, 48), nil, 14, Theme.TextMuted, false)
		else
			for i, entry in ipairs(chr) do
				local c = Theme.MakeFrame(list, UDim2.new(1, 0, 0, 56), nil, Theme.BgCard, 0)
				c.LayoutOrder = i
				Theme.Corner(c, 5)
				Theme.Stroke(c, Theme.Border, 1)
				Theme.Padding(c, 10, 6)
				local tCol = if entry.Tag == "Calamity" then sem.Danger elseif entry.Tag == "Rival" then Theme.Gold else sem.Info
				Theme.MakeLabel(c, string.format("[%s • D%d]", entry.Tag:upper(), entry.Day), UDim2.new(1, 0, 0, 18), nil, 12, tCol, true, Enum.TextXAlignment.Left, Theme.FontMono)
				Theme.MakeLabel(c, entry.Text, UDim2.new(1, 0, 0, 28), UDim2.new(0, 0, 0, 18), 13, Theme.TextPrimary, false)
			end
		end
		local right = Theme.MakeOrnatePanel(container, UDim2.new(0.62, -6, 1, 0), UDim2.new(0.38, 6, 0, 0), Theme.BgPanel, 0.04, false)
		Theme.Padding(right, 16)
		Theme.MakeHeaderBanner(right, "Chronicle / World Feed", "Non-blocking rumors, rival guild moves, and guild history.")
		Theme.MakeLabel(
			right,
			"Chronicle entries never pause the Smart Clock.\n\nOnly Priority Writs requiring your seal, Wage Day alerts, Vanguard Checkpoints, completed Scouts/Expeditions, and Day 120 Calamity Raid will halt time progression.",
			UDim2.new(1, 0, 0, 140),
			UDim2.new(0, 0, 0, 60),
			15,
			Theme.TextSecondary,
			false
		)
		return
	end

	local list = Theme.MakeScrollList(left, UDim2.new(1, 0, 1, -96), UDim2.new(0, 0, 0, 96), 8)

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
		Theme.MakeLabel(list, "No dispatches match this filter.", UDim2.new(1, 0, 0, 48), nil, 15, Theme.TextMuted, false, Enum.TextXAlignment.Center, Theme.FontBody)
	end

	for idx, ev in ipairs(filtered) do
		local isSelected = (activeEvent and ev.Id == activeEvent.Id)
		local isUrgent = ev.RequiresResponse and not ev.Resolved
		local card = Theme.MakeButton(
			list,
			"",
			UDim2.new(1, 0, 0, 76),
			nil,
			if isSelected then Theme.BgCardHover elseif isUrgent then Color3.fromRGB(48, 28, 26) else Theme.BgCard,
			14
		)
		card.LayoutOrder = idx
		local existingStroke = card:FindFirstChildOfClass("UIStroke")
		if existingStroke then
			existingStroke.Color = if isUrgent then sem.Danger elseif isSelected then Theme.BorderGold else Theme.Border
			existingStroke.Thickness = if isUrgent or isSelected then 1.8 else 1
		end

		local badgeColor = if isUrgent then sem.Danger
			elseif ev.Category == "Milestone" then sem.Gold
			elseif ev.Category == "Expedition" then sem.Info
			elseif ev.Category == "Finance" then sem.Positive
			else Theme.GoldMuted

		if isUrgent or not ev.Read then
			local seal = Theme.MakeFrame(card, UDim2.new(0, 9, 0, 9), UDim2.new(0, 10, 0, 13), if isUrgent then sem.Danger else sem.Gold, 0)
			Theme.Corner(seal, 5)
		end

		Theme.MakeLabel(
			card,
			string.format("%s  •  %s", ev.Category:upper(), StatCalculator.FormatDate(ev.Day)),
			UDim2.new(1, -34, 0, 18),
			UDim2.new(0, if isUrgent or not ev.Read then 26 else 10, 0, 8),
			14,
			badgeColor,
			true,
			Enum.TextXAlignment.Left,
			Theme.FontMono
		)
		Theme.MakeLabel(
			card,
			ev.Title,
			UDim2.new(1, -20, 0, 40),
			UDim2.new(0, 10, 0, 28),
			15,
			if ev.Read then Theme.TextSecondary else Theme.TextPrimary,
			not ev.Read,
			Enum.TextXAlignment.Left,
			Theme.FontDisplay
		)

		card.MouseButton1Click:Connect(function()
			selectedEventId = ev.Id
			if not ev.Read then
				StateStore.Dispatch("MarkInboxRead", { EventId = ev.Id })
			else
				InboxView.Render(container, StateStore.Get())
			end
		end)
	end

	-- Right Pane: Parchment Missive & Decree
	local right = Theme.MakeOrnatePanel(container, UDim2.new(0.62, -6, 1, 0), UDim2.new(0.38, 6, 0, 0), Theme.BgParchment, 0.03, true)
	Theme.Padding(right, 18)

	if not activeEvent then
		Theme.MakeLabel(right, "Select a dispatch from the ledger to inspect its seal.", UDim2.new(1, 0, 0, 48), nil, 16, Theme.TextMuted, false, Enum.TextXAlignment.Center, Theme.FontDisplay)
		return
	end

	local isUrgentActive = activeEvent.RequiresResponse and not activeEvent.Resolved
	local catColor = if isUrgentActive then sem.Danger
		elseif activeEvent.Category == "Milestone" then sem.Gold
		elseif activeEvent.Category == "Expedition" then sem.Info
		elseif activeEvent.Category == "Finance" then sem.Positive
		else Theme.GoldMuted

	Theme.MakeHeraldicBadge(right, activeEvent.Category:upper(), catColor, UDim2.new(0, 0, 0, 0), UDim2.new(0, 128, 0, 26), if isUrgentActive then "Triangle" else "Diamond")
	Theme.MakeLabel(
		right,
		StatCalculator.FormatDate(activeEvent.Day),
		UDim2.new(0.4, 0, 0, 26),
		UDim2.new(0.6, 0, 0, 0),
		14,
		Theme.GoldMuted,
		true,
		Enum.TextXAlignment.Right,
		Theme.FontMono
	)
	Theme.MakeLabel(
		right,
		activeEvent.Title,
		UDim2.new(1, 0, 0, 36),
		UDim2.new(0, 0, 0, 30),
		22,
		Theme.TextPrimary,
		true,
		Enum.TextXAlignment.Left,
		Theme.FontDisplay
	)
	Theme.MakeDivider(right, UDim2.new(0, 0, 0, 68), true)

	local bodyScroll = Theme.MakeScrollList(right, UDim2.new(1, 0, 1, -148), UDim2.new(0, 0, 0, 82), 10)
	local bodyLabel = Theme.MakeLabel(bodyScroll, activeEvent.Body, UDim2.new(1, 0, 0, 0), nil, 16, Theme.TextSecondary, false, Enum.TextXAlignment.Left, Theme.FontBody)
	bodyLabel.AutomaticSize = Enum.AutomaticSize.Y
	bodyLabel.TextYAlignment = Enum.TextYAlignment.Top

	-- Expedition Match Rating Table
	if activeEvent.Report then
		local rep = activeEvent.Report
		local rBox = Theme.MakeFrame(bodyScroll, UDim2.new(1, 0, 0, 0), nil, Theme.BgInset, 0.06)
		rBox.AutomaticSize = Enum.AutomaticSize.Y
		Theme.Corner(rBox, 6)
		Theme.Stroke(rBox, Theme.BorderGold, 1.2)
		Theme.Padding(rBox, 12)
		local rl = Instance.new("UIListLayout")
		rl.Padding = UDim.new(0, 6)
		rl.Parent = rBox

		Theme.MakeLabel(rBox, "EXPEDITION MATCH RATINGS (1.0 – 10.0)", UDim2.new(1, 0, 0, 22), nil, 14, sem.Gold, true, Enum.TextXAlignment.Left, Theme.FontDisplay)
		for _, info in pairs(rep.PartyRatings) do
			local line = Theme.MakeFrame(rBox, UDim2.new(1, 0, 0, 32), nil, Theme.BgCard, 0.15)
			Theme.Corner(line, 4)
			local extra = ""
			if info.LevelUp then extra = extra .. "  [LVL UP]" end
			if info.Breakthrough then extra = extra .. "  [LEGENDARY: " .. info.Breakthrough .. "]" end
			Theme.MakeLabel(
				line,
				string.format("  %s (%s)  •  +%d XP%s", info.Name, info.ClassId, info.XpGained, extra),
				UDim2.new(0.82, 0, 1, 0),
				nil,
				14,
				if info.Breakthrough then sem.Gold else Theme.TextPrimary,
				info.Breakthrough ~= nil
			)
			local rCol = if info.Rating >= 8.0 then sem.Positive elseif info.Rating >= 6.5 then sem.Gold else sem.Warning
			Theme.MakeLabel(
				line,
				string.format("%.1f", info.Rating),
				UDim2.new(0.16, -8, 1, 0),
				UDim2.new(0.84, 0, 0, 0),
				15,
				rCol,
				true,
				Enum.TextXAlignment.Right,
				Theme.FontMono
			)
		end

		if #rep.Injuries > 0 then
			Theme.MakeLabel(rBox, "INJURIES SUSTAINED", UDim2.new(1, 0, 0, 20), nil, 14, sem.Warning, true)
			for _, inj in ipairs(rep.Injuries) do
				Theme.MakeLabel(rBox, string.format("• %s — %s (%d days)", inj.Name, inj.InjuryName, inj.Days), UDim2.new(1, 0, 0, 20), nil, 14, Theme.TextSecondary, false)
			end
		end
		if #rep.Deaths > 0 then
			Theme.MakeLabel(rBox, "FALLEN IN BATTLE: " .. table.concat(rep.Deaths, ", "), UDim2.new(1, 0, 0, 22), nil, 14, sem.Danger, true)
		end
		if #rep.Revivals > 0 then
			Theme.MakeLabel(rBox, "SAVED BY RELIC: " .. table.concat(rep.Revivals, ", "), UDim2.new(1, 0, 0, 22), nil, 14, sem.Positive, true)
		end

		if rep.LogSummary and #rep.LogSummary > 0 then
			local rTabBar = Theme.MakeFrame(bodyScroll, UDim2.new(1, 0, 0, 34), nil, Theme.BgPanel, 1)
			local dhBtn = Theme.MakeButton(rTabBar, "DATA HUB", UDim2.new(0.49, -2, 1, 0), nil, if reportTab == "DataHub" then sem.BtnInfo else Theme.BgCard, 13)
			local blBtn = Theme.MakeButton(rTabBar, string.format("BATTLE LOG (%d)", #rep.LogSummary), UDim2.new(0.49, -2, 1, 0), UDim2.new(0.51, 2, 0, 0), if reportTab == "BattleLog" then sem.BtnGold else Theme.BgCard, 13)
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
			Theme.Corner(logBox, 6)
			Theme.Stroke(logBox, Theme.BorderGold, 1)
			Theme.Padding(logBox, 10)
			local lLayout = Instance.new("UIListLayout")
			lLayout.SortOrder = Enum.SortOrder.LayoutOrder
			lLayout.Padding = UDim.new(0, 4)
			lLayout.Parent = logBox
			for i, entry in ipairs(rep.LogSummary) do
				local tagCol = if entry.Tag == "BRAVERY" then Theme.Ember
					elseif entry.Tag == "TACTICS" then Theme.ArcaneBright
					elseif entry.Tag == "WISDOM" then Theme.Frost
					elseif entry.Tag == "DEATH" or entry.Tag == "DEATHBLOW" or entry.Tag == "INJURY" then sem.Danger
					elseif entry.Tag == "CRIT" or entry.Tag == "LEGENDARY" or entry.Tag == "BREAKTHROUGH" or entry.Tag == "LOOT" then Theme.GoldBright
					elseif entry.Tag == "HEAL" then sem.Positive
					else Theme.TextSecondary
				local lbl = Theme.MakeLabel(logBox, string.format("[%s] %s", entry.Tag, entry.Text), UDim2.new(1, 0, 0, 0), nil, 13, tagCol, entry.Tag == "BRAVERY" or entry.Tag == "TACTICS" or entry.Tag == "WISDOM" or entry.Tag == "DEATH" or entry.Tag == "DEATHBLOW", Enum.TextXAlignment.Left, Theme.FontMono)
				lbl.AutomaticSize = Enum.AutomaticSize.Y
				lbl.TextWrapped = true
				lbl.LayoutOrder = i
			end
		elseif rep.Analytics then
			local analytics = rep.Analytics

			local hub = Theme.MakeFrame(bodyScroll, UDim2.new(1, 0, 0, 0), nil, Theme.BgInset, 0.06)
			hub.AutomaticSize = Enum.AutomaticSize.Y
			Theme.Corner(hub, 6)
			Theme.Stroke(hub, Theme.BorderGold, 1.2)
			Theme.Padding(hub, 12)
			local hubLayout = Instance.new("UIListLayout")
			hubLayout.Padding = UDim.new(0, 8)
			hubLayout.Parent = hub

			Theme.MakeLabel(hub, "POST-EXPEDITION DATA HUB", UDim2.new(1, 0, 0, 22), nil, 14, sem.Gold, true, Enum.TextXAlignment.Left, Theme.FontDisplay)
			Theme.MakeDivider(hub, nil, false)

			local verdictBox = Theme.MakeFrame(hub, UDim2.new(1, 0, 0, 0), nil, Theme.BgCard, 0.1)
			verdictBox.AutomaticSize = Enum.AutomaticSize.Y
			Theme.Corner(verdictBox, 5)
			Theme.Stroke(verdictBox, Theme.BorderGold, 1)
			Theme.Padding(verdictBox, 10)
			local vl = Instance.new("UIListLayout")
			vl.Padding = UDim.new(0, 4)
			vl.Parent = verdictBox
			local verdictLbl = Theme.MakeLabel(
				verdictBox,
				"TACTICAL VERDICT: " .. analytics.TacticalVerdict,
				UDim2.new(1, 0, 0, 0),
				nil,
				14,
				Theme.TextPrimary,
				false,
				Enum.TextXAlignment.Left,
				Theme.FontBody
			)
			verdictLbl.AutomaticSize = Enum.AutomaticSize.Y
			verdictLbl.TextWrapped = true

			local function kpiChip(parent, label, value, pos)
				local chip = Theme.MakeFrame(parent, UDim2.new(0.245, -6, 0, 70), pos, Theme.BgCard, 0.1)
				Theme.Corner(chip, 5)
				Theme.Stroke(chip, Theme.Border, 1)
				Theme.MakeLabel(chip, label, UDim2.new(1, -8, 0, 16), UDim2.new(0, 4, 0, 6), 13, Theme.TextMuted, false, Enum.TextXAlignment.Left, Theme.FontUI)
				Theme.MakeLabel(chip, value, UDim2.new(1, -8, 0, 22), UDim2.new(0, 4, 0, 24), 16, Theme.TextPrimary, false, Enum.TextXAlignment.Left, Theme.FontMono)
				return chip
			end

			local totalHeal = analytics.TotalEffectiveHealing + analytics.TotalOverhealing
			local ovrPct = totalHeal > 0 and math.floor(analytics.TotalOverhealing / totalHeal * 100) or 0

			local row1 = Theme.MakeFrame(hub, UDim2.new(1, 0, 0, 70), nil, nil, 0)
			row1.BackgroundTransparency = 1
			kpiChip(row1, "ROUNDS", tostring(analytics.TotalRounds), UDim2.new(0, 0, 0, 0))
			kpiChip(row1, "ROOMS", analytics.RoomsCleared .. "/" .. analytics.TotalRooms, UDim2.new(0.255, 0, 0, 0))
			kpiChip(row1, "DAMAGE", tostring(analytics.TotalDamageDealt), UDim2.new(0.51, 0, 0, 0))
			kpiChip(row1, "MITIGATED", tostring(analytics.TotalDamageMitigated), UDim2.new(0.765, 0, 0, 0))

			local row2 = Theme.MakeFrame(hub, UDim2.new(1, 0, 0, 70), nil, nil, 0)
			row2.BackgroundTransparency = 1
			kpiChip(row2, "EFF. HEAL", analytics.TotalEffectiveHealing .. " (" .. ovrPct .. "% Ovr)", UDim2.new(0, 0, 0, 0))
			kpiChip(row2, "SKILLS", tostring(analytics.TotalSkillsCast), UDim2.new(0.255, 0, 0, 0))
			kpiChip(row2, "INTERRUPTS", tostring(analytics.InterruptsLanded), UDim2.new(0.51, 0, 0, 0))
			kpiChip(row2, "HAZARD DMG", tostring(analytics.HazardDamageTaken), UDim2.new(0.765, 0, 0, 0))

			local unitList: { Types.UnitCombatAnalytics } = {}
			for _, u in pairs(analytics.UnitAnalytics) do
				table.insert(unitList, u)
			end
			table.sort(unitList, function(a, b)
				return a.Rating > b.Rating
			end)

			local tableCard = Theme.MakeFrame(hub, UDim2.new(1, 0, 0, 0), nil, Theme.BgCard, 0.1)
			tableCard.AutomaticSize = Enum.AutomaticSize.Y
			Theme.Corner(tableCard, 5)
			Theme.Stroke(tableCard, Theme.BorderGold, 1)
			Theme.Padding(tableCard, 10)
			local tl = Instance.new("UIListLayout")
			tl.Padding = UDim.new(0, 6)
			tl.Parent = tableCard

			Theme.MakeLabel(tableCard, "PER-ADVENTURER BREAKDOWN", UDim2.new(1, 0, 0, 20), nil, 13, sem.Gold, true, Enum.TextXAlignment.Left, Theme.FontDisplay)

			local head = Theme.MakeFrame(tableCard, UDim2.new(1, 0, 0, 20), nil, Theme.BgInset, 0.15)
			Theme.Corner(head, 4)
			local headers = { "ADVENTURER / ROLE", "DMG", "MIT", "HEAL", "SKL", "INT", "RTG" }
			local colX = { 0, 0.38, 0.47, 0.56, 0.66, 0.74, 0.83 }
			local colW = { 0.36, 0.08, 0.08, 0.09, 0.07, 0.08, 0.17 }
			for i, hText in ipairs(headers) do
				Theme.MakeLabel(
					head,
					hText,
					UDim2.new(colW[i], -8, 0, 14),
					UDim2.new(colX[i], 4, 0, 0),
					12,
					Theme.TextMuted,
					true,
					Enum.TextXAlignment.Left,
					Theme.FontMono
				)
			end

			for _, u in ipairs(unitList) do
				local row = Theme.MakeFrame(tableCard, UDim2.new(1, 0, 0, 44), nil, nil, 0)
				row.BackgroundTransparency = 1
				local nameLbl = Theme.MakeLabel(
					row,
					u.Name,
					UDim2.new(colW[1], -8, 0, 16),
					UDim2.new(colX[1], 4, 0, 1),
					14,
					Theme.TextPrimary,
					false,
					Enum.TextXAlignment.Left,
					Theme.FontDisplay
				)
				nameLbl.TextWrapped = false
				Theme.MakeLabel(
					row,
					"(" .. u.RoleName .. ")",
					UDim2.new(colW[1], -8, 0, 14),
					UDim2.new(colX[1], 4, 0, 17),
					12,
					Theme.TextMuted,
					false,
					Enum.TextXAlignment.Left,
					Theme.FontMono
				)
				if u.CauseOfDown then
					Theme.MakeLabel(
						row,
						"DOWN: " .. u.CauseOfDown,
						UDim2.new(colW[1], -8, 0, 14),
						UDim2.new(colX[1], 4, 0, 30),
						12,
						sem.Danger,
						false,
						Enum.TextXAlignment.Left,
						Theme.FontMono
					)
				end
				local rCol = if u.Rating >= 8.0 then sem.Positive elseif u.Rating >= 6.5 then sem.Gold else sem.Warning
				Theme.MakeLabel(row, tostring(u.DamageDealt), UDim2.new(colW[2], -8, 0, 16), UDim2.new(colX[2], 4, 0, 14), 15, Theme.TextPrimary, false, Enum.TextXAlignment.Left, Theme.FontMono)
				Theme.MakeLabel(row, tostring(u.DamageMitigated), UDim2.new(colW[3], -8, 0, 16), UDim2.new(colX[3], 4, 0, 14), 15, Theme.TextPrimary, false, Enum.TextXAlignment.Left, Theme.FontMono)
				Theme.MakeLabel(row, tostring(u.EffectiveHealing) .. "/" .. tostring(u.Overhealing), UDim2.new(colW[4], -8, 0, 16), UDim2.new(colX[4], 4, 0, 14), 15, Theme.TextPrimary, false, Enum.TextXAlignment.Left, Theme.FontMono)
				Theme.MakeLabel(row, tostring(u.SkillsCast), UDim2.new(colW[5], -8, 0, 16), UDim2.new(colX[5], 4, 0, 14), 15, Theme.TextPrimary, false, Enum.TextXAlignment.Left, Theme.FontMono)
				Theme.MakeLabel(row, tostring(u.Interrupts), UDim2.new(colW[6], -8, 0, 16), UDim2.new(colX[6], 4, 0, 14), 15, Theme.TextPrimary, false, Enum.TextXAlignment.Left, Theme.FontMono)
				Theme.MakeLabel(row, string.format("%.1f", u.Rating), UDim2.new(colW[7], -8, 0, 16), UDim2.new(colX[7], 4, 0, 14), 15, rCol, true, Enum.TextXAlignment.Left, Theme.FontMono)
			end
		end
	end

	-- Decision Bar (44px+ buttons with delayed hint tooltips)
	local choiceBar = Theme.MakeFrame(right, UDim2.new(1, 0, 0, 52), UDim2.new(0, 0, 1, -52), Theme.BgPanel, 1)
	if activeEvent.Choices and not activeEvent.Resolved then
		local count = #activeEvent.Choices
		local widthFrac = 1 / math.max(1, count)
		for i, ch in ipairs(activeEvent.Choices) do
			local btnColor = if ch.Style == "Success" then sem.BtnPositive
				elseif ch.Style == "Danger" then sem.BtnDanger
				elseif ch.Style == "Primary" then sem.BtnInfo
				else Theme.BtnNeutral
			local btn = Theme.MakeButton(
				choiceBar,
				ch.Label,
				UDim2.new(widthFrac, -8, 0, 44),
				UDim2.new((i - 1) * widthFrac, 4, 0, 4),
				btnColor,
				14
			)
			if ch.Hint then
				TooltipController.Bind(btn, ch.Label, ch.Hint, "Dispatch Decree")
			end
			btn.MouseButton1Click:Connect(function()
				StateStore.Dispatch("ResolveInbox", { EventId = activeEvent.Id, ChoiceId = ch.Id })
			end)
		end
	elseif activeEvent.Resolved and activeEvent.Choices then
		Theme.MakeHeraldicBadge(choiceBar, "DECREE SEALED", sem.Positive, UDim2.new(0, 0, 0, 10), UDim2.new(0, 162, 0, 30), "Circle")
	end
end

return InboxView

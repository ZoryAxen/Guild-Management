--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Types = require(ReplicatedStorage.Shared.Types)
local ClassesConfig = require(ReplicatedStorage.Shared.Config.ClassesConfig)
local StatCalculator = require(ReplicatedStorage.Shared.Util.StatCalculator)

local StateStore = require(script.Parent.Parent.Parent.Controllers.StateStore)
local SettingsStore = require(script.Parent.Parent.Parent.Controllers.SettingsStore)
local InputPromptService = require(script.Parent.Parent.Parent.Controllers.InputPromptService)
local Theme = require(script.Parent.Parent.Theme)

local LiveExpeditionModal = {}

local lastLogCount = 0
local selectedEnemyId: string? = nil
local selectedAllyId: string? = nil
local activeResultTab: "DataHub" | "BattleLog" = "DataHub"

local function tagColor(tag: string, sem: any): Color3
	if tag == "BRAVERY" then return Theme.Ember end
	if tag == "TACTICS" then return Theme.ArcaneBright end
	if tag == "WISDOM" then return Theme.Frost end
	if tag == "COMPOSURE" then return Theme.AccentPurple end
	if tag == "DEATH" or tag == "DEATHBLOW" or tag == "INJURY" then return sem.Danger end
	if tag == "CRIT" or tag == "LEGENDARY" or tag == "BREAKTHROUGH" or tag == "LOOT" then return Theme.GoldBright end
	if tag == "HEAL" then return sem.Positive end
	if tag == "BOSS" or tag == "INTERRUPT" then return Theme.AccentRed end
	if tag == "SYSTEM" then return Theme.Gold end
	return Theme.TextSecondary
end

function LiveExpeditionModal.Mount(parent: Instance, onVisibilityChanged: (boolean) -> ()): (Types.LiveExpeditionTickPayload) -> ()
	local overlay = Theme.MakeFrame(parent, UDim2.new(1, 0, 1, 0), nil, Color3.fromRGB(6, 5, 4), 0.14)
	overlay.Name = "LiveExpeditionModal"
	overlay.ZIndex = 50
	overlay.Visible = false
	overlay.Active = true

	local panel = Theme.MakeOrnatePanel(
		overlay,
		UDim2.new(0.95, 0, 0.92, 0),
		UDim2.new(0.5, 0, 0.5, 0),
		Theme.BgDark,
		0.01,
		true
	)
	panel.AnchorPoint = Vector2.new(0.5, 0.5)
	panel.ZIndex = 51
	Theme.Padding(panel, 14)

	local maxConstraint = Instance.new("UISizeConstraint")
	maxConstraint.MaxSize = Vector2.new(1460, 880)
	maxConstraint.Parent = panel

	local fxLayer = Theme.MakeFrame(overlay, UDim2.new(1, 0, 1, 0), nil, Theme.BgVoid, 1)
	fxLayer.Name = "CombatFXLayer"
	fxLayer.ZIndex = 65
	fxLayer.Active = false

	local function spawnPopup(text: string, color: Color3, big: boolean, xFrac: number, yFrac: number?)
		local lbl = Instance.new("TextLabel")
		lbl.AnchorPoint = Vector2.new(0.5, 0.5)
		lbl.Position = UDim2.new(xFrac, math.random(-18, 18), yFrac or 0.36, math.random(-12, 12))
		lbl.Size = UDim2.new(0, 260, 0, 32)
		lbl.BackgroundTransparency = 1
		lbl.Text = text
		lbl.Font = Theme.FontDisplay
		lbl.TextSize = if big then 22 else 16
		lbl.TextColor3 = color
		lbl.TextStrokeColor3 = Theme.TextOutline
		lbl.TextStrokeTransparency = 0.25
		lbl.ZIndex = 66
		lbl.Parent = fxLayer

		if SettingsStore.Get().ReduceMotion then
			task.delay(0.75, function() lbl:Destroy() end)
			return
		end
		local ti = TweenInfo.new(0.95, Enum.EasingStyle.Quint, Enum.EasingDirection.Out)
		local tween = TweenService:Create(lbl, ti, {
			Position = UDim2.new(lbl.Position.X.Scale, lbl.Position.X.Offset, lbl.Position.Y.Scale - 0.08, lbl.Position.Y.Offset),
			TextTransparency = 1,
			TextStrokeTransparency = 1,
		})
		tween:Play()
		tween.Completed:Connect(function() lbl:Destroy() end)
	end

	local function setVisible(vis: boolean)
		overlay.Visible = vis
		if not vis then
			lastLogCount = 0
			selectedEnemyId = nil
			selectedAllyId = nil
		end
		onVisibilityChanged(vis)
	end

	local function pulseCardLunge(card: GuiObject, deltaX: number)
		if SettingsStore.Get().ReduceMotion then return end
		local base = card.Position
		local lunge = TweenService:Create(card, TweenInfo.new(0.09, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
			Position = UDim2.new(base.X.Scale, base.X.Offset + deltaX, base.Y.Scale, base.Y.Offset),
		})
		lunge:Play()
		lunge.Completed:Connect(function()
			TweenService:Create(card, TweenInfo.new(0.14, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
				Position = base,
			}):Play()
		end)
	end

	local function renderHeroCard(
		parentFrame: Instance,
		u: Types.LiveUnitState,
		isActiveHero: boolean,
		isSelectedAlly: boolean,
		isHitTarget: boolean,
		isAttacker: boolean,
		cardW: number,
		order: number
	)
		local sem = Theme.GetSemantic()
		local cDef = ClassesConfig[u.ClassId]
		local accent = if cDef then cDef.AccentColor else Theme.Gold
		local pct = if u.MaxHp > 0 then u.Hp / u.MaxHp else 0
		local resMax = u.MaxResource or 100
		local resPct = if resMax > 0 then (u.Resource or 0) / resMax else 0

		local bg = if u.Dead then Color3.fromRGB(32, 18, 18)
			elseif u.Incapacitated then Color3.fromRGB(40, 26, 22)
			elseif isActiveHero then Color3.fromRGB(46, 38, 24)
			else Theme.BgCard
		local strokeCol = if isActiveHero then Theme.GoldBright
			elseif isHitTarget then sem.Danger
			elseif isSelectedAlly then Theme.ArcaneBright
			elseif u.Dead then sem.Danger
			else Theme.Border

		local card = Theme.MakeButton(parentFrame, "", UDim2.new(1, 0, 0, cardW), nil, bg, 12)
		card.LayoutOrder = order
		local st = card:FindFirstChildOfClass("UIStroke")
		if st then
			st.Color = strokeCol
			st.Thickness = if isActiveHero or isHitTarget or isSelectedAlly then 2.2 else 1.1
		end
		if u.Alive then
			card.MouseButton1Click:Connect(function()
				selectedAllyId = u.Id
			end)
		end

		Theme.MakeClassCrest(card, u.ClassId, accent, 32, UDim2.new(0, 8, 0.5, -16))
		Theme.MakeLabel(card, u.Name, UDim2.new(1, -112, 0, 18), UDim2.new(0, 46, 0, 5), 14, if u.Alive then Theme.TextPrimary else Theme.TextMuted, true)

		local stateTag = if u.Dead then "FALLEN"
			elseif u.Incapacitated then "INCAP"
			elseif (u.Shield or 0) > 0 then ("SHD " .. tostring(math.floor(u.Shield or 0)))
			else string.format("%d/%d", u.Hp, u.MaxHp)
		local stateCol = if u.Dead then sem.Danger elseif u.Incapacitated then sem.Warning elseif (u.Shield or 0) > 0 then Theme.Frost else (if pct < 0.35 then sem.Danger elseif pct < 0.65 then Theme.Gold else sem.Positive)
		Theme.MakeLabel(card, stateTag, UDim2.new(0, 68, 0, 18), UDim2.new(1, -74, 0, 5), 12, stateCol, true, Enum.TextXAlignment.Right, Theme.FontMono)

		-- HP Bar
		local hpTrack = Theme.MakeFrame(card, UDim2.new(1, -54, 0, 8), UDim2.new(0, 46, 0, 27), Theme.BgInset, 0)
		Theme.Corner(hpTrack, 4)
		local hpFill = Theme.MakeFrame(hpTrack, UDim2.new(math.clamp(pct, 0, 1), 0, 1, 0), nil, if u.Alive then (if pct < 0.35 then sem.Danger elseif pct < 0.65 then Theme.Gold else sem.Positive) else Theme.TextMuted, 0)
		Theme.Corner(hpFill, 4)

		-- Resource Bar
		local resTrack = Theme.MakeFrame(card, UDim2.new(1, -54, 0, 5), UDim2.new(0, 46, 0, 39), Theme.BgInset, 0)
		Theme.Corner(resTrack, 3)
		local resFill = Theme.MakeFrame(resTrack, UDim2.new(math.clamp(resPct, 0, 1), 0, 1, 0), nil, Theme.Frost, 0)
		Theme.Corner(resFill, 3)

		-- Formation / Active Turn badge
		local badgeText = if isActiveHero then "YOUR TURN" elseif u.RoleName then u.RoleName else (u.Formation or "Back")
		Theme.MakeLabel(card, badgeText, UDim2.new(1, -54, 0, 16), UDim2.new(0, 46, 0, 47), 11, if isActiveHero then Theme.GoldBright else Theme.TextMuted, isActiveHero, Enum.TextXAlignment.Left, Theme.FontMono)

		if isAttacker then
			pulseCardLunge(card, 18)
		end
	end

	local function render(tick: Types.LiveExpeditionTickPayload)
		local sem = Theme.GetSemantic()
		local isNew = (not overlay.Visible)
		if isNew then
			lastLogCount = 0
			activeResultTab = "DataHub"
		end
		setVisible(true)
		Theme.ClearChildren(panel)

		-- Floating combat & stat-event popups for new log lines
		if #tick.Log > lastLogCount then
			local spawned = 0
			for i = lastLogCount + 1, #tick.Log do
				if spawned >= 3 then break end
				local entry = tick.Log[i]
				if entry.Tag == "BRAVERY" then
					spawnPopup("BRAVERY!", Theme.Ember, true, 0.34, 0.30)
					spawned += 1
				elseif entry.Tag == "TACTICS" then
					spawnPopup("TACTICS!", Theme.ArcaneBright, true, 0.48, 0.28)
					spawned += 1
				elseif entry.Tag == "WISDOM" then
					spawnPopup("WISDOM!", Theme.Frost, true, 0.34, 0.38)
					spawned += 1
				elseif entry.Tag == "DEATHBLOW" then
					spawnPopup("DEATHBLOW SAVED!", Theme.GoldBright, true, 0.38, 0.34)
					spawned += 1
				elseif entry.Tag == "DEATH" then
					spawnPopup("FALLEN!", sem.Danger, true, 0.38, 0.34)
					spawned += 1
				elseif entry.Tag == "CRIT" then
					local num = string.match(entry.Text, "(%d+)!") or "CRIT"
					spawnPopup("-" .. num .. " CRIT!", Theme.GoldBright, true, 0.66, 0.34)
					spawned += 1
				elseif entry.Tag == "HEAL" or (entry.Tag == "SKILL" and string.find(entry.Text, "heals", 1, true)) then
					local num = string.match(entry.Text, "%+(%d+)") or string.match(entry.Text, "for (%d+)") or "HEAL"
					spawnPopup("+" .. num .. " HP", sem.Positive, false, 0.32, 0.42)
					spawned += 1
				end
			end
			lastLogCount = #tick.Log
		end

		local stageIdx = tick.StageIndex or 1
		local totalStages = tick.TotalStages or 5
		local stageLabel = tick.StageLabel or "Dungeon Chamber"
		local isDone = (tick.Status == "Victory" or tick.Status == "Retreated" or tick.Status == "Defeat")
		local isDoors = (tick.Status == "DoorChoice" or tick.Status == "Branch")
		local isPlayerTurn = (tick.Status == "PlayerTurn")

		-- HEADER BANNER
		local modeText = if isDone then tick.Status:upper()
			elseif isDoors then "CHOOSE DOOR"
			elseif tick.AutoBattle then "AUTO-BATTLE"
			else "MANUAL TURN"
		Theme.MakeHeaderBanner(
			panel,
			tick.DungeonName,
			string.format("Stage %d/%d: %s  •  Stance: %s  •  Speed: %dx", stageIdx, totalStages, stageLabel, tick.Stance, tick.Speed),
			modeText
		)

		-- LEFT SIDE PANEL: STAGE PROGRESS TRACKER (192px)
		local side = Theme.MakeOrnatePanel(panel, UDim2.new(0, 192, 1, -126), UDim2.new(0, 0, 0, 62), Theme.BgPanel, 0.02, false)
		Theme.Padding(side, 10)
		Theme.MakeLabel(side, "DUNGEON STAGE", UDim2.new(1, 0, 0, 18), nil, 12, Theme.GoldMuted, true, Enum.TextXAlignment.Center, Theme.FontUI)
		Theme.MakeLabel(side, string.format("%d / %d", stageIdx, totalStages), UDim2.new(1, 0, 0, 32), UDim2.new(0, 0, 0, 18), 26, Theme.GoldBright, true, Enum.TextXAlignment.Center, Theme.FontDisplay)
		Theme.MakeLabel(side, stageLabel, UDim2.new(1, 0, 0, 22), UDim2.new(0, 0, 0, 50), 13, Theme.TextPrimary, true, Enum.TextXAlignment.Center, Theme.FontUI)

		local pipScroll = Theme.MakeScrollList(side, UDim2.new(1, 0, 1, -138), UDim2.new(0, 0, 0, 78), 6)
		for s = 1, totalStages do
			local done = s < stageIdx or isDone
			local cur = (s == stageIdx) and not isDone
			local row = Theme.MakeFrame(pipScroll, UDim2.new(1, 0, 0, 28), nil, if cur then Theme.BgParchment else Theme.BgInset, 0)
			row.LayoutOrder = s
			Theme.Corner(row, 4)
			Theme.Stroke(row, if cur then Theme.BorderGold elseif done then sem.Positive else Theme.Border, if cur then 1.5 else 1)
			Theme.MakeLabel(row, string.format("Stage %d", s), UDim2.new(0.60, 0, 1, 0), UDim2.new(0, 8, 0, 0), 12, if cur then Theme.GoldBright elseif done then sem.Positive else Theme.TextMuted, cur or done)
			Theme.MakeLabel(row, if s == totalStages then "BOSS" elseif done then "CLR" elseif cur then "NOW" else "...", UDim2.new(0.38, -6, 1, 0), UDim2.new(0.62, 0, 0, 0), 11, if s == totalStages then Theme.AccentRed elseif done then sem.Positive elseif cur then Theme.GoldBright else Theme.TextMuted, true, Enum.TextXAlignment.Right, Theme.FontMono)
		end

		local frontCount, backCount = 0, 0
		for _, u in ipairs(tick.Party) do
			if u.Formation == "Front" then frontCount += 1 else backCount += 1 end
		end
		local fBadge = Theme.MakeFrame(side, UDim2.new(1, 0, 0, 48), UDim2.new(0, 0, 1, -48), Theme.BgInset, 0)
		Theme.Corner(fBadge, 5)
		Theme.Stroke(fBadge, Theme.Border, 1)
		Theme.Padding(fBadge, 6, 4)
		Theme.MakeLabel(fBadge, string.format("Front: %d/2  •  Back: %d/3", frontCount, backCount), UDim2.new(1, 0, 0, 18), nil, 12, Theme.Gold, true, Enum.TextXAlignment.Center, Theme.FontMono)
		Theme.MakeLabel(fBadge, string.format("Flasks: %d", tick.ConsumablesLeft), UDim2.new(1, 0, 0, 18), UDim2.new(0, 0, 0, 18), 12, sem.Positive, true, Enum.TextXAlignment.Center, Theme.FontMono)

		-- MAIN RIGHT AREA (x = 204, width = 1 - 204)
		local mainArea = Theme.MakeFrame(panel, UDim2.new(1, -204, 1, -126), UDim2.new(0, 204, 0, 62), Theme.BgVoid, 1)

		if isDone and tick.Report then
			-- RESULT: DATA HUB | BATTLE LOG
			local rep = tick.Report
			local tBar = Theme.MakeFrame(mainArea, UDim2.new(1, 0, 0, 34), nil, Theme.BgPanel, 1)
			local b1 = Theme.MakeButton(tBar, "DATA HUB", UDim2.new(0.49, -2, 1, 0), nil, if activeResultTab == "DataHub" then sem.BtnInfo else Theme.BgCard, 13)
			local b2 = Theme.MakeButton(tBar, string.format("BATTLE LOG (%d)", #tick.Log), UDim2.new(0.49, -2, 1, 0), UDim2.new(0.51, 2, 0, 0), if activeResultTab == "BattleLog" then sem.BtnGold else Theme.BgCard, 13)
			b1.MouseButton1Click:Connect(function() activeResultTab = "DataHub"; render(tick) end)
			b2.MouseButton1Click:Connect(function() activeResultTab = "BattleLog"; render(tick) end)

			local resBody = Theme.MakeOrnatePanel(mainArea, UDim2.new(1, 0, 1, -42), UDim2.new(0, 0, 0, 42), Theme.BgCard, 0.02, true)
			Theme.Padding(resBody, 12)
			local rScroll = Theme.MakeScrollList(resBody, UDim2.new(1, 0, 1, 0), nil, 6)

			if activeResultTab == "DataHub" and rep.Analytics then
				local a = rep.Analytics
				local vBox = Theme.MakeFrame(rScroll, UDim2.new(1, 0, 0, 0), nil, Theme.BgInset, 0)
				vBox.AutomaticSize = Enum.AutomaticSize.Y
				vBox.LayoutOrder = 1
				Theme.Corner(vBox, 5)
				Theme.Stroke(vBox, Theme.BorderGold, 1)
				Theme.Padding(vBox, 10)
				local vl = Instance.new("UIListLayout")
				vl.SortOrder = Enum.SortOrder.LayoutOrder
				vl.Padding = UDim.new(0, 4)
				vl.Parent = vBox
				Theme.MakeLabel(vBox, "TACTICAL VERDICT", UDim2.new(1, 0, 0, 18), nil, 12, Theme.Gold, true).LayoutOrder = 1
				local vt = Theme.MakeLabel(vBox, a.TacticalVerdict, UDim2.new(1, 0, 0, 0), nil, 14, Theme.TextPrimary, false)
				vt.AutomaticSize = Enum.AutomaticSize.Y
				vt.TextWrapped = true
				vt.LayoutOrder = 2

				local kpiGrid = Theme.MakeFrame(rScroll, UDim2.new(1, 0, 0, 76), nil, Theme.BgVoid, 1)
				kpiGrid.LayoutOrder = 2
				local kpis = {
					{ "ROUNDS", tostring(a.TotalRounds) },
					{ "ROOMS", a.RoomsCleared .. "/" .. a.TotalRooms },
					{ "DMG DEALT", tostring(a.TotalDamageDealt) },
					{ "MITIGATED", tostring(a.TotalDamageMitigated) },
					{ "EFF. HEAL", string.format("%d (+%d%%)", a.TotalEffectiveHealing, if a.TotalEffectiveHealing > 0 and a.TotalOverhealing > 0 then math.floor(a.TotalOverhealing / a.TotalEffectiveHealing * 100) else 0) },
					{ "SKILLS", tostring(a.TotalSkillsCast) },
					{ "INTERRUPTS", tostring(a.InterruptsLanded) },
					{ "HAZARD DMG", tostring(a.HazardDamageTaken) },
				}
				local chipW = 0.245
				for i, kp in ipairs(kpis) do
					local rIdx = math.floor((i - 1) / 4)
					local cIdx = (i - 1) % 4
					local chip = Theme.MakeFrame(kpiGrid, UDim2.new(chipW, -4, 0, 34), UDim2.new(cIdx * chipW + 0.005, 0, 0, rIdx * 38), Theme.BgInset, 0)
					Theme.Corner(chip, 5)
					Theme.Stroke(chip, Theme.Border, 1)
					Theme.MakeLabel(chip, kp[1], UDim2.new(1, -8, 0, 14), UDim2.new(0, 4, 0, 1), 10, Theme.TextMuted, false)
					Theme.MakeLabel(chip, kp[2], UDim2.new(1, -8, 0, 18), UDim2.new(0, 4, 0, 15), 14, Theme.GoldBright, true, Enum.TextXAlignment.Left, Theme.FontMono)
				end

				for idx, u in pairs(a.UnitAnalytics) do
					local row = Theme.MakeFrame(rScroll, UDim2.new(1, 0, 0, 26), nil, Theme.BgInset, 0)
					row.LayoutOrder = 10 + (math.floor(u.Rating * 10) % 90)
					Theme.Corner(row, 4)
					Theme.Padding(row, 8, 2)
					local rCol = if u.Rating >= 8.0 then sem.Positive elseif u.Rating >= 6.0 then Theme.Gold else sem.Danger
					Theme.MakeLabel(row, string.format("%s [%s]", u.Name, u.RoleName), UDim2.new(0.40, 0, 1, 0), nil, 13, Theme.TextPrimary, true)
					Theme.MakeLabel(row, string.format("DMG %d  •  MIT %d  •  HEAL %d  •  INT %d", u.DamageDealt, u.DamageMitigated, u.EffectiveHealing, u.Interrupts), UDim2.new(0.48, 0, 1, 0), UDim2.new(0.40, 0, 0, 0), 12, Theme.TextSecondary, false, Enum.TextXAlignment.Left, Theme.FontMono)
					Theme.MakeLabel(row, string.format("%.1f", u.Rating), UDim2.new(0.12, 0, 1, 0), UDim2.new(0.88, 0, 0, 0), 14, rCol, true, Enum.TextXAlignment.Right, Theme.FontMono)
				end
			else
				for i, entry in ipairs(tick.Log) do
					local lbl = Theme.MakeLabel(rScroll, string.format("[%s] %s", entry.Tag, entry.Text), UDim2.new(1, 0, 0, 0), nil, 13, tagColor(entry.Tag, sem), entry.Tag == "BRAVERY" or entry.Tag == "TACTICS" or entry.Tag == "WISDOM" or entry.Tag == "DEATH" or entry.Tag == "DEATHBLOW", Enum.TextXAlignment.Left, Theme.FontMono)
					lbl.AutomaticSize = Enum.AutomaticSize.Y
					lbl.TextWrapped = true
					lbl.LayoutOrder = i
				end
			end
		else
			-- ACTIVE 2D ARENA (top ~65%) + TURN-BY-TURN LOG (bottom ~35%)
			local stageBox = Theme.MakeOrnatePanel(mainArea, UDim2.new(1, 0, 0.64, -4), nil, Theme.BgPanel, 0.02, true)
			Theme.Padding(stageBox, 12)

			if isDoors then
				local doors: { Types.DoorOption } = tick.Doors or {}
				local hdrText = if #doors > 1 then "THE CORRIDOR SPLITS — CHOOSE A DOOR" else "STAGE COMPLETE — PROCEED WHEN READY"
				Theme.MakeLabel(stageBox, hdrText, UDim2.new(1, 0, 0, 24), nil, 16, Theme.GoldBright, true, Enum.TextXAlignment.Center, Theme.FontDisplay)

				local doorCount = math.max(1, #doors)
				local slotW = if doorCount == 1 then 0.56 else 0.44
				local startX = if doorCount == 1 then 0.22 else 0.04
				local stepX = if doorCount == 1 then 0 else 0.48

				for i, d in ipairs(doors) do
					local dCol = if d.DangerHint == "Boss" then sem.Danger
						elseif d.DangerHint == "Treasure" then Theme.GoldBright
						elseif d.DangerHint == "Danger" then Theme.Ember
						else Theme.ArcaneBright
					local doorCard = Theme.MakeFrame(stageBox, UDim2.new(slotW, 0, 1, -40), UDim2.new(startX + (i - 1) * stepX, 0, 0, 34), Color3.fromRGB(28, 22, 18), 0)
					Theme.Corner(doorCard, 12)
					Theme.Stroke(doorCard, dCol, 2)
					Theme.Padding(doorCard, 14, 12)

					-- Procedural iron-banded stone archway inner panel
					local arch = Theme.MakeFrame(doorCard, UDim2.new(1, 0, 1, -44), nil, Theme.BgInset, 0.15)
					Theme.Corner(arch, 8)
					Theme.Stroke(arch, Theme.Border, 1)
					Theme.Padding(arch, 12, 12)
					local aLayout = Instance.new("UIListLayout")
					aLayout.SortOrder = Enum.SortOrder.LayoutOrder
					aLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
					aLayout.VerticalAlignment = Enum.VerticalAlignment.Center
					aLayout.Padding = UDim.new(0, 8)
					aLayout.Parent = arch

					Theme.MakeLabel(arch, string.format("DOOR %d", i), UDim2.new(1, 0, 0, 18), nil, 12, dCol, true, Enum.TextXAlignment.Center, Theme.FontMono).LayoutOrder = 1
					local hintLbl = Theme.MakeLabel(arch, "\"" .. d.Hint .. "\"", UDim2.new(1, 0, 0, 0), nil, 15, Theme.TextPrimary, false, Enum.TextXAlignment.Center, Theme.FontDisplay)
					hintLbl.AutomaticSize = Enum.AutomaticSize.Y
					hintLbl.TextWrapped = true
					hintLbl.LayoutOrder = 2

					if d.WisdomInsight then
						local wTag = Theme.MakeRuneTag(arch, d.WisdomInsight, Theme.Frost, UDim2.new(0, 180, 0, 24), nil)
						wTag.LayoutOrder = 3
					end

					local openBtn = Theme.MakeButton(doorCard, "OPEN DOOR ›", UDim2.new(1, 0, 0, 36), UDim2.new(0, 0, 1, -36), if d.DangerHint == "Boss" then sem.BtnDanger else sem.BtnGold, 14)
					openBtn.MouseButton1Click:Connect(function()
						StateStore.Dispatch("LiveCommand", { ExpeditionId = tick.ExpeditionId, Command = "ProceedDoor", Value = d.NodeId })
					end)
				end
			else
				-- DARKEST DUNGEON STYLE 2D CARD STAGE
				-- Left Half: Backline (left) | Frontline (right)
				local anim = tick.LastActionAnim
				local partyZone = Theme.MakeFrame(stageBox, UDim2.new(0.54, -8, 1, 0), nil, Theme.BgVoid, 1)

				Theme.MakeLabel(partyZone, "BACKLINE (3)", UDim2.new(0.49, 0, 0, 18), UDim2.new(0, 0, 0, 0), 11, Theme.Frost, true, Enum.TextXAlignment.Center, Theme.FontMono)
				Theme.MakeLabel(partyZone, "FRONTLINE (2)", UDim2.new(0.49, 0, 0, 18), UDim2.new(0.51, 0, 0, 0), 11, Theme.Ember, true, Enum.TextXAlignment.Center, Theme.FontMono)

				local backCol = Theme.MakeScrollList(partyZone, UDim2.new(0.49, 0, 1, -22), UDim2.new(0, 0, 0, 22), 6)
				local frontCol = Theme.MakeScrollList(partyZone, UDim2.new(0.49, 0, 1, -22), UDim2.new(0.51, 0, 0, 22), 6)

				local bOrd, fOrd = 0, 0
				for _, u in ipairs(tick.Party) do
					local isAct = (tick.ActiveHeroId == u.Id)
					local isHit = (anim ~= nil and anim.Kind == "EnemyHit" and anim.TargetId == u.Id)
					local isAtk = (anim ~= nil and anim.ActorId == u.Id and (anim.Kind == "Attack" or anim.Kind == "Skill"))
					if u.Formation == "Front" then
						fOrd += 1
						renderHeroCard(frontCol, u, isAct, selectedAllyId == u.Id, isHit, isAtk, 66, fOrd)
					else
						bOrd += 1
						renderHeroCard(backCol, u, isAct, selectedAllyId == u.Id, isHit, isAtk, 66, bOrd)
					end
				end

				-- Center clash divider
				local midLine = Theme.MakeFrame(stageBox, UDim2.new(0, 2, 1, -16), UDim2.new(0.54, 0, 0, 8), Theme.BorderGold, 0.55)
				midLine.ZIndex = stageBox.ZIndex + 1

				-- Right Half: Enemy Cards
				local enemyZone = Theme.MakeFrame(stageBox, UDim2.new(0.46, -12, 1, 0), UDim2.new(0.54, 12, 0, 0), Theme.BgVoid, 1)
				Theme.MakeLabel(enemyZone, "OPPOSITION (CLICK TO TARGET)", UDim2.new(1, 0, 0, 18), nil, 11, sem.Danger, true, Enum.TextXAlignment.Center, Theme.FontMono)
				local eScroll = Theme.MakeScrollList(enemyZone, UDim2.new(1, 0, 1, -22), UDim2.new(0, 0, 0, 22), 6)

				local enemies: { Types.LiveEnemyState } = tick.Enemies or {}
				local hasSelected = false
				for _, e in ipairs(enemies) do
					if e.Alive and e.Id == selectedEnemyId then hasSelected = true break end
				end
				if not hasSelected then
					for _, e in ipairs(enemies) do
						if e.Alive then selectedEnemyId = e.Id break end
					end
				end

				for idx, e in ipairs(enemies) do
					local isTgt = (selectedEnemyId == e.Id)
					local isHit = (anim ~= nil and anim.TargetId == e.Id and (anim.Kind == "Attack" or anim.Kind == "Skill"))
					local isAtk = (anim ~= nil and anim.ActorId == e.Id and anim.Kind == "EnemyHit")
					local eCard = Theme.MakeButton(eScroll, "", UDim2.new(1, 0, 0, 68), nil, if e.IsBoss then Color3.fromRGB(58, 22, 24) else Theme.BgCard, 12)
					eCard.LayoutOrder = idx
					local st = eCard:FindFirstChildOfClass("UIStroke")
					if st then
						st.Color = if isTgt then Theme.GoldBright elseif isHit then sem.Danger elseif e.IsBoss then sem.Danger else Theme.Border
						st.Thickness = if isTgt or isHit then 2.2 else 1.2
					end
					eCard.MouseButton1Click:Connect(function()
						selectedEnemyId = e.Id
						render(tick)
					end)

					local archCol = if e.Archetype == "Boss" then sem.Danger elseif e.Archetype == "Brute" then Theme.Ember elseif e.Archetype == "Caster" then Theme.AccentPurple elseif e.Archetype == "Flanker" then Theme.Gold else Theme.Frost
					Theme.MakeLabel(eCard, e.Name .. (if isTgt then "  [TARGET]" else ""), UDim2.new(1, -108, 0, 20), UDim2.new(0, 10, 0, 5), 14, if isTgt then Theme.GoldBright else Theme.TextPrimary, true)
					Theme.MakeRuneTag(eCard, e.Archetype, archCol, UDim2.new(0, 82, 0, 20), UDim2.new(1, -90, 0, 5))

					local ePct = if e.MaxHp > 0 then e.Hp / e.MaxHp else 0
					local eTrack = Theme.MakeFrame(eCard, UDim2.new(1, -20, 0, 10), UDim2.new(0, 10, 0, 30), Theme.BgInset, 0)
					Theme.Corner(eTrack, 5)
					local eFill = Theme.MakeFrame(eTrack, UDim2.new(math.clamp(ePct, 0, 1), 0, 1, 0), nil, sem.Danger, 0)
					Theme.Corner(eFill, 5)

					local metaText = if e.ChargingText then ("CHARGING: " .. e.ChargingText) else string.format("HP %d / %d", e.Hp, e.MaxHp)
					Theme.MakeLabel(eCard, metaText, UDim2.new(1, -20, 0, 18), UDim2.new(0, 10, 0, 44), 12, if e.ChargingText then Theme.GoldBright else Theme.TextSecondary, e.ChargingText ~= nil, Enum.TextXAlignment.Left, Theme.FontMono)
					if isAtk then
						pulseCardLunge(eCard, -18)
					end
				end
			end

			-- Bottom: Turn-by-Turn Chronicle Log
			local logPanel = Theme.MakeOrnatePanel(mainArea, UDim2.new(1, 0, 0.36, -4), UDim2.new(0, 0, 0.64, 4), Theme.BgInset, 0.02, false)
			Theme.Padding(logPanel, 10, 6)
			local logScroll = Theme.MakeScrollList(logPanel, UDim2.new(1, 0, 1, 0), nil, 3)
			local startIdx = math.max(1, #tick.Log - 24)
			for i = startIdx, #tick.Log do
				local entry = tick.Log[i]
				local lbl = Theme.MakeLabel(
					logScroll,
					string.format("[%s] %s", entry.Tag, entry.Text),
					UDim2.new(1, 0, 0, 0),
					nil,
					13,
					tagColor(entry.Tag, sem),
					entry.Tag == "BRAVERY" or entry.Tag == "TACTICS" or entry.Tag == "WISDOM" or entry.Tag == "DEATH" or entry.Tag == "DEATHBLOW" or entry.Tag == "BOSS",
					Enum.TextXAlignment.Left,
					Theme.FontMono
				)
				lbl.AutomaticSize = Enum.AutomaticSize.Y
				lbl.TextWrapped = true
				lbl.LayoutOrder = i
			end
		end

		-- BOTTOM COMMAND BAR (54px)
		local ctrl = Theme.MakeFrame(panel, UDim2.new(1, 0, 0, 52), UDim2.new(0, 0, 1, -52), Theme.BgCard, 0.08)
		Theme.Corner(ctrl, 6)
		Theme.Stroke(ctrl, Theme.BorderGold, 1)
		Theme.Padding(ctrl, 8, 5)

		if isDone and tick.Report then
			local rep = tick.Report
			Theme.MakeLabel(
				ctrl,
				string.format("%s  •  +%s  •  +%d XP  •  %d Items  •  %d Fallen", rep.Outcome:upper(), StatCalculator.FormatGold(rep.GoldEarned), rep.XpEarned, #rep.LootItems, #rep.Deaths),
				UDim2.new(0.72, 0, 1, 0),
				nil,
				15,
				if rep.Outcome == "Victory" then sem.Positive else sem.Danger,
				true,
				Enum.TextXAlignment.Left,
				Theme.FontDisplay
			)
			local closeBtn = Theme.MakeButton(ctrl, "Close " .. InputPromptService.GetPrompt("Back"), UDim2.new(0.24, 0, 1, 0), UDim2.new(0.76, 0, 0, 0), sem.BtnInfo, 14)
			closeBtn.MouseButton1Click:Connect(function() setVisible(false) end)
		elseif isDoors then
			Theme.MakeLabel(ctrl, "Read the chronicle log, then open a door above to advance.", UDim2.new(0.66, 0, 1, 0), nil, 14, Theme.GoldMuted, false)
			local fBtn = Theme.MakeButton(ctrl, string.format("Flask (%d)", tick.ConsumablesLeft), UDim2.new(0.16, -4, 1, 0), UDim2.new(0.66, 0, 0, 0), sem.BtnPositive, 14, tick.ConsumablesLeft <= 0)
			if tick.ConsumablesLeft > 0 then
				fBtn.MouseButton1Click:Connect(function()
					StateStore.Dispatch("LiveCommand", { ExpeditionId = tick.ExpeditionId, Command = "UseConsumable" })
				end)
			end
			local rBtn = Theme.MakeButton(ctrl, "Retreat", UDim2.new(0.18, 0, 1, 0), UDim2.new(0.82, 0, 0, 0), sem.BtnDanger, 14)
			rBtn.MouseButton1Click:Connect(function()
				StateStore.Dispatch("LiveCommand", { ExpeditionId = tick.ExpeditionId, Command = "Retreat" })
			end)
		elseif isPlayerTurn then
			local activeHero: Types.LiveUnitState? = nil
			for _, u in ipairs(tick.Party) do
				if u.Id == tick.ActiveHeroId then activeHero = u break end
			end
			local xPos = 0
			local basicBtn = Theme.MakeButton(ctrl, "Strike", UDim2.new(0, 78, 1, 0), UDim2.new(0, xPos, 0, 0), Theme.BtnEmber, 13)
			basicBtn.MouseButton1Click:Connect(function()
				StateStore.Dispatch("LiveCommand", { ExpeditionId = tick.ExpeditionId, Command = "HeroAction", Value = { Kind = "Basic", TargetId = selectedEnemyId } })
			end)
			xPos += 84

			if activeHero and activeHero.AvailableSkills then
				for i = 1, math.min(3, #activeHero.AvailableSkills) do
					local sk = activeHero.AvailableSkills[i]
					local lbl = if sk.Cooldown > 0 then (sk.Name .. " (" .. sk.Cooldown .. "cd)") else string.format("%s (%d)", sk.Name, sk.Cost)
					local sb = Theme.MakeButton(ctrl, lbl, UDim2.new(0, 132, 1, 0), UDim2.new(0, xPos, 0, 0), if sk.Ready then sem.BtnBlue else Theme.BtnDisabled, 12, not sk.Ready)
					if sk.Ready then
						sb.MouseButton1Click:Connect(function()
							local isSup = (sk.Category == "Heal" or sk.Category == "Shield" or sk.Category == "Buff" or sk.Category == "Guard")
							StateStore.Dispatch("LiveCommand", {
								ExpeditionId = tick.ExpeditionId,
								Command = "HeroAction",
								Value = { Kind = "Skill", SkillName = sk.Name, TargetId = if isSup then selectedAllyId else selectedEnemyId },
							})
						end)
					end
					xPos += 138
				end
			end

			local gBtn = Theme.MakeButton(ctrl, "Guard", UDim2.new(0, 74, 1, 0), UDim2.new(0, xPos, 0, 0), Theme.BtnNeutral, 13)
			gBtn.MouseButton1Click:Connect(function()
				StateStore.Dispatch("LiveCommand", { ExpeditionId = tick.ExpeditionId, Command = "HeroAction", Value = { Kind = "Guard" } })
			end)
			xPos += 80

			local fBtn = Theme.MakeButton(ctrl, string.format("Flask (%d)", tick.ConsumablesLeft), UDim2.new(0, 88, 1, 0), UDim2.new(0, xPos, 0, 0), sem.BtnPositive, 12, tick.ConsumablesLeft <= 0)
			if tick.ConsumablesLeft > 0 then
				fBtn.MouseButton1Click:Connect(function()
					StateStore.Dispatch("LiveCommand", { ExpeditionId = tick.ExpeditionId, Command = "HeroAction", Value = { Kind = "Flask" } })
				end)
			end

			-- Right-aligned Auto-Battle / Skip Encounter / Retreat
			local autoBtn = Theme.MakeButton(ctrl, "Auto-Battle", UDim2.new(0, 102, 1, 0), UDim2.new(1, -296, 0, 0), Theme.BtnGold, 12)
			autoBtn.MouseButton1Click:Connect(function()
				StateStore.Dispatch("LiveCommand", { ExpeditionId = tick.ExpeditionId, Command = "ToggleAutoBattle" })
			end)
			local skipBtn = Theme.MakeButton(ctrl, "Skip Fight", UDim2.new(0, 96, 1, 0), UDim2.new(1, -188, 0, 0), sem.BtnInfo, 12)
			skipBtn.MouseButton1Click:Connect(function()
				StateStore.Dispatch("LiveCommand", { ExpeditionId = tick.ExpeditionId, Command = "SkipEncounter" })
			end)
			local rBtn = Theme.MakeButton(ctrl, "Retreat", UDim2.new(0, 86, 1, 0), UDim2.new(1, -86, 0, 0), sem.BtnDanger, 12)
			rBtn.MouseButton1Click:Connect(function()
				StateStore.Dispatch("LiveCommand", { ExpeditionId = tick.ExpeditionId, Command = "Retreat" })
			end)
		else
			-- Auto-Battle running controls
			local function addCmd(text: string, x: number, w: number, color: Color3, cmd: string, val: any, disabled: boolean?)
				local b = Theme.MakeButton(ctrl, text, UDim2.new(w, -4, 1, 0), UDim2.new(x, 0, 0, 0), color, 13, disabled)
				if not disabled then
					b.MouseButton1Click:Connect(function()
						StateStore.Dispatch("LiveCommand", { ExpeditionId = tick.ExpeditionId, Command = cmd, Value = val })
					end)
				end
			end
			addCmd(if tick.Paused then "Play" else "Pause", 0.00, 0.09, Theme.BtnNeutral, "TogglePause", nil)
			addCmd("1x", 0.09, 0.06, if tick.Speed == 1 then sem.BtnInfo else Theme.BgCard, "SetSpeed", 1)
			addCmd("2x", 0.15, 0.06, if tick.Speed == 2 then sem.BtnInfo else Theme.BgCard, "SetSpeed", 2)
			addCmd("Fast", 0.21, 0.06, if tick.Speed == 4 then sem.BtnInfo else Theme.BgCard, "SetSpeed", 4)
			addCmd("Aggro", 0.29, 0.10, if tick.Stance == "Aggressive" then sem.BtnDanger else Theme.BgCard, "SetStance", "Aggressive")
			addCmd("Balanced", 0.39, 0.11, if tick.Stance == "Balanced" then sem.BtnInfo else Theme.BgCard, "SetStance", "Balanced")
			addCmd("Cautious", 0.50, 0.11, if tick.Stance == "Cautious" then sem.BtnPositive else Theme.BgCard, "SetStance", "Cautious")
			addCmd("Manual", 0.63, 0.11, Theme.BtnGold, "ToggleAutoBattle", nil)
			addCmd("Skip Fight", 0.74, 0.13, sem.BtnInfo, "SkipEncounter", nil)
			addCmd("Retreat", 0.87, 0.13, sem.BtnDanger, "Retreat", nil)
		end
	end

	return render
end

return LiveExpeditionModal

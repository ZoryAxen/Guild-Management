--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Types = require(ReplicatedStorage.Shared.Types)
local DungeonsConfig = require(ReplicatedStorage.Shared.Config.DungeonsConfig)
local ClassesConfig = require(ReplicatedStorage.Shared.Config.ClassesConfig)
local TacticsConfig = require(ReplicatedStorage.Shared.Config.TacticsConfig)
local StatCalculator = require(ReplicatedStorage.Shared.Util.StatCalculator)

local StateStore = require(script.Parent.Parent.Parent.Controllers.StateStore)
local Theme = require(script.Parent.Parent.Theme)
local TooltipController = require(script.Parent.Parent.Components.TooltipController)
local MedievalKit = require(script.Parent.Parent.Components.MedievalKit)

local DungeonsView = {}

local selectedDungeonId = "cellar_crypts"
local selectedParty: { [string]: boolean } = {}
local unitPlans: { [string]: Types.UnitTacticPlan } = {}
local unitFormation: { [string]: Types.FormationRow } = {}
local selectedStance: Types.ExpeditionStance = "Balanced"
local selectedMode: Types.ResolutionMode = "Live"
local retreatHpPct = 25
local activeTab: "Tactics" | "Intel" = "Tactics"

local STANCE_INFO: { [Types.ExpeditionStance]: string } = {
	Aggressive = "+22% Attack, -14% Defense. Faster clears at higher injury risk.",
	Balanced = "Standard Attack & Defense. Reliable baseline formation.",
	Cautious = "+24% Defense, -14% Attack, -10% Loot. Safest for high-risk delves.",
	LootFocused = "+28% Gold & Relic bonus, slightly lower combat stats.",
}

type DungeonDefFull = Types.DungeonDef & {
	Topology: { { Id: string, Column: number, Row: number, Type: string, Label: string, NextIds: { string } } },
	Scouting: {
		PrimaryDamage: string,
		Summary: string,
		RecommendedCounters: { string },
		Enemies: {
			{
				Name: string,
				Archetype: string,
				Trait: string,
				ThreatNote: string,
				CanCharge: boolean?,
				ChargeName: string?,
			}
		},
		BossMechanic: {
			Name: string,
			TelegraphName: string,
			ChargeEveryRounds: number,
			IsAoE: boolean,
			Interruptible: boolean,
			Description: string,
			CounterHint: string,
		},
		Hazard: {
			Name: string,
			Severity: string,
			MitigationHint: string,
		},
	},
}

local function countFormation(): (number, number)
	local f, b = 0, 0
	for id, picked in pairs(selectedParty) do
		if picked then
			if unitFormation[id] == "Front" then f += 1 else b += 1 end
		end
	end
	return f, b
end

local function ensureFormation(adv: Types.ScoutedAdventurerView): Types.FormationRow
	if not unitFormation[adv.Id] then
		local f, b = countFormation()
		local preferFront = (adv.ClassId == "Tank" or adv.ClassId == "Warrior")
		if preferFront and f < 2 then
			unitFormation[adv.Id] = "Front"
		elseif b < 2 then
			unitFormation[adv.Id] = "Back"
		else
			unitFormation[adv.Id] = "Front"
		end
	end
	return unitFormation[adv.Id]
end

local function ensurePlan(adv: Types.ScoutedAdventurerView): Types.UnitTacticPlan
	if not unitPlans[adv.Id] then
		unitPlans[adv.Id] = TacticsConfig.GetDefaultUnitPlan(adv.ClassId)
	end
	return unitPlans[adv.Id]
end

local function severityColor(severity: string): Color3
	if severity == "Low" then
		return Theme.GetSemantic().Positive
	end
	if severity == "Moderate" then
		return Theme.GetSemantic().Warning
	end
	return Theme.GetSemantic().Danger
end

function DungeonsView.Render(
	container: Frame,
	state: Types.ClientStateSnapshot,
	subTab: string?,
	hooks: { PreselectDungeonId: string?, OpenDungeon: ((dungeonId: string) -> ())? }?
)
	Theme.ClearChildren(container)
	local sem = Theme.GetSemantic()
	if subTab == "Intel" then
		activeTab = "Intel"
	elseif subTab == "Prep" then
		activeTab = "Tactics"
	end
	if hooks and hooks.PreselectDungeonId then
		selectedDungeonId = hooks.PreselectDungeonId
	end

	local left = Theme.MakeOrnatePanel(container, UDim2.new(0.46, -6, 1, 0), nil, Theme.BgPanel, 0.04, false)
	Theme.Padding(left, 12)
	Theme.MakeHeaderBanner(
		left,
		"Expedition Board",
		string.format("%d / %d active squads deployed", #state.ActiveExpeditions, state.Modifiers.MaxConcurrentSquads)
	)

	local dList = Theme.MakeScrollList(left, UDim2.new(1, 0, 1, -54), UDim2.new(0, 0, 0, 54), 8)

	for _, exp in ipairs(state.ActiveExpeditions) do
		local aCard = Theme.MakeOrnatePanel(dList, UDim2.new(1, 0, 0, 74), nil, Color3.fromRGB(28, 42, 32), 0.02, false)
		Theme.Stroke(aCard, sem.Positive, 1.4)
		Theme.Padding(aCard, 10)
		local progress = if exp.TotalDays > 0 then (exp.TotalDays - exp.DaysRemaining) / exp.TotalDays else 1
		Theme.MakeLabel(aCard, "ACTIVE: " .. exp.DungeonName, UDim2.new(0.68, 0, 0, 22), nil, 15, sem.Positive, true, Enum.TextXAlignment.Left, Theme.FontDisplay)
		Theme.MakeHeraldicBadge(aCard, exp.Tactics.Mode:upper(), sem.Positive, UDim2.new(1, -82, 0, 0), UDim2.new(0, 82, 0, 22), "Circle")
		Theme.MakeStatBar(
			aCard,
			"Stance: " .. exp.Tactics.Stance,
			string.format("%dd left", exp.DaysRemaining),
			math.max(0.08, progress),
			sem.Positive,
			UDim2.new(1, 0, 0, 30),
			UDim2.new(0, 0, 0, 24)
		)
	end

	-- Corpse Salvage Contracts (time-limited gear recovery after wipe/fatal retreat)
	for sIdx, sal in ipairs(state.SalvageContracts or {}) do
		local sLeft = math.max(0, sal.ExpiresOnDay - state.CurrentDay)
		local sCard = Theme.MakeOrnatePanel(dList, UDim2.new(1, 0, 0, 82), nil, Color3.fromRGB(48, 28, 18), 0.02, true)
		sCard.LayoutOrder = sIdx
		Theme.Stroke(sCard, sem.Warning, 1.6)
		Theme.Padding(sCard, 10, 8)
		Theme.MakeLabel(sCard, string.format("SALVAGE: %s (%d item(s))", sal.DungeonName, #sal.Items), UDim2.new(0.68, 0, 0, 22), nil, 14, sem.Warning, true)
		Theme.MakeLabel(sCard, string.format("%dd left", sLeft), UDim2.new(0.30, 0, 0, 22), UDim2.new(0.70, 0, 0, 0), 13, sem.Danger, true, Enum.TextXAlignment.Right, Theme.FontMono)
		Theme.MakeLabel(sCard, "Fallen: " .. table.concat(sal.FallenNames, ", "), UDim2.new(0.62, 0, 0, 20), UDim2.new(0, 0, 0, 24), 12, Theme.TextSecondary, false)
		local sBtn = Theme.MakeButton(sCard, "Launch Salvage", UDim2.new(0, 134, 0, 30), UDim2.new(1, -136, 1, -30), sem.BtnGold, 12)
		sBtn.MouseButton1Click:Connect(function()
			local ids: { string } = {}
			for pid, picked in pairs(selectedParty) do
				if picked then table.insert(ids, pid) end
			end
			if #ids == 0 then
				for _, adv in ipairs(state.Roster) do
					if not adv.IsDead and not adv.Injury and not adv.AssignedExpeditionId then
						table.insert(ids, adv.Id)
						if #ids >= 4 then break end
					end
				end
			end
			StateStore.Dispatch("LaunchSalvage", {
				SalvageId = sal.Id,
				PartyIds = ids,
				Tactics = { Stance = selectedStance, RetreatHpPct = retreatHpPct, Mode = "Auto", Formation = unitFormation },
			})
		end)
	end

	-- Side Contracts (Power-Up, Sabotage, Vanguard)
	for scIdx, sc in ipairs(state.SideContracts or {}) do
		if not sc.Completed then
			local cCol = if sc.Category == "Sabotage" then sem.Danger elseif sc.Category == "Vanguard" then Theme.Gold else sem.Positive
			local tone: MedievalKit.ChipTone = if sc.Category == "Sabotage" then "Crimson" elseif sc.Category == "Vanguard" then "Gold" else "Verdant"
			local scLabel = if sc.Category == "PowerUp" then "POWER-UP" else sc.Category:upper()
			local scCard = Theme.MakeOrnatePanel(dList, UDim2.new(1, 0, 0, 88), nil, Theme.BgCard, 0.03, sc.Category == "Sabotage")
			scCard.LayoutOrder = 5 + scIdx
			Theme.Padding(scCard, 10, 8)
			MedievalKit.RiskChip(scCard, scLabel, tone, UDim2.new(0, 118, 0, 22), UDim2.new(0, 0, 0, 0), false)
			local scTitle = Theme.MakeLabel(scCard, sc.Title, UDim2.new(0.66, -126, 0, 22), UDim2.new(0, 126, 0, 0), 14, Theme.TextPrimary, true)
			scTitle.TextTruncate = Enum.TextTruncate.AtEnd
			Theme.MakeLabel(scCard, string.format("%dd • OVR %d • %s", sc.DurationDays, sc.RecommendedOvr, sc.RiskRating), UDim2.new(0.34, 0, 0, 20), UDim2.new(0.66, 0, 0, 0), 14, cCol, true, Enum.TextXAlignment.Right, Theme.FontMono)
			local scImp = Theme.MakeFrame(scCard, UDim2.new(0.66, 0, 0, 20), UDim2.new(0, 0, 0, 26), Theme.BgCard, 1)
			local siLay = Instance.new("UIListLayout")
			siLay.SortOrder = Enum.SortOrder.LayoutOrder
			siLay.FillDirection = Enum.FillDirection.Horizontal
			siLay.VerticalAlignment = Enum.VerticalAlignment.Center
			siLay.Padding = UDim.new(0, 6)
			siLay.Parent = scImp
			local siLbl = Theme.MakeLabel(scImp, sc.ImpactLabel .. "  •", UDim2.new(0, 0, 0, 20), nil, 14, Theme.GoldMuted, false)
			siLbl.AutomaticSize = Enum.AutomaticSize.X
			siLbl.TextWrapped = false
			siLbl.LayoutOrder = 1
			MedievalKit.GoldAmount(scImp, sc.GoldReward, { SizePx = 15, TextSize = 14, ShowSign = true, Color = Theme.GoldBright }).LayoutOrder = 2
			Theme.MakeLabel(scCard, sc.Description, UDim2.new(0.66, 0, 0, 28), UDim2.new(0, 0, 0, 46), 14, Theme.TextSecondary, false)
			local scBtn = MedievalKit.ForgedButton(scCard, "Deploy (" .. selectedMode .. ")", UDim2.new(0, 132, 0, 32), UDim2.new(1, -132, 1, -34), { Variant = if sc.Category == "Sabotage" then "Crimson" else "Slate" })
			scBtn.MouseButton1Click:Connect(function()
				local ids: { string } = {}
				for pid, picked in pairs(selectedParty) do
					if picked then table.insert(ids, pid) end
				end
				if #ids == 0 then
					for _, adv in ipairs(state.Roster) do
						if not adv.IsDead and not adv.Injury and not adv.AssignedExpeditionId then
							table.insert(ids, adv.Id)
							if #ids >= 4 then break end
						end
					end
				end
				StateStore.Dispatch("LaunchSideContract", {
					ContractId = sc.Id,
					PartyIds = ids,
					Tactics = { Stance = selectedStance, RetreatHpPct = retreatHpPct, Mode = selectedMode, Formation = unitFormation },
				})
			end)
		end
	end

	for idx, d in ipairs(DungeonsConfig.List) do
		local isSel = (d.Id == selectedDungeonId)
		local card = Theme.MakeButton(
			dList,
			"",
			UDim2.new(1, 0, 0, 88),
			nil,
			if isSel then Theme.BgCardHover elseif d.IsMilestone then Theme.BgParchment else Theme.BgCard,
			14
		)
		card.LayoutOrder = idx + 10
		local stroke = card:FindFirstChildOfClass("UIStroke")
		if stroke then
			if d.IsMilestone then
				stroke.Color = sem.Gold
				stroke.Thickness = if isSel then 2.2 else 1.4
			elseif isSel then
				stroke.Color = sem.Info
				stroke.Thickness = 1.8
			end
		end

		local titleColor = if d.IsMilestone then sem.Gold else Theme.TextPrimary
		local prefix = if d.IsMilestone then "MILESTONE • " else ""
		Theme.MakeLabel(card, prefix .. d.Name, UDim2.new(0.70, -10, 0, 24), UDim2.new(0, 12, 0, 8), 16, titleColor, true, Enum.TextXAlignment.Left, Theme.FontDisplay)
		Theme.MakeLabel(card, d.Subtitle, UDim2.new(0.70, -10, 0, 18), UDim2.new(0, 12, 0, 32), 14, if d.IsMilestone then sem.Warning else Theme.TextMuted, true)
		local metaLine = Theme.MakeFrame(card, UDim2.new(1, -24, 0, 20), UDim2.new(0, 12, 0, 52), Theme.BgCard, 1)
		local mlLay = Instance.new("UIListLayout")
		mlLay.SortOrder = Enum.SortOrder.LayoutOrder
		mlLay.FillDirection = Enum.FillDirection.Horizontal
		mlLay.VerticalAlignment = Enum.VerticalAlignment.Center
		mlLay.Padding = UDim.new(0, 6)
		mlLay.Parent = metaLine
		local mTxt = Theme.MakeLabel(
			metaLine,
			string.format("OVR %d • %dd •", d.RecommendedOvr, d.DurationDays),
			UDim2.new(0, 0, 0, 20),
			nil,
			14,
			Theme.TextSecondary,
			false,
			Enum.TextXAlignment.Left,
			Theme.FontMono
		)
		mTxt.AutomaticSize = Enum.AutomaticSize.X
		mTxt.TextWrapped = false
		mTxt.LayoutOrder = 1
		MedievalKit.GoldAmount(metaLine, d.BaseGoldReward, { SizePx = 15, TextSize = 14, Color = Theme.GoldBright }).LayoutOrder = 2
		local rTxt = Theme.MakeLabel(
			metaLine,
			string.format("• Relic %d%%", math.floor(d.ArtifactDropChance * 100)),
			UDim2.new(0, 0, 0, 20),
			nil,
			14,
			Theme.TextSecondary,
			false,
			Enum.TextXAlignment.Left,
			Theme.FontMono
		)
		rTxt.AutomaticSize = Enum.AutomaticSize.X
		rTxt.TextWrapped = false
		rTxt.LayoutOrder = 3
		local defFull = d :: DungeonDefFull
		Theme.MakeLabel(
			card,
			string.format("%d Rooms | %s", #defFull.Topology, defFull.Scouting.PrimaryDamage),
			UDim2.new(0.70, -10, 0, 14),
			UDim2.new(0, 12, 0, 72),
			12,
			Theme.TextMuted,
			false,
			Enum.TextXAlignment.Left,
			Theme.FontMono
		)

		local cleared = d.IsMilestone and d.MilestoneOrder and state.HighestMilestone >= d.MilestoneOrder
		Theme.MakeHeraldicBadge(
			card,
			if cleared then "DONE" elseif d.IsMilestone then "M" .. tostring(d.MilestoneOrder or d.Tier) else "T" .. tostring(d.Tier),
			if cleared then sem.Positive elseif d.IsMilestone then sem.Gold else Theme.TextMuted,
			UDim2.new(1, -86, 0, 8),
			UDim2.new(0, 76, 0, 24),
			if cleared then "Circle" elseif d.IsMilestone then "Diamond" else "Square"
		)

		card.MouseButton1Click:Connect(function()
			selectedDungeonId = d.Id
			DungeonsView.Render(container, StateStore.Get())
		end)
	end

	local right = Theme.MakeOrnatePanel(container, UDim2.new(0.54, -6, 1, 0), UDim2.new(0.46, 6, 0, 0), Theme.BgPanel, 0.04, true)
	Theme.Padding(right, 14)

	local dungeonDef = DungeonsConfig.ById[selectedDungeonId] or DungeonsConfig.List[1]
	local def = dungeonDef :: DungeonDefFull
	Theme.MakeHeaderBanner(
		right,
		dungeonDef.Name,
		dungeonDef.Description,
		nil
	)
	Theme.MakeLabel(
		right,
		string.format("REC %d OVR", dungeonDef.RecommendedOvr),
		UDim2.new(0, 120, 0, 26),
		UDim2.new(1, -224, 0, 2),
		14,
		Theme.GoldMuted,
		true,
		Enum.TextXAlignment.Right,
		Theme.FontMono
	)
	local dosBtn = MedievalKit.ForgedButton(right, "Dossier", UDim2.new(0, 96, 0, 28), UDim2.new(1, -96, 0, 0), { Variant = "Primary" })
	dosBtn.MouseButton1Click:Connect(function()
		if hooks and hooks.OpenDungeon then
			hooks.OpenDungeon(dungeonDef.Id)
		end
	end)

	-- Intel summary strip (single clean row — duplicate sub-tab bar removed; Row 2 Chrome switches Prep/Intel)
	local topoCount = #def.Topology
	local forkCount = 0
	for _, n in ipairs(def.Topology) do
		if #n.NextIds > 1 then
			forkCount += 1
		end
	end
	Theme.MakeLabel(
		right,
		string.format("Dmg: %s  |  %d Rooms (%d Forks)  |  Counters: %s", def.Scouting.PrimaryDamage, topoCount, forkCount, table.concat(def.Scouting.RecommendedCounters, "  •  ")),
		UDim2.new(1, -12, 0, 22),
		UDim2.new(0, 0, 0, 54),
		14,
		Theme.TextSecondary,
		false,
		Enum.TextXAlignment.Left,
		Theme.FontBody
	)

	-- Tab content scroll (strictly terminates 14px above bottom CTA divider — zero overlap!)
	local tabContent = Theme.MakeScrollList(right, UDim2.new(1, 0, 1, -144), UDim2.new(0, 0, 0, 82), 8)
	Theme.MakeFrame(right, UDim2.new(1, 0, 0, 1), UDim2.new(0, 0, 1, -56), Theme.Border, 0.25)

	local pickedIds: { string } = {}
	local ovrSum = 0
	for _, adv in ipairs(state.Roster) do
		if selectedParty[adv.Id] and not adv.AssignedExpeditionId and not adv.Injury then
			table.insert(pickedIds, adv.Id)
			ovrSum += (adv.ExactOverall or 0)
		else
			selectedParty[adv.Id] = nil
		end
	end
	local avgOvr = if #pickedIds > 0 then math.floor(ovrSum / #pickedIds + 0.5) else 0
	local diff = avgOvr - dungeonDef.RecommendedOvr
	local readLabel = if #pickedIds == 0 then "EMPTY"
		elseif diff >= 5 then "FAVORED"
		elseif diff >= -5 then "BALANCED"
		else "PERILOUS"
	local readCol = if #pickedIds == 0 then Theme.TextMuted
		elseif diff >= 5 then sem.Positive
		elseif diff >= -5 then sem.Gold
		else sem.Danger
	local readShape: Theme.BadgeShape = if diff >= 5 then "Circle" elseif diff >= -5 then "Diamond" else "Triangle"

	if activeTab == "Tactics" then
		local modeSec = Theme.MakeFrame(tabContent, UDim2.new(1, 0, 0, 96), nil, Theme.BgPanel, 1)
		modeSec.LayoutOrder = 1
		Theme.MakeLabel(modeSec, "RESOLUTION MODE", UDim2.new(0.5, 0, 0, 16), UDim2.new(0, 0, 0, 0), 13, Theme.GoldMuted, true)
		local liveBtn = Theme.MakeButton(modeSec, "Live 2D Tactical", UDim2.new(0.48, 0, 0, 34), UDim2.new(0, 0, 0, 22), if selectedMode == "Live" then sem.BtnInfo else Theme.BgCard, 13)
		local autoBtn = Theme.MakeButton(modeSec, "Auto-Resolve", UDim2.new(0.48, 0, 0, 34), UDim2.new(0.52, 0, 0, 22), if selectedMode == "Auto" then sem.BtnInfo else Theme.BgCard, 13)
		liveBtn.MouseButton1Click:Connect(function()
			selectedMode = "Live"
			DungeonsView.Render(container, StateStore.Get())
		end)
		autoBtn.MouseButton1Click:Connect(function()
			selectedMode = "Auto"
			DungeonsView.Render(container, StateStore.Get())
		end)

		local stanceSec = Theme.MakeFrame(tabContent, UDim2.new(1, 0, 0, 96), nil, Theme.BgPanel, 1)
		stanceSec.LayoutOrder = 2
		Theme.MakeLabel(stanceSec, "TACTICAL STANCE", UDim2.new(0.5, 0, 0, 16), UDim2.new(0, 0, 0, 0), 13, Theme.GoldMuted, true)
		local stances: { Types.ExpeditionStance } = { "Aggressive", "Balanced", "Cautious", "LootFocused" }
		for i, st in ipairs(stances) do
			local b = Theme.MakeButton(
				stanceSec,
				st,
				UDim2.new(0.24, -2, 0, 32),
				UDim2.new((i - 1) * 0.25, 0, 0, 22),
				if selectedStance == st then sem.BtnGold else Theme.BgCard,
				13
			)
			TooltipController.Bind(b, st .. " Stance", STANCE_INFO[st], "Squad Formation")
			b.MouseButton1Click:Connect(function()
				selectedStance = st
				DungeonsView.Render(container, StateStore.Get())
			end)
		end

		local retSec = Theme.MakeFrame(tabContent, UDim2.new(1, 0, 0, 70), nil, Theme.BgPanel, 1)
		retSec.LayoutOrder = 3
		Theme.MakeLabel(retSec, "AUTO-RETREAT HP%", UDim2.new(0.5, 0, 0, 16), UDim2.new(0, 0, 0, 0), 13, Theme.GoldMuted, true)
		for i, pct in ipairs({ 0, 20, 35, 50 }) do
			local rb = Theme.MakeButton(
				retSec,
				if pct == 0 then "Never" else tostring(pct) .. "%",
				UDim2.new(0.24, -2, 0, 28),
				UDim2.new((i - 1) * 0.25, 0, 0, 22),
				if retreatHpPct == pct then sem.BtnDanger else Theme.BgCard,
				13
			)
			rb.MouseButton1Click:Connect(function()
				retreatHpPct = pct
				DungeonsView.Render(container, StateStore.Get())
			end)
		end

		local pHdr = Theme.MakeFrame(tabContent, UDim2.new(1, 0, 0, 30), nil, Theme.BgPanel, 1)
		pHdr.LayoutOrder = 4
		Theme.MakeLabel(
			pHdr,
			string.format("PARTY %d/%d • AVG %d", #pickedIds, dungeonDef.MaxParty, avgOvr),
			UDim2.new(1, -278, 1, 0),
			nil,
			14,
			sem.Gold,
			true
		)
		Theme.MakeHeraldicBadge(pHdr, readLabel, readCol, UDim2.new(1, -270, 0.5, -12), UDim2.new(0, 108, 0, 24), readShape)

		local autoFillBtn = Theme.MakeButton(pHdr, "Auto-Fill", UDim2.new(0, 86, 0, 26), UDim2.new(1, -154, 0.5, -13), sem.BtnInfo, 13)
		autoFillBtn.MouseButton1Click:Connect(function()
			selectedParty = {}
			local avail: { Types.ScoutedAdventurerView } = {}
			for _, a in ipairs(state.Roster) do
				if not a.AssignedExpeditionId and not a.Injury then
					table.insert(avail, a)
				end
			end
			table.sort(avail, function(a, b)
				return (a.ExactOverall or 0) > (b.ExactOverall or 0)
			end)
			for i = 1, math.min(dungeonDef.MaxParty, #avail) do
				selectedParty[avail[i].Id] = true
				ensureFormation(avail[i])
			end
			DungeonsView.Render(container, StateStore.Get())
		end)

		local clearBtn = Theme.MakeButton(pHdr, "Clear", UDim2.new(0, 62, 0, 26), UDim2.new(1, -62, 0.5, -13), Theme.BtnNeutral, 13)
		clearBtn.MouseButton1Click:Connect(function()
			selectedParty = {}
			DungeonsView.Render(container, StateStore.Get())
		end)

		local fCount, bCount = countFormation()
		local formStrip = Theme.MakeFrame(tabContent, UDim2.new(1, 0, 0, 26), nil, Theme.BgInset, 0.1)
		formStrip.LayoutOrder = 4
		Theme.Corner(formStrip, 4)
		Theme.Stroke(formStrip, Theme.BorderGold, 1)
		Theme.MakeLabel(
			formStrip,
			string.format("FORMATION:  Frontline %d/2 (+8%% Mit & Threat)   •   Backline %d/2 (+10%% Mana Efficiency)", fCount, bCount),
			UDim2.new(1, -12, 1, 0),
			UDim2.new(0, 6, 0, 0),
			12,
			Theme.GoldBright,
			true,
			Enum.TextXAlignment.Center,
			Theme.FontMono
		)

		local partyContainer = Theme.MakeFrame(tabContent, UDim2.new(1, 0, 0, 0), nil, nil, 1)
		partyContainer.AutomaticSize = Enum.AutomaticSize.Y
		partyContainer.LayoutOrder = 5
		local pLayout = Instance.new("UIListLayout")
		pLayout.SortOrder = Enum.SortOrder.LayoutOrder
		pLayout.Padding = UDim.new(0, 6)
		pLayout.Parent = partyContainer

		for _, adv in ipairs(state.Roster) do
			local unavailable = (adv.AssignedExpeditionId ~= nil) or (adv.Injury ~= nil)
			local isPicked = (selectedParty[adv.Id] == true)
			local rowH = if isPicked then 92 else 46
			local btn = Theme.MakeButton(
				partyContainer,
				"",
				UDim2.new(1, 0, 0, rowH),
				nil,
				if unavailable then Color3.fromRGB(36, 26, 26) elseif isPicked then Color3.fromRGB(40, 74, 52) else Theme.BgCard,
				14,
				unavailable
			)
			local cDef = ClassesConfig[adv.ClassId]
			if not isPicked then
				Theme.MakeClassCrest(btn, adv.ClassId, cDef.AccentColor, 30, UDim2.new(0, 8, 0.5, -15))
			end
			local status = if adv.IsMercenary then " [MERC]"
				elseif adv.AssignedExpeditionId then " [DELVE]"
				elseif adv.Injury then " [INJ " .. tostring(adv.Injury.DaysRemaining) .. "d]"
				else ""
			if isPicked then
				ensurePlan(adv)
				local fRow = ensureFormation(adv)
				local top = Theme.MakeFrame(btn, UDim2.new(1, -16, 0, 32), UDim2.new(0, 8, 0, 6), Theme.BgInset, 0)
				Theme.Corner(top, 4)
				Theme.MakeClassCrest(top, adv.ClassId, cDef.AccentColor, 26, UDim2.new(0, 4, 0.5, -13))
				Theme.MakeLabel(
					top,
					adv.Name .. "  •  " .. adv.ClassId,
					UDim2.new(1, -276, 1, 0),
					UDim2.new(0, 36, 0, 0),
					14,
					Theme.TextPrimary,
					true,
					Enum.TextXAlignment.Left,
					Theme.FontUI
				)
				local formBtn = Theme.MakeButton(
					top,
					if fRow == "Front" then "FRONT" else "BACK",
					UDim2.new(0, 62, 0, 22),
					UDim2.new(1, -224, 0.5, -11),
					if fRow == "Front" then Theme.BtnEmber else sem.BtnBlue,
					12
				)
				formBtn.MouseButton1Click:Connect(function()
					local curF, curB = countFormation()
					if fRow == "Front" and curB < 2 then
						unitFormation[adv.Id] = "Back"
					elseif fRow == "Back" and curF < 2 then
						unitFormation[adv.Id] = "Front"
					end
					DungeonsView.Render(container, StateStore.Get(), "Prep", hooks)
				end)
				Theme.MakeLabel(
					top,
					"OVR " .. tostring(adv.ExactOverall or 0),
					UDim2.new(0, 68, 1, 0),
					UDim2.new(1, -156, 0, 0),
					13,
					sem.Gold,
					true,
					Enum.TextXAlignment.Right,
					Theme.FontMono
				)
				local selTag = Theme.MakeButton(top, "REMOVE", UDim2.new(0, 74, 0, 22), UDim2.new(1, -78, 0.5, -11), sem.BtnInfo, 12)
				selTag.MouseButton1Click:Connect(function()
					selectedParty[adv.Id] = nil
					DungeonsView.Render(container, StateStore.Get())
				end)
				local chipBar = Theme.MakeFrame(btn, UDim2.new(1, -16, 0, 44), UDim2.new(0, 8, 0, 40), Theme.BgInset, 0)
				Theme.Corner(chipBar, 4)
				Theme.Padding(chipBar, 6, 4)
				local plan = ensurePlan(adv)
				local roles = TacticsConfig.GetRolesForClass(adv.ClassId)
				local roleId = plan.RoleId
				local roleDef = TacticsConfig.GetRoleDef(roleId)
				local roleName = if roleDef then roleDef.Name else roleId
				local roleChip = Theme.MakeButton(chipBar, "Role: " .. roleName, UDim2.new(0.24, -4, 0, 28), UDim2.new(0, 0, 0.5, -14), Theme.BgCard, 12)
				TooltipController.Bind(roleChip, roleName, roleDef and (roleDef.Duty .. " · " .. roleDef.ShortDesc) or "", "Tactical Role")
				roleChip.MouseButton1Click:Connect(function()
					local nextRole: any = nil
					for i, r in ipairs(roles) do
						if r.Id == roleId then
							nextRole = roles[(i % #roles) + 1]
							break
						end
					end
					if not nextRole then
						nextRole = roles[1]
					end
					plan.RoleId = nextRole.Id
					DungeonsView.Render(container, StateStore.Get())
				end)
				local prios = TacticsConfig.Priorities
				local prioChip = Theme.MakeButton(chipBar, "Tgt: " .. plan.TargetPriority, UDim2.new(0.24, -4, 0, 28), UDim2.new(0.25, 0, 0.5, -14), Theme.BgCard, 12)
				TooltipController.Bind(prioChip, "Target Priority", "Prioritize " .. string.lower(plan.TargetPriority) .. " enemies.", "Targeting")
				prioChip.MouseButton1Click:Connect(function()
					local nextPrio = plan.TargetPriority
					for i, p in ipairs(prios) do
						if p.Id == plan.TargetPriority then
							nextPrio = prios[(i % #prios) + 1].Id
							break
						end
					end
					plan.TargetPriority = nextPrio
					DungeonsView.Render(container, StateStore.Get())
				end)
				local tempos = TacticsConfig.Tempos
				local tempoChip = Theme.MakeButton(chipBar, "Tempo: " .. plan.SkillTempo, UDim2.new(0.24, -4, 0, 28), UDim2.new(0.50, 0, 0.5, -14), Theme.BgCard, 12)
				TooltipController.Bind(tempoChip, "Skill Tempo", "Resource spending pace.", "Tempo")
				tempoChip.MouseButton1Click:Connect(function()
					local nextTempo = plan.SkillTempo
					for i, t in ipairs(tempos) do
						if t.Id == plan.SkillTempo then
							nextTempo = tempos[(i % #tempos) + 1].Id
							break
						end
					end
					plan.SkillTempo = nextTempo
					DungeonsView.Render(container, StateStore.Get())
				end)
				local gambits = TacticsConfig.Gambits
				local gmbLabel = plan.Gambit
				for _, g in ipairs(gambits) do
					if g.Id == plan.Gambit then
						gmbLabel = g.ShortLabel or g.Id
						break
					end
				end
				local gmChip = Theme.MakeButton(chipBar, "Gmb: " .. gmbLabel, UDim2.new(0.25, 0, 0, 28), UDim2.new(0.75, 0, 0.5, -14), Theme.BgCard, 12)
				TooltipController.Bind(gmChip, "Gambit", "Automatic combat behavior.", "Gambit")
				gmChip.MouseButton1Click:Connect(function()
					local nextGmb = plan.Gambit
					for i, g in ipairs(gambits) do
						if g.Id == plan.Gambit then
							nextGmb = gambits[(i % #gambits) + 1].Id
							break
						end
					end
					plan.Gambit = nextGmb
					DungeonsView.Render(container, StateStore.Get())
				end)
			else
				Theme.MakeLabel(
					btn,
					string.format("%s • %s%s", adv.Name, adv.ClassId, status),
					UDim2.new(0.68, -40, 1, 0),
					UDim2.new(0, 46, 0, 0),
					14,
					if unavailable then Theme.TextMuted else Theme.TextPrimary,
					isPicked
				)
				Theme.MakeLabel(
					btn,
					(if isPicked then "IN • " else "") .. "OVR " .. tostring(adv.ExactOverall or 0),
					UDim2.new(0.32, -10, 1, 0),
					UDim2.new(0.68, 0, 0, 0),
					14,
					if isPicked then sem.Positive else Theme.GoldMuted,
					true,
					Enum.TextXAlignment.Right,
					Theme.FontMono
				)
				if not unavailable then
					btn.MouseButton1Click:Connect(function()
						if #pickedIds < dungeonDef.MaxParty then
							selectedParty[adv.Id] = true
							DungeonsView.Render(container, StateStore.Get())
						end
					end)
				end
			end
		end
	end

	if activeTab == "Intel" then
		local topology = def.Topology
		local scouting = def.Scouting
		local totalRooms = #topology
		local forkCount = 0
		local roomCounts = { Skirmish = 0, Elite = 0, Hazard = 0, Treasure = 0 }
		for _, n in ipairs(topology) do
			if #n.NextIds > 1 then
				forkCount += 1
			end
			local key = n.Type :: any
			if roomCounts[key] ~= nil then
				roomCounts[key] += 1
			end
		end

		local rpCard = Theme.MakeOrnatePanel(tabContent, UDim2.new(1, 0, 0, 0), nil, Theme.BgCard, 0.02, false)
		rpCard.AutomaticSize = Enum.AutomaticSize.Y
		rpCard.LayoutOrder = 1
		Theme.Padding(rpCard, 12, 10)
		local rpLayout = Instance.new("UIListLayout")
		rpLayout.SortOrder = Enum.SortOrder.LayoutOrder
		rpLayout.Padding = UDim.new(0, 6)
		rpLayout.Parent = rpCard
		local rpHdr = Theme.MakeLabel(rpCard, "ROUTE PROFILE", UDim2.new(1, 0, 0, 18), nil, 14, Theme.GoldMuted, true)
		rpHdr.LayoutOrder = 1
		local rpMeta = Theme.MakeLabel(
			rpCard,
			string.format("Total Rooms: %d  •  Forks: %d  •  Skirmish: %d  •  Elite: %d  •  Hazard: %d  •  Treasure: %d",
				totalRooms, forkCount, roomCounts.Skirmish, roomCounts.Elite, roomCounts.Hazard, roomCounts.Treasure),
			UDim2.new(1, 0, 0, 0),
			nil,
			14,
			Theme.TextPrimary,
			false,
			Enum.TextXAlignment.Left,
			Theme.FontBody
		)
		rpMeta.AutomaticSize = Enum.AutomaticSize.Y
		rpMeta.TextWrapped = true
		rpMeta.LayoutOrder = 2
		local rpSum = Theme.MakeLabel(rpCard, scouting.Summary, UDim2.new(1, 0, 0, 0), nil, 14, Theme.TextSecondary, false, Enum.TextXAlignment.Left, Theme.FontBody)
		rpSum.AutomaticSize = Enum.AutomaticSize.Y
		rpSum.TextWrapped = true
		rpSum.LineHeight = 1.32
		rpSum.LayoutOrder = 3

		local bossCard = Theme.MakeOrnatePanel(tabContent, UDim2.new(1, 0, 0, 0), nil, Theme.BgCard, 0.02, false)
		bossCard.AutomaticSize = Enum.AutomaticSize.Y
		bossCard.LayoutOrder = 2
		Theme.Padding(bossCard, 10)
		local bLayout = Instance.new("UIListLayout")
		bLayout.Padding = UDim.new(0, 6)
		bLayout.SortOrder = Enum.SortOrder.LayoutOrder
		bLayout.Parent = bossCard
		local bHdr = Theme.MakeLabel(bossCard, "BOSS TELEGRAPH & COUNTER", UDim2.new(1, 0, 0, 18), nil, 13, Theme.GoldMuted, true)
		bHdr.LayoutOrder = 1
		local mech = scouting.BossMechanic
		local bTop = Theme.MakeFrame(bossCard, UDim2.new(1, 0, 0, 24), nil, nil, 1)
		bTop.LayoutOrder = 2
		Theme.MakeLabel(bTop, mech.Name, UDim2.new(1, -218, 1, 0), UDim2.new(0, 0, 0, 0), 15, Theme.TextPrimary, true, Enum.TextXAlignment.Left, Theme.FontDisplay)
		Theme.MakeHeraldicBadge(
			bTop,
			(if mech.IsAoE then "AoE" else "Single") .. " • " .. (if mech.Interruptible then "Interruptible" else "Uninterruptible"),
			sem.Info,
			UDim2.new(1, -210, 0.5, -11),
			UDim2.new(0, 210, 0, 22),
			"Diamond"
		)
		local bMeta = Theme.MakeLabel(bossCard, string.format("Telegraph: %s  |  Every %d rounds", mech.TelegraphName, mech.ChargeEveryRounds), UDim2.new(1, 0, 0, 18), nil, 12, Theme.TextMuted, false)
		bMeta.LayoutOrder = 3
		local bDesc = Theme.MakeLabel(bossCard, mech.Description, UDim2.new(1, 0, 0, 0), nil, 12, Theme.TextSecondary, false, Enum.TextXAlignment.Left, Theme.FontBody)
		bDesc.AutomaticSize = Enum.AutomaticSize.Y
		bDesc.TextWrapped = true
		bDesc.LayoutOrder = 4
		local ch = Theme.MakeFrame(bossCard, UDim2.new(1, 0, 0, 0), nil, Theme.BgParchment, 0)
		ch.AutomaticSize = Enum.AutomaticSize.Y
		ch.LayoutOrder = 5
		Theme.Corner(ch, 4)
		Theme.Stroke(ch, sem.Gold, 1)
		Theme.Padding(ch, 6, 4)
		local chLbl = Theme.MakeLabel(ch, "Counter: " .. mech.CounterHint, UDim2.new(1, 0, 0, 0), nil, 12, sem.Gold, true, Enum.TextXAlignment.Left, Theme.FontBody)
		chLbl.AutomaticSize = Enum.AutomaticSize.Y
		chLbl.TextWrapped = true

		Theme.MakeLabel(tabContent, "ENEMY ARCHETYPES", UDim2.new(1, 0, 0, 18), UDim2.new(0, 0, 0, 0), 13, Theme.GoldMuted, true).LayoutOrder = 3
		local archOrder = 10
		for _, e in ipairs(scouting.Enemies) do
			local eCard = Theme.MakeOrnatePanel(tabContent, UDim2.new(1, 0, 0, 0), nil, Theme.BgCard, 0.02, false)
			eCard.AutomaticSize = Enum.AutomaticSize.Y
			eCard.LayoutOrder = archOrder
			archOrder += 1
			Theme.Padding(eCard, 8)
			local eLayout = Instance.new("UIListLayout")
			eLayout.Padding = UDim.new(0, 4)
			eLayout.SortOrder = Enum.SortOrder.LayoutOrder
			eLayout.Parent = eCard

			local eHdr = Theme.MakeFrame(eCard, UDim2.new(1, 0, 0, 20), nil, nil, 1)
			eHdr.LayoutOrder = 1
			local archCol = if e.Archetype == "Brute" then sem.Danger elseif e.Archetype == "Caster" then sem.Info elseif e.Archetype == "Flanker" then sem.Gold else sem.Positive
			local badgeReserve = if e.CanCharge then 196 else 92
			Theme.MakeLabel(eHdr, e.Name, UDim2.new(1, -badgeReserve, 1, 0), UDim2.new(0, 0, 0, 0), 13, Theme.TextPrimary, true, Enum.TextXAlignment.Left, Theme.FontUI)
			Theme.MakeHeraldicBadge(eHdr, e.Archetype, archCol, UDim2.new(1, -82, 0.5, -9), UDim2.new(0, 82, 0, 18), "Square")
			if e.CanCharge then
				Theme.MakeHeraldicBadge(eHdr, "CHG: " .. (e.ChargeName or "Charge"), sem.Danger, UDim2.new(1, -190, 0.5, -9), UDim2.new(0, 102, 0, 18), "Triangle")
			end
			local eTrait = Theme.MakeLabel(eCard, e.Trait, UDim2.new(1, 0, 0, 16), nil, 11, Theme.TextMuted, false)
			eTrait.LayoutOrder = 2
			local eNote = Theme.MakeLabel(eCard, e.ThreatNote, UDim2.new(1, 0, 0, 0), nil, 11, Theme.TextSecondary, false)
			eNote.AutomaticSize = Enum.AutomaticSize.Y
			eNote.TextWrapped = true
			eNote.LayoutOrder = 3
		end

		local hzCard = Theme.MakeOrnatePanel(tabContent, UDim2.new(1, 0, 0, 0), nil, Theme.BgCard, 0.02, false)
		hzCard.AutomaticSize = Enum.AutomaticSize.Y
		hzCard.LayoutOrder = 400
		Theme.Padding(hzCard, 10)
		local hzLayout = Instance.new("UIListLayout")
		hzLayout.Padding = UDim.new(0, 5)
		hzLayout.SortOrder = Enum.SortOrder.LayoutOrder
		hzLayout.Parent = hzCard
		local hzHdr = Theme.MakeLabel(hzCard, "HAZARD & RECOMMENDED COUNTERS", UDim2.new(1, 0, 0, 18), nil, 13, Theme.GoldMuted, true)
		hzHdr.LayoutOrder = 1
		local hz = scouting.Hazard
		local hzTop = Theme.MakeFrame(hzCard, UDim2.new(1, 0, 0, 22), nil, nil, 1)
		hzTop.LayoutOrder = 2
		Theme.MakeLabel(hzTop, hz.Name, UDim2.new(1, -92, 1, 0), UDim2.new(0, 0, 0, 0), 14, Theme.TextPrimary, true, Enum.TextXAlignment.Left, Theme.FontUI)
		Theme.MakeHeraldicBadge(hzTop, hz.Severity, severityColor(hz.Severity), UDim2.new(1, -82, 0.5, -9), UDim2.new(0, 82, 0, 18), "Diamond")
		local hzHint = Theme.MakeLabel(hzCard, hz.MitigationHint, UDim2.new(1, 0, 0, 0), nil, 11, Theme.TextSecondary, false)
		hzHint.AutomaticSize = Enum.AutomaticSize.Y
		hzHint.TextWrapped = true
		hzHint.LayoutOrder = 3
		local hzCnt = Theme.MakeLabel(hzCard, "Counters: " .. table.concat(scouting.RecommendedCounters, "  •  "), UDim2.new(1, 0, 0, 0), nil, 11, sem.Info, false, Enum.TextXAlignment.Left, Theme.FontBody)
		hzCnt.AutomaticSize = Enum.AutomaticSize.Y
		hzCnt.TextWrapped = true
		hzCnt.LayoutOrder = 4
	end

	local squadsFull = #state.ActiveExpeditions >= state.Modifiers.MaxConcurrentSquads
	local tooSmall = #pickedIds < dungeonDef.MinParty
	local canDispatch = not squadsFull and not tooSmall
	local ctaText = if squadsFull then "MAX SQUADS DEPLOYED"
		elseif tooSmall then string.format("SELECT AT LEAST %d %s", dungeonDef.MinParty, if dungeonDef.MinParty == 1 then "HERO" else "HEROES")
		else string.format("DISPATCH %s (%d)", selectedMode:upper(), #pickedIds)

	local launchBtn = Theme.MakeButton(
		right,
		ctaText,
		UDim2.new(1, 0, 0, 48),
		UDim2.new(0, 0, 1, -48),
		if dungeonDef.IsMilestone then sem.BtnGold else sem.BtnPositive,
		15,
		not canDispatch
	)
	if canDispatch then
		launchBtn.MouseButton1Click:Connect(function()
			local ids: { string } = {}
			for id, v in pairs(selectedParty) do
				if v then table.insert(ids, id) end
			end
			local plans: { [string]: Types.UnitTacticPlan } = {}
			for _, id in ipairs(ids) do
				local p = unitPlans[id]
				if not p then
					for _, a in ipairs(state.Roster) do
						if a.Id == id then
							p = TacticsConfig.GetDefaultUnitPlan(a.ClassId)
							break
						end
					end
				end
				if p then
					plans[id] = p
				end
			end
			local formationOut: { [string]: Types.FormationRow } = {}
			for _, id in ipairs(ids) do
				formationOut[id] = unitFormation[id] or "Back"
			end
			local res = StateStore.Dispatch("LaunchExpedition", {
				DungeonId = dungeonDef.Id,
				PartyIds = ids,
				Tactics = {
					Stance = selectedStance,
					RetreatHpPct = retreatHpPct,
					Mode = selectedMode,
					UnitPlans = plans,
					Formation = formationOut,
				},
			})
			if res and res.Ok then
				selectedParty = {}
				unitFormation = {}
			end
		end)
	end
end

return DungeonsView

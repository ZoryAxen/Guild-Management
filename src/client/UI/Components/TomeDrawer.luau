--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Types = require(ReplicatedStorage.Shared.Types)
local ClassesConfig = require(ReplicatedStorage.Shared.Config.ClassesConfig)
local DungeonsConfig = require(ReplicatedStorage.Shared.Config.DungeonsConfig)
local StatCalculator = require(ReplicatedStorage.Shared.Util.StatCalculator)

local StateStore = require(script.Parent.Parent.Parent.Controllers.StateStore)
local SettingsStore = require(script.Parent.Parent.Parent.Controllers.SettingsStore)
local Theme = require(script.Parent.Parent.Theme)

export type SealEntry = {
	Id: string,
	Label: string,
	Kind: "Adventurer" | "Dungeon" | "Tab",
	TargetId: string,
}

export type DrawerHooks = {
	GetState: () -> Types.ClientStateSnapshot,
	OnNavigate: (tab: string, subTab: string?, extraId: string?) -> (),
	OnPinSeal: (seal: SealEntry) -> (),
	IsPinned: (sealId: string) -> boolean,
}

type DrawerMode = "Adventurer" | "Missive" | "Dungeon" | "Codex"

local TomeDrawer = {}

local backdrop: TextButton? = nil
local drawer: Frame? = nil
local kickerLbl: TextLabel? = nil
local titleLbl: TextLabel? = nil
local bodyScroll: ScrollingFrame? = nil
local mountedHooks: DrawerHooks? = nil

local isOpen = false
local currentMode: DrawerMode? = nil
local currentTargetId: string? = nil
local pickerSlot: Types.EquipmentSlot? = nil
local renewYears = 2

local function findAdventurer(state: Types.ClientStateSnapshot, advId: string): Types.ScoutedAdventurerView?
	for _, a in ipairs(state.Roster) do
		if a.Id == advId then
			return a
		end
	end
	return nil
end

local function findInboxEvent(state: Types.ClientStateSnapshot, eventId: string): Types.InboxEvent?
	for _, ev in ipairs(state.Inbox) do
		if ev.Id == eventId then
			return ev
		end
	end
	return nil
end

local function findItem(state: Types.ClientStateSnapshot, itemId: string?): Types.ItemData?
	if not itemId then return nil end
	for _, it in ipairs(state.Inventory) do
		if it.Id == itemId then
			return it
		end
	end
	return nil
end

local function findDungeon(dungeonId: string): any?
	for _, d in ipairs(DungeonsConfig.List) do
		if d.Id == dungeonId then
			return d
		end
	end
	return nil
end

local function makeSectionHeader(parent: Instance, text: string, order: number)
	local lbl = Theme.MakeLabel(
		parent,
		text,
		UDim2.new(1, 0, 0, 20),
		nil,
		14,
		Theme.Gold,
		true,
		Enum.TextXAlignment.Left,
		Theme.FontDisplay
	)
	lbl.LayoutOrder = order
end

local function renderAdventurer(scroll: ScrollingFrame, state: Types.ClientStateSnapshot, advId: string)
	local hooks = mountedHooks
	local sem = Theme.GetSemantic()
	local adv = findAdventurer(state, advId)
	if not adv then
		Theme.MakeLabel(scroll, "Adventurer is no longer in the guild roster.", UDim2.new(1, 0, 0, 24), nil, 14, Theme.TextMuted, false)
		return
	end
	if kickerLbl then kickerLbl.Text = "ADVENTURER TOME DOSSIER" end
	if titleLbl then titleLbl.Text = adv.Name .. "  •  " .. adv.ClassId end

	local cDef = ClassesConfig[adv.ClassId]
	local classCol = if cDef then cDef.AccentColor else Theme.Gold

	-- Summary Card
	local hero = Theme.MakeFrame(scroll, UDim2.new(1, 0, 0, 86), nil, Theme.BgCard, 0)
	hero.LayoutOrder = 1
	Theme.Corner(hero, 6)
	Theme.Stroke(hero, Theme.BorderGold, 1)
	Theme.Padding(hero, 10)
	Theme.MakeClassCrest(hero, adv.ClassId, classCol, 46, UDim2.new(0, 0, 0.5, -23))

	local statusText = if adv.IsMercenary then "MERCENARY"
		elseif adv.AssignedExpeditionId then "DELVING"
		elseif adv.Injury then "INJURED " .. tostring(adv.Injury.DaysRemaining) .. "d"
		else "READY"
	local statusCol = if adv.Injury then sem.Danger elseif adv.AssignedExpeditionId then sem.Info elseif adv.IsMercenary then Theme.Gold else sem.Positive

	Theme.MakeLabel(hero, adv.Name, UDim2.new(1, -138, 0, 22), UDim2.new(0, 56, 0, 4), 16, Theme.TextPrimary, true, Enum.TextXAlignment.Left, Theme.FontDisplay)
	Theme.MakeLabel(hero, string.format("Lv %d %s  •  Age %d  •  %s", adv.Level, adv.ClassId, adv.Age, statusText), UDim2.new(1, -138, 0, 18), UDim2.new(0, 56, 0, 26), 14, statusCol, false, Enum.TextXAlignment.Left, Theme.FontUI)
	Theme.MakeLabel(hero, string.format("Vitality %d%%  •  Morale %d%%  •  Fame %d", adv.Condition, adv.Morale, adv.Fame), UDim2.new(1, -56, 0, 18), UDim2.new(0, 56, 0, 46), 14, Theme.TextSecondary, false, Enum.TextXAlignment.Left, Theme.FontMono)

	-- Pure letter-grade Potential & OVR right badges
	Theme.MakeGradeCrest(hero, adv.ExactPotential or "?", UDim2.new(1, -74, 0, 6), 30)
	local ovrBox = Theme.MakeFrame(hero, UDim2.new(0, 38, 0, 30), UDim2.new(1, -38, 0, 6), Theme.BgInset, 0)
	Theme.Corner(ovrBox, 5)
	Theme.Stroke(ovrBox, Theme.BorderGold, 1.2)
	Theme.MakeLabel(ovrBox, tostring(adv.ExactOverall or 0), UDim2.new(1, 0, 1, 0), nil, 16, Theme.GoldBright, true, Enum.TextXAlignment.Center, Theme.FontMono)

	-- Action Bar (Pin Seal + Send on Delve)
	local actRow = Theme.MakeFrame(scroll, UDim2.new(1, 0, 0, 36), nil, Theme.BgPanel, 1)
	actRow.LayoutOrder = 2
	local sealId = "adv_" .. adv.Id
	local pinned = hooks and hooks.IsPinned(sealId) or false
	local pinBtn = Theme.MakeButton(actRow, if pinned then "Unpin Seal" else "Pin Seal", UDim2.new(0.49, -2, 1, 0), UDim2.new(0, 0, 0, 0), if pinned then sem.BtnGold else Theme.BtnNeutral, 14)
	pinBtn.MouseButton1Click:Connect(function()
		if hooks then
			hooks.OnPinSeal({
				Id = sealId,
				Label = string.split(adv.Name, " ")[1] .. " (" .. adv.ClassId .. ")",
				Kind = "Adventurer",
				TargetId = adv.Id,
			})
			TomeDrawer.Refresh(hooks.GetState())
		end
	end)
	local delveBtn = Theme.MakeButton(actRow, "Send on Delve", UDim2.new(0.49, -2, 1, 0), UDim2.new(0.51, 2, 0, 0), sem.BtnBlue, 14)
	delveBtn.MouseButton1Click:Connect(function()
		TomeDrawer.Close()
		if hooks then hooks.OnNavigate("Expeditions", "Prep", nil) end
	end)

	-- Core Stats (1–99)
	makeSectionHeader(scroll, "CORE ATTRIBUTES (1–99)", 3)
	local statGrid = Theme.MakeFrame(scroll, UDim2.new(1, 0, 0, 108), nil, Theme.BgPanel, 1)
	statGrid.LayoutOrder = 4
	local keys: { Types.CoreStatKey } = { "STR", "DEX", "INT", "VIT", "WIS", "LCK" }
	for i, k in ipairs(keys) do
		local col = (i - 1) % 2
		local row = math.floor((i - 1) / 2)
		local val = if adv.ExactStats then (adv.ExactStats :: any)[k] else 0
		local isKey = cDef and cDef.Weights and ((cDef.Weights :: any)[k] >= 0.20)
		local cell = Theme.MakeFrame(statGrid, UDim2.new(0.49, -2, 0, 32), UDim2.new(col * 0.51, 0, 0, row * 36), Theme.BgInset, 0)
		Theme.Corner(cell, 5)
		Theme.Stroke(cell, if isKey then Theme.BorderGold else Theme.Border, if isKey then 1.3 else 1)
		Theme.MakeLabel(cell, k, UDim2.new(0.5, 0, 1, 0), UDim2.new(0, 10, 0, 0), 14, if isKey then Theme.Gold else Theme.TextMuted, true, Enum.TextXAlignment.Left, Theme.FontUI)
		local valCol = if val >= 75 then Theme.ArcaneBright elseif val >= 55 then Theme.GoldBright else Theme.TextSecondary
		Theme.MakeLabel(cell, tostring(val), UDim2.new(0.5, -10, 1, 0), UDim2.new(0.5, 0, 0, 0), 15, valCol, true, Enum.TextXAlignment.Right, Theme.FontMono)
	end

	-- Mental Stats, Traits & Skills
	makeSectionHeader(scroll, "MIND, TRAITS & SKILLS", 5)
	local infoCard = Theme.MakeFrame(scroll, UDim2.new(1, 0, 0, 0), nil, Theme.BgInset, 0)
	infoCard.AutomaticSize = Enum.AutomaticSize.Y
	infoCard.LayoutOrder = 6
	Theme.Corner(infoCard, 6)
	Theme.Stroke(infoCard, Theme.Border, 1)
	Theme.Padding(infoCard, 10)
	local icLayout = Instance.new("UIListLayout")
	icLayout.Padding = UDim.new(0, 5)
	icLayout.SortOrder = Enum.SortOrder.LayoutOrder
	icLayout.Parent = infoCard

	if adv.MentalStats then
		local mLbl = Theme.MakeLabel(infoCard, string.format("Bravery %d/20  •  Tactics %d/20  •  Composure %d/20", adv.MentalStats.Bravery, adv.MentalStats.Tactics, adv.MentalStats.Composure), UDim2.new(1, 0, 0, 20), nil, 14, Theme.TextSecondary, false, Enum.TextXAlignment.Left, Theme.FontMono)
		mLbl.LayoutOrder = 1
	else
		local mLbl = Theme.MakeLabel(infoCard, "Mentals: Veiled (run 1–2 delves or spar in Training Grounds)", UDim2.new(1, 0, 0, 20), nil, 13, Theme.TextMuted, false)
		mLbl.LayoutOrder = 1
	end
	if adv.MentalWarnings and #adv.MentalWarnings > 0 then
		local wLbl = Theme.MakeLabel(infoCard, "Temperament: " .. table.concat(adv.MentalWarnings, "  •  "), UDim2.new(1, 0, 0, 0), nil, 13, Theme.Ember, true)
		wLbl.AutomaticSize = Enum.AutomaticSize.Y
		wLbl.TextWrapped = true
		wLbl.LayoutOrder = 1
	end
	local tenure = math.max(1, state.CurrentDay - (adv.JoinedDay or 1))
	local scarsTxt = if adv.Scars and #adv.Scars > 0 then table.concat(adv.Scars, ", ") else "None"
	local idLbl = Theme.MakeLabel(infoCard, string.format("Tenure: %dd  •  Kills: %d  •  Clutch Saves: %d  •  Scars: %s", tenure, adv.KillCount or 0, adv.ClutchSaves or 0, scarsTxt), UDim2.new(1, 0, 0, 0), nil, 13, Theme.TextSecondary, false)
	idLbl.AutomaticSize = Enum.AutomaticSize.Y
	idLbl.TextWrapped = true
	idLbl.LayoutOrder = 1
	if adv.Bonds and #adv.Bonds > 0 then
		local bp: { string } = {}
		for _, b in ipairs(adv.Bonds) do
			table.insert(bp, string.format("%s (%s Lv%d)", b.PartnerName, b.Kind, b.Level))
		end
		local bLbl = Theme.MakeLabel(infoCard, "Bonds: " .. table.concat(bp, " • "), UDim2.new(1, 0, 0, 0), nil, 13, Theme.Frost, false)
		bLbl.AutomaticSize = Enum.AutomaticSize.Y
		bLbl.TextWrapped = true
		bLbl.LayoutOrder = 1
	end
	local traitsStr = if adv.HiddenTraits and #adv.HiddenTraits > 0 then table.concat(adv.HiddenTraits, "  •  ") else "None revealed"
	local tLbl = Theme.MakeLabel(infoCard, "Traits: " .. traitsStr, UDim2.new(1, 0, 0, 0), nil, 14, Theme.GoldMuted, true)
	tLbl.AutomaticSize = Enum.AutomaticSize.Y
	tLbl.TextWrapped = true
	tLbl.LayoutOrder = 2

	if adv.PassiveName then
		local pLbl = Theme.MakeLabel(infoCard, "Passive: " .. adv.PassiveName .. " — " .. (adv.PassiveDescription or ""), UDim2.new(1, 0, 0, 0), nil, 14, Theme.TextPrimary, false)
		pLbl.AutomaticSize = Enum.AutomaticSize.Y
		pLbl.TextWrapped = true
		pLbl.LayoutOrder = 3
	end
	local skills = adv.ActiveSkills or {}
	local skillText = "Skills: " .. table.concat(skills, ", ")
	if adv.LegendarySkill then
		skillText = skillText .. "  |  LEGENDARY: " .. adv.LegendarySkill
	end
	local sLbl = Theme.MakeLabel(infoCard, skillText, UDim2.new(1, 0, 0, 0), nil, 14, Theme.ArcaneBright, false)
	sLbl.AutomaticSize = Enum.AutomaticSize.Y
	sLbl.TextWrapped = true
	sLbl.LayoutOrder = 4

	-- Equipment Loadout (Weapon / Armor / Artifact)
	makeSectionHeader(scroll, "EQUIPMENT LOADOUT", 7)
	local eqSlots: { Types.EquipmentSlot } = { "Weapon", "Armor", "Artifact" }
	for idx, slot in ipairs(eqSlots) do
		local itemId = (adv.Equipment :: any)[slot]
		local item = findItem(state, itemId)
		local row = Theme.MakeFrame(scroll, UDim2.new(1, 0, 0, 44), nil, Theme.BgCard, 0)
		row.LayoutOrder = 7 + idx
		Theme.Corner(row, 5)
		Theme.Stroke(row, if item then Theme.BorderGold else Theme.Border, 1)
		Theme.Padding(row, 8, 4)

		Theme.MakeLabel(row, slot:upper(), UDim2.new(0, 74, 1, 0), UDim2.new(0, 0, 0, 0), 14, Theme.GoldMuted, true, Enum.TextXAlignment.Left, Theme.FontUI)
		Theme.MakeLabel(row, if item then item.Name else "Empty", UDim2.new(1, -214, 1, 0), UDim2.new(0, 76, 0, 0), 14, if item then Theme.TextPrimary else Theme.TextMuted, item ~= nil)

		if not adv.AssignedExpeditionId then
			local chgBtn = Theme.MakeButton(row, if pickerSlot == slot then "Close" else "Swap", UDim2.new(0, 62, 0, 28), UDim2.new(1, -130, 0.5, -14), Theme.BtnNeutral, 14)
			chgBtn.MouseButton1Click:Connect(function()
				pickerSlot = if pickerSlot == slot then nil else slot
				TomeDrawer.Refresh(StateStore.Get())
			end)
			if item then
				local unBtn = Theme.MakeButton(row, "Off", UDim2.new(0, 58, 0, 28), UDim2.new(1, -60, 0.5, -14), sem.BtnDanger, 14)
				unBtn.MouseButton1Click:Connect(function()
					StateStore.Dispatch("UnequipSlot", { AdvId = adv.Id, Slot = slot })
				end)
			end
		end

		if pickerSlot == slot and not adv.AssignedExpeditionId then
			local foundAny = false
			for _, invItem in ipairs(state.Inventory) do
				if invItem.Slot == slot and invItem.Id ~= itemId then
					foundAny = true
					local opt = Theme.MakeFrame(scroll, UDim2.new(1, -12, 0, 38), nil, Theme.BgInset, 0)
					opt.LayoutOrder = 12
					Theme.Corner(opt, 4)
					Theme.Stroke(opt, Theme.BorderLight, 1)
					Theme.Padding(opt, 8, 2)
					Theme.MakeLabel(opt, invItem.Name .. " (" .. invItem.Rarity .. ")", UDim2.new(1, -84, 1, 0), nil, 14, Theme.TextPrimary, false)
					local eqBtn = Theme.MakeButton(opt, "Equip", UDim2.new(0, 72, 0, 26), UDim2.new(1, -72, 0.5, -13), sem.BtnPositive, 14)
					eqBtn.MouseButton1Click:Connect(function()
						pickerSlot = nil
						StateStore.Dispatch("EquipItem", { AdvId = adv.Id, ItemId = invItem.Id })
					end)
				end
			end
			if not foundAny then
				local empty = Theme.MakeLabel(scroll, "No other " .. slot .. " items in vault.", UDim2.new(1, 0, 0, 22), nil, 14, Theme.TextMuted, false)
				empty.LayoutOrder = 12
			end
		end
	end

	-- Contract & Transfer Controls (non-mercenaries)
	if not adv.IsMercenary then
		makeSectionHeader(scroll, "CONTRACT & VALUATION", 20)
		local conCard = Theme.MakeFrame(scroll, UDim2.new(1, 0, 0, 96), nil, Theme.BgCard, 0)
		conCard.LayoutOrder = 21
		Theme.Corner(conCard, 6)
		Theme.Stroke(conCard, Theme.Border, 1)
		Theme.Padding(conCard, 10, 8)
		Theme.MakeLabel(
			conCard,
			string.format("Wage: %s/wk  •  %d yr left  •  Val: %s", StatCalculator.FormatGold(adv.Contract.WeeklyWage), adv.Contract.YearsRemaining, StatCalculator.FormatGold(adv.Valuation)),
			UDim2.new(1, 0, 0, 22),
			nil,
			14,
			Theme.TextPrimary,
			false,
			Enum.TextXAlignment.Left,
			Theme.FontMono
		)
		local yrBtn = Theme.MakeButton(conCard, tostring(renewYears) .. " yr", UDim2.new(0, 68, 0, 34), UDim2.new(0, 0, 0, 34), Theme.BtnNeutral, 14)
		yrBtn.MouseButton1Click:Connect(function()
			renewYears = (renewYears % 5) + 1
			TomeDrawer.Refresh(StateStore.Get())
		end)
		local renBtn = Theme.MakeButton(conCard, "Renew", UDim2.new(0.42, -4, 0, 34), UDim2.new(0, 74, 0, 34), sem.BtnPositive, 14)
		renBtn.MouseButton1Click:Connect(function()
			StateStore.Dispatch("RenewContract", { AdvId = adv.Id, Years = renewYears })
		end)
		local listLabel = if adv.TransferListed then "Unlist" else "List Sale"
		local listBtn = Theme.MakeButton(conCard, listLabel, UDim2.new(0.36, 0, 0, 34), UDim2.new(0.64, 0, 0, 34), if adv.TransferListed then sem.BtnDanger else sem.BtnGold, 14)
		listBtn.MouseButton1Click:Connect(function()
			StateStore.Dispatch("TransferList", { AdvId = adv.Id })
		end)
	end
end

local function renderMissive(scroll: ScrollingFrame, state: Types.ClientStateSnapshot, eventId: string)
	local hooks = mountedHooks
	local sem = Theme.GetSemantic()
	local ev = findInboxEvent(state, eventId)
	if not ev then
		Theme.MakeLabel(scroll, "Missive not found.", UDim2.new(1, 0, 0, 24), nil, 14, Theme.TextMuted, false)
		return
	end
	if kickerLbl then kickerLbl.Text = "GUILDHALL MISSIVE  •  " .. ev.Category:upper() end
	if titleLbl then titleLbl.Text = ev.Title end

	local meta = Theme.MakeLabel(scroll, StatCalculator.FormatDate(ev.Day), UDim2.new(1, 0, 0, 20), nil, 14, Theme.GoldMuted, false, Enum.TextXAlignment.Left, Theme.FontMono)
	meta.LayoutOrder = 1

	local bodyBox = Theme.MakeFrame(scroll, UDim2.new(1, 0, 0, 0), nil, Theme.BgInset, 0)
	bodyBox.AutomaticSize = Enum.AutomaticSize.Y
	bodyBox.LayoutOrder = 2
	Theme.Corner(bodyBox, 6)
	Theme.Stroke(bodyBox, Theme.Border, 1)
	Theme.Padding(bodyBox, 12)
	local bLbl = Theme.MakeLabel(bodyBox, ev.Body, UDim2.new(1, 0, 0, 0), nil, 14, Theme.TextPrimary, false)
	bLbl.AutomaticSize = Enum.AutomaticSize.Y
	bLbl.TextWrapped = true

	if ev.RequiresResponse and not ev.Resolved and ev.Choices then
		makeSectionHeader(scroll, "DECREE RESPONSE", 3)
		for i, ch in ipairs(ev.Choices) do
			local btn = Theme.MakeButton(scroll, ch.Label, UDim2.new(1, 0, 0, 40), nil, if i == 1 then sem.BtnGold else Theme.BtnNeutral, 14)
			btn.LayoutOrder = 3 + i
			btn.MouseButton1Click:Connect(function()
				StateStore.Dispatch("ResolveInbox", { EventId = ev.Id, ChoiceId = ch.Id })
			end)
		end
	end

	if ev.Report then
		makeSectionHeader(scroll, "EXPEDITION SUMMARY", 10)
		local rCard = Theme.MakeFrame(scroll, UDim2.new(1, 0, 0, 72), nil, Theme.BgCard, 0)
		rCard.LayoutOrder = 11
		Theme.Corner(rCard, 6)
		Theme.Stroke(rCard, Theme.BorderGold, 1)
		Theme.Padding(rCard, 10)
		Theme.MakeLabel(
			rCard,
			string.format("%s — %s\n+%s  •  +%d XP  •  %d Items", ev.Report.DungeonName, ev.Report.Outcome:upper(), StatCalculator.FormatGold(ev.Report.GoldEarned), ev.Report.XpPerHero, #ev.Report.LootItems),
			UDim2.new(1, 0, 1, 0),
			nil,
			14,
			Theme.TextPrimary,
			false
		)
		local openBtn = Theme.MakeButton(scroll, "Open Full Data Hub in Inbox", UDim2.new(1, 0, 0, 40), nil, sem.BtnBlue, 14)
		openBtn.LayoutOrder = 12
		openBtn.MouseButton1Click:Connect(function()
			TomeDrawer.Close()
			if hooks then hooks.OnNavigate("Portal", "Inbox", ev.Id) end
		end)
	end
end

local function renderDungeon(scroll: ScrollingFrame, dungeonId: string)
	local hooks = mountedHooks
	local sem = Theme.GetSemantic()
	local d = findDungeon(dungeonId)
	if not d then
		Theme.MakeLabel(scroll, "Dungeon dossier unavailable.", UDim2.new(1, 0, 0, 24), nil, 14, Theme.TextMuted, false)
		return
	end
	if kickerLbl then kickerLbl.Text = "SCOUT CARTOGRAPHY DOSSIER" end
	if titleLbl then titleLbl.Text = d.Name end

	local topRow = Theme.MakeFrame(scroll, UDim2.new(1, 0, 0, 36), nil, Theme.BgPanel, 1)
	topRow.LayoutOrder = 1
	local sealId = "dng_" .. d.Id
	local pinned = hooks and hooks.IsPinned(sealId) or false
	local pinBtn = Theme.MakeButton(topRow, if pinned then "Unpin Seal" else "Pin Seal", UDim2.new(0.49, -2, 1, 0), nil, if pinned then sem.BtnGold else Theme.BtnNeutral, 14)
	pinBtn.MouseButton1Click:Connect(function()
		if hooks then
			hooks.OnPinSeal({ Id = sealId, Label = d.Name, Kind = "Dungeon", TargetId = d.Id })
			TomeDrawer.Refresh(hooks.GetState())
		end
	end)
	local goBtn = Theme.MakeButton(topRow, "Assemble Squad", UDim2.new(0.49, -2, 1, 0), UDim2.new(0.51, 2, 0, 0), sem.BtnPositive, 14)
	goBtn.MouseButton1Click:Connect(function()
		TomeDrawer.Close()
		if hooks then hooks.OnNavigate("Expeditions", "Prep", d.Id) end
	end)

	local info = Theme.MakeFrame(scroll, UDim2.new(1, 0, 0, 0), nil, Theme.BgInset, 0)
	info.AutomaticSize = Enum.AutomaticSize.Y
	info.LayoutOrder = 2
	Theme.Corner(info, 6)
	Theme.Stroke(info, Theme.BorderGold, 1)
	Theme.Padding(info, 10)
	local il = Instance.new("UIListLayout")
	il.Padding = UDim.new(0, 4)
	il.Parent = info
	Theme.MakeLabel(info, string.format("Tier %d  •  Rec. OVR %d  •  %d day(s)  •  Bounty %s", d.Tier, d.RecommendedOvr, d.DurationDays, StatCalculator.FormatGold(d.BaseGoldReward)), UDim2.new(1, 0, 0, 20), nil, 14, Theme.GoldBright, true, Enum.TextXAlignment.Left, Theme.FontMono)
	local descLbl = Theme.MakeLabel(info, d.Description, UDim2.new(1, 0, 0, 0), nil, 14, Theme.TextSecondary, false)
	descLbl.AutomaticSize = Enum.AutomaticSize.Y
	descLbl.TextWrapped = true

	if d.Scouting and d.Scouting.BossMechanic then
		local bm = d.Scouting.BossMechanic
		makeSectionHeader(scroll, "BOSS TELEGRAPH: " .. d.BossName:upper(), 3)
		local bCard = Theme.MakeFrame(scroll, UDim2.new(1, 0, 0, 0), nil, Theme.BgCard, 0)
		bCard.AutomaticSize = Enum.AutomaticSize.Y
		bCard.LayoutOrder = 4
		Theme.Corner(bCard, 6)
		Theme.Stroke(bCard, Theme.Border, 1)
		Theme.Padding(bCard, 10)
		local bl = Instance.new("UIListLayout")
		bl.Padding = UDim.new(0, 4)
		bl.Parent = bCard
		Theme.MakeLabel(bCard, string.format("%s — Every %d rounds (%s)", bm.Name, bm.ChargeEveryRounds, if bm.Interruptible then "Interruptible" else "Uninterruptible"), UDim2.new(1, 0, 0, 20), nil, 14, Theme.AccentRed, true)
		local bd = Theme.MakeLabel(bCard, bm.Description, UDim2.new(1, 0, 0, 0), nil, 14, Theme.TextSecondary, false)
		bd.AutomaticSize = Enum.AutomaticSize.Y
		bd.TextWrapped = true
		local bc = Theme.MakeLabel(bCard, "Counter: " .. bm.CounterHint, UDim2.new(1, 0, 0, 0), nil, 14, Theme.Gold, true)
		bc.AutomaticSize = Enum.AutomaticSize.Y
		bc.TextWrapped = true
	end

	if d.Scouting and d.Scouting.Enemies then
		makeSectionHeader(scroll, "ENEMY ARCHETYPES", 5)
		for i, e in ipairs(d.Scouting.Enemies) do
			local ec = Theme.MakeFrame(scroll, UDim2.new(1, 0, 0, 0), nil, Theme.BgInset, 0)
			ec.AutomaticSize = Enum.AutomaticSize.Y
			ec.LayoutOrder = 5 + i
			Theme.Corner(ec, 5)
			Theme.Stroke(ec, Theme.Border, 1)
			Theme.Padding(ec, 8)
			local el = Instance.new("UIListLayout")
			el.Padding = UDim.new(0, 2)
			el.Parent = ec
			Theme.MakeLabel(ec, e.Name .. " [" .. e.Archetype .. "]", UDim2.new(1, 0, 0, 20), nil, 14, Theme.TextPrimary, true)
			local en = Theme.MakeLabel(ec, e.ThreatNote, UDim2.new(1, 0, 0, 0), nil, 14, Theme.TextSecondary, false)
			en.AutomaticSize = Enum.AutomaticSize.Y
			en.TextWrapped = true
		end
	end
end

local function renderCodex(scroll: ScrollingFrame)
	if kickerLbl then kickerLbl.Text = "GUILDPEDIA TOME" end
	if titleLbl then titleLbl.Text = "Guildmaster Reference" end

	local sections = {
		{
			Title = "1. Overall Rating & Potential",
			Body = "Each of the 7 classes (Tank, Warrior, Mage, Cleric, Ranger, Summoner, Bard) weights the 6 Core Stats (STR, DEX, INT, VIT, WIS, LCK) differently to compute OVR (1–99). Potential grades (D–S) reflect ceiling and Legendary Skill awakening odds.",
		},
		{
			Title = "2. Server-Enforced Fog-of-War",
			Body = "Unscouted market candidates hide exact stats behind ranges. Clarity increases with Scouting Bureau level, Master Scout staff, and daily scouting: 45% Mental Stats, 65% Skills & Passive, 72% Potential, 80% Exact Stats, 85% Hidden Traits.",
		},
		{
			Title = "3. Tactical Combat & Gambits",
			Body = "Assign each hero a Role, Target Priority, Skill Tempo (Conserve / Balanced / Unleash), and Gambit (EmergencyHeal55, InterruptCaster, GuardLowestAlly, SaveBurstForBoss). Live mode lets you switch stances, speed, flasks, and fork paths mid-delve.",
		},
		{
			Title = "4. Estate, Economy & Years/Days",
			Body = "The solo guild career runs in Years & Days (7 days/week, 120 days/year). Weekly ledgers settle wages, upkeep, and Treasury income. Upgrade Quarters, Training Grounds, Infirmary, Scouting Bureau, and Treasury up to Level 5.",
		},
		{
			Title = "5. Day 120 Calamity & War Ledger",
			Body = "Every 120 days a Calamity Lord marches against the guild. Track its 3 Boss Aspects on the War Ledger, launch Sabotage quests to neutralize them, and fight the 2-Stage Relay Gauntlet with a Bench Swap Window. Winning unlocks Off-Season and Year N+1 escalating Calamities.",
		},
	}

	for i, s in ipairs(sections) do
		local card = Theme.MakeFrame(scroll, UDim2.new(1, 0, 0, 0), nil, Theme.BgCard, 0)
		card.AutomaticSize = Enum.AutomaticSize.Y
		card.LayoutOrder = i
		Theme.Corner(card, 6)
		Theme.Stroke(card, Theme.Border, 1)
		Theme.Padding(card, 12)
		local cl = Instance.new("UIListLayout")
		cl.Padding = UDim.new(0, 4)
		cl.Parent = card
		Theme.MakeLabel(card, s.Title, UDim2.new(1, 0, 0, 22), nil, 15, Theme.Gold, true, Enum.TextXAlignment.Left, Theme.FontDisplay)
		local body = Theme.MakeLabel(card, s.Body, UDim2.new(1, 0, 0, 0), nil, 14, Theme.TextSecondary, false)
		body.AutomaticSize = Enum.AutomaticSize.Y
		body.TextWrapped = true
	end
end

function TomeDrawer.Refresh(state: Types.ClientStateSnapshot)
	if not isOpen or not bodyScroll then return end
	Theme.ClearChildren(bodyScroll)
	if currentMode == "Adventurer" and currentTargetId then
		renderAdventurer(bodyScroll, state, currentTargetId)
	elseif currentMode == "Missive" and currentTargetId then
		renderMissive(bodyScroll, state, currentTargetId)
	elseif currentMode == "Dungeon" and currentTargetId then
		renderDungeon(bodyScroll, currentTargetId)
	elseif currentMode == "Codex" then
		renderCodex(bodyScroll)
	end
end

local function showDrawer()
	if not backdrop or not drawer then return end
	isOpen = true
	backdrop.Visible = true
	local hooks = mountedHooks
	if hooks then
		TomeDrawer.Refresh(hooks.GetState())
	end
	if SettingsStore.Get().ReduceMotion then
		drawer.Position = UDim2.new(1, -470, 0, 0)
	else
		drawer.Position = UDim2.new(1, 20, 0, 0)
		TweenService:Create(
			drawer,
			TweenInfo.new(0.16, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
			{ Position = UDim2.new(1, -470, 0, 0) }
		):Play()
	end
end

function TomeDrawer.Close()
	if not isOpen or not backdrop then return end
	isOpen = false
	pickerSlot = nil
	backdrop.Visible = false
end

function TomeDrawer.IsOpen(): boolean
	return isOpen
end

function TomeDrawer.OpenAdventurer(advId: string)
	pickerSlot = nil
	currentMode = "Adventurer"
	currentTargetId = advId
	showDrawer()
end

function TomeDrawer.OpenMissive(eventId: string)
	currentMode = "Missive"
	currentTargetId = eventId
	if mountedHooks then
		local ev = findInboxEvent(mountedHooks.GetState(), eventId)
		if ev and not ev.Read then
			StateStore.Dispatch("MarkInboxRead", { EventId = eventId })
		end
	end
	showDrawer()
end

function TomeDrawer.OpenDungeon(dungeonId: string)
	currentMode = "Dungeon"
	currentTargetId = dungeonId
	showDrawer()
end

function TomeDrawer.OpenCodex()
	currentMode = "Codex"
	currentTargetId = nil
	showDrawer()
end

function TomeDrawer.Mount(parent: Instance, hooks: DrawerHooks)
	mountedHooks = hooks

	local bd = Instance.new("TextButton")
	bd.Name = "TomeDrawerBackdrop"
	bd.Size = UDim2.new(1, 0, 1, 0)
	bd.Position = UDim2.new(0, 0, 0, 0)
	bd.BackgroundColor3 = Color3.fromRGB(6, 4, 3)
	bd.BackgroundTransparency = 0.28
	bd.Text = ""
	bd.AutoButtonColor = false
	bd.ZIndex = 60
	bd.Visible = false
	bd.Parent = parent
	backdrop = bd

	bd.MouseButton1Click:Connect(function()
		TomeDrawer.Close()
	end)

	local dr = Theme.MakeFrame(bd, UDim2.new(0, 470, 1, 0), UDim2.new(1, -470, 0, 0), Theme.BgPanel, 0)
	dr.Active = true
	dr.ZIndex = 62
	drawer = dr

	-- Left brass accent bar
	local leftBar = Theme.MakeFrame(dr, UDim2.new(0, 2, 1, 0), UDim2.new(0, 0, 0, 0), Theme.BorderGold, 0)
	leftBar.ZIndex = 63

	-- Header
	local head = Theme.MakeFrame(dr, UDim2.new(1, 0, 0, 66), UDim2.new(0, 0, 0, 0), Theme.BgCard, 0)
	head.ZIndex = 63
	Theme.Padding(head, 16, 10)
	kickerLbl = Theme.MakeLabel(head, "DOSSIER", UDim2.new(1, -90, 0, 18), UDim2.new(0, 0, 0, 0), 12, Theme.Gold, true, Enum.TextXAlignment.Left, Theme.FontUI)
	titleLbl = Theme.MakeLabel(head, "Title", UDim2.new(1, -90, 0, 26), UDim2.new(0, 0, 0, 18), 18, Theme.TextPrimary, true, Enum.TextXAlignment.Left, Theme.FontDisplay)
	local closeBtn = Theme.MakeButton(head, "Close", UDim2.new(0, 76, 0, 34), UDim2.new(1, -76, 0.5, -17), Theme.BtnNeutral, 14)
	closeBtn.MouseButton1Click:Connect(function()
		TomeDrawer.Close()
	end)

	local hLine = Theme.MakeFrame(dr, UDim2.new(1, 0, 0, 1), UDim2.new(0, 0, 0, 66), Theme.BorderGold, 0.35)
	hLine.ZIndex = 63

	local scroll = Theme.MakeScrollList(dr, UDim2.new(1, -20, 1, -82), UDim2.new(0, 12, 0, 74), 8)
	scroll.ZIndex = 63
	bodyScroll = scroll
end

return TomeDrawer

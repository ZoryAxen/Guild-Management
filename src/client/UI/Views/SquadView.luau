--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Types = require(ReplicatedStorage.Shared.Types)
local ClassesConfig = require(ReplicatedStorage.Shared.Config.ClassesConfig)
local StatCalculator = require(ReplicatedStorage.Shared.Util.StatCalculator)

local StateStore = require(script.Parent.Parent.Parent.Controllers.StateStore)
local Theme = require(script.Parent.Parent.Theme)
local MedievalKit = require(script.Parent.Parent.Components.MedievalKit)

local SquadView = {}

type SortKey = "OVR" | "GRADE" | "VAL" | "AGE"
type StatusFilter = "All" | "Frontline" | "Backline" | "Injured"

local sortKey: SortKey = "OVR"
local statusFilter: StatusFilter = "All"

local GRADE_RANK: { [string]: number } = { S = 5, A = 4, B = 3, C = 2, D = 1 }
local FRONTLINE_CLASSES: { [string]: boolean } = { Tank = true, Warrior = true }

local function findOwner(state: Types.ClientStateSnapshot, itemId: string): Types.ScoutedAdventurerView?
	for _, adv in ipairs(state.Roster) do
		for _, slot in ipairs({ "Weapon", "Armor", "Artifact" }) do
			if (adv.Equipment :: any)[slot] == itemId then
				return adv
			end
		end
	end
	return nil
end

local function condColor(c: number, sem: any): Color3
	if c >= 85 then return sem.Positive end
	if c >= 60 then return Theme.Gold end
	return sem.Danger
end

function SquadView.Render(
	container: Frame,
	state: Types.ClientStateSnapshot,
	subTab: string?,
	hooks: { OpenAdventurer: (advId: string) -> () }?
)
	Theme.ClearChildren(container)
	local sem = Theme.GetSemantic()
	local mode = subTab or "Roster"
	if mode == "Infirmary" then
		statusFilter = "Injured"
	end

	if mode == "Armory" then
		local _, headRight, body = Theme.MakeStoneTile(
			container,
			string.format("ARMORY & RELIC VAULT (%d ITEMS)", #state.Inventory),
			UDim2.new(1, 0, 1, 0),
			nil,
			true
		)
		Theme.MakeLabel(
			headRight,
			"Click Inspect to open wearer in Tome Drawer",
			UDim2.new(1, 0, 1, 0),
			nil,
			12,
			Theme.TextMuted,
			false,
			Enum.TextXAlignment.Right
		)

		local hdr = Theme.MakeFrame(body, UDim2.new(1, 0, 0, 26), nil, Theme.BgInset, 0.2)
		Theme.Corner(hdr, 4)
		Theme.MakeLabel(hdr, "ITEM", UDim2.new(0.28, 0, 1, 0), UDim2.new(0, 10, 0, 0), 12, Theme.Gold, true)
		Theme.MakeLabel(hdr, "SLOT", UDim2.new(0.10, 0, 1, 0), UDim2.new(0.29, 0, 0, 0), 12, Theme.Gold, true)
		Theme.MakeLabel(hdr, "RARITY", UDim2.new(0.10, 0, 1, 0), UDim2.new(0.40, 0, 0, 0), 12, Theme.Gold, true)
		Theme.MakeLabel(hdr, "WEARER", UDim2.new(0.18, 0, 1, 0), UDim2.new(0.51, 0, 0, 0), 12, Theme.Gold, true)
		Theme.MakeLabel(hdr, "VALUE", UDim2.new(0.10, 0, 1, 0), UDim2.new(0.70, 0, 0, 0), 12, Theme.Gold, true, Enum.TextXAlignment.Right, Theme.FontMono)
		Theme.MakeLabel(hdr, "ACTIONS", UDim2.new(0.18, -10, 1, 0), UDim2.new(0.82, 0, 0, 0), 12, Theme.Gold, true, Enum.TextXAlignment.Right)

		local scroll = Theme.MakeScrollList(body, UDim2.new(1, 0, 1, -34), UDim2.new(0, 0, 0, 34), 6)
		for i, item in ipairs(state.Inventory) do
			local owner = findOwner(state, item.Id)
			local rarityCol = if item.Rarity == "Legendary" then Theme.GoldBright
				elseif item.Rarity == "Epic" then Theme.AccentPurple
				elseif item.Rarity == "Rare" then Theme.Frost
				elseif item.Rarity == "Uncommon" then sem.Positive
				else Theme.TextSecondary
			local row = Theme.MakeFrame(scroll, UDim2.new(1, 0, 0, 46), nil, Theme.BgCard, 0)
			row.LayoutOrder = i
			Theme.Corner(row, 5)
			Theme.Stroke(row, if item.Rarity == "Legendary" then Theme.BorderGold else Theme.Border, 1)
			Theme.MakeLabel(row, item.Name, UDim2.new(0.28, -8, 1, 0), UDim2.new(0, 10, 0, 0), 14, Theme.TextPrimary, true)
			Theme.MakeLabel(row, item.Slot, UDim2.new(0.10, 0, 1, 0), UDim2.new(0.29, 0, 0, 0), 13, Theme.TextMuted, false)
			Theme.MakeRuneTag(row, item.Rarity, rarityCol, UDim2.new(0, 88, 0, 24), UDim2.new(0.40, 0, 0.5, -12))
			Theme.MakeLabel(row, if owner then owner.Name else "Unassigned", UDim2.new(0.18, 0, 1, 0), UDim2.new(0.51, 0, 0, 0), 13, if owner then Theme.ArcaneBright else Theme.TextMuted, false)
			MedievalKit.GoldAmount(row, math.floor(item.BaseValue * state.Modifiers.AppraisalMult / 10 + 0.5) * 10, {
				SizePx = 15,
				TextSize = 14,
				Color = Theme.GoldBright,
				Size = UDim2.new(0.10, 0, 1, 0),
				Pos = UDim2.new(0.70, 0, 0, 0),
				AlignRight = true,
			})
			if owner and hooks then
				local insBtn = Theme.MakeButton(row, "Wearer", UDim2.new(0, 72, 0, 30), UDim2.new(1, -152, 0.5, -15), Theme.BtnNeutral, 13)
				insBtn.MouseButton1Click:Connect(function() hooks.OpenAdventurer(owner.Id) end)
			end
			local canSell = not (owner and owner.AssignedExpeditionId ~= nil)
			local sellBtn = Theme.MakeButton(row, "Sell", UDim2.new(0, 70, 0, 30), UDim2.new(1, -76, 0.5, -15), sem.BtnDanger, 13, not canSell)
			if canSell then
				sellBtn.MouseButton1Click:Connect(function()
					StateStore.Dispatch("SellItem", { ItemId = item.Id })
				end)
			end
		end
		return
	end

	-- FULL-WIDTH IRONCREST PARTY LEDGER TABLE
	local _, headRight, body = Theme.MakeStoneTile(
		container,
		string.format("SWORN GUILD ROSTER (%d / %d)  •  CLICK ROW FOR TOME DOSSIER", #state.Roster, state.Modifiers.RosterCap),
		UDim2.new(1, 0, 1, 0),
		nil,
		true
	)

	-- Sort & Filter controls inside tile header right slot
	local sortX = 0
	local sorts: { SortKey } = { "OVR", "GRADE", "VAL", "AGE" }
	for _, sk in ipairs(sorts) do
		local b = Theme.MakeButton(headRight, sk, UDim2.new(0, 52, 1, 0), UDim2.new(0, sortX, 0, 0), if sortKey == sk then sem.BtnGold else Theme.BtnNeutral, 12)
		b.MouseButton1Click:Connect(function()
			sortKey = sk
			SquadView.Render(container, StateStore.Get(), mode, hooks)
		end)
		sortX += 56
	end
	-- Clean Filter Toolbar inside body
	local filters: { StatusFilter } = { "All", "Frontline", "Backline", "Injured" }
	local toolbar = Theme.MakeFrame(body, UDim2.new(1, 0, 0, 32), nil, Theme.BgVoid, 1)
	local fx = 0
	for _, sf in ipairs(filters) do
		local w = if sf == "All" then 64 else 92
		local b = Theme.MakeButton(toolbar, sf, UDim2.new(0, w, 0, 28), UDim2.new(0, fx, 0, 0), if statusFilter == sf then sem.BtnBlue else Theme.BgCard, 13)
		b.MouseButton1Click:Connect(function()
			statusFilter = sf
			SquadView.Render(container, StateStore.Get(), mode, hooks)
		end)
		fx += w + 6
	end
	Theme.MakeLabel(toolbar, "Pure letter-grade Potential (S/A/B/C/D) • Select any hero to manage gear, contracts & seals", UDim2.new(1, -(fx + 8), 0, 28), UDim2.new(0, fx + 8, 0, 0), 12, Theme.TextMuted, false, Enum.TextXAlignment.Right)

	-- Column Header Row
	local hdr = Theme.MakeFrame(body, UDim2.new(1, 0, 0, 26), UDim2.new(0, 0, 0, 38), Theme.BgInset, 0.15)
	Theme.Corner(hdr, 4)
	Theme.MakeLabel(hdr, "ADVENTURER", UDim2.new(0.24, 0, 1, 0), UDim2.new(0, 10, 0, 0), 12, Theme.Gold, true)
	Theme.MakeLabel(hdr, "CLASS", UDim2.new(0.09, 0, 1, 0), UDim2.new(0.25, 0, 0, 0), 12, Theme.Gold, true)
	Theme.MakeLabel(hdr, "AGE", UDim2.new(0.05, 0, 1, 0), UDim2.new(0.35, 0, 0, 0), 12, Theme.Gold, true, Enum.TextXAlignment.Center)
	Theme.MakeLabel(hdr, "OVR", UDim2.new(0.06, 0, 1, 0), UDim2.new(0.41, 0, 0, 0), 12, Theme.Gold, true, Enum.TextXAlignment.Center)
	Theme.MakeLabel(hdr, "POT", UDim2.new(0.05, 0, 1, 0), UDim2.new(0.48, 0, 0, 0), 12, Theme.Gold, true, Enum.TextXAlignment.Center)
	Theme.MakeLabel(hdr, "VITALITY", UDim2.new(0.11, 0, 1, 0), UDim2.new(0.54, 0, 0, 0), 12, Theme.Gold, true, Enum.TextXAlignment.Center)
	Theme.MakeLabel(hdr, "MORALE", UDim2.new(0.07, 0, 1, 0), UDim2.new(0.66, 0, 0, 0), 12, Theme.Gold, true, Enum.TextXAlignment.Center)
	Theme.MakeLabel(hdr, "WAGE/WK", UDim2.new(0.08, 0, 1, 0), UDim2.new(0.74, 0, 0, 0), 12, Theme.Gold, true, Enum.TextXAlignment.Right)
	Theme.MakeLabel(hdr, "VALUATION", UDim2.new(0.08, 0, 1, 0), UDim2.new(0.83, 0, 0, 0), 12, Theme.Gold, true, Enum.TextXAlignment.Right)
	Theme.MakeLabel(hdr, "STATUS", UDim2.new(0.08, -6, 1, 0), UDim2.new(0.92, 0, 0, 0), 12, Theme.Gold, true, Enum.TextXAlignment.Center)

	local list = {}
	for _, adv in ipairs(state.Roster) do
		local ok = true
		if statusFilter == "Frontline" then ok = (FRONTLINE_CLASSES[adv.ClassId] == true)
		elseif statusFilter == "Backline" then ok = (FRONTLINE_CLASSES[adv.ClassId] ~= true)
		elseif statusFilter == "Injured" then ok = (adv.Injury ~= nil) end
		if ok then table.insert(list, adv) end
	end
	table.sort(list, function(a, b)
		if sortKey == "OVR" then return (a.ExactOverall or 0) > (b.ExactOverall or 0) end
		if sortKey == "GRADE" then return (GRADE_RANK[a.ExactPotential or "D"] or 0) > (GRADE_RANK[b.ExactPotential or "D"] or 0) end
		if sortKey == "VAL" then return a.Valuation > b.Valuation end
		return a.Age < b.Age
	end)

	local scroll = Theme.MakeScrollList(body, UDim2.new(1, 0, 1, -72), UDim2.new(0, 0, 0, 72), 6)
	for i, adv in ipairs(list) do
		local row = Theme.MakeButton(scroll, "", UDim2.new(1, 0, 0, 48), nil, if i % 2 == 0 then Theme.BgCard else Theme.BgInset, 14)
		row.LayoutOrder = i
		local cDef = ClassesConfig[adv.ClassId]
		Theme.MakeClassCrest(row, adv.ClassId, cDef and cDef.AccentColor or Theme.Gold, 30, UDim2.new(0, 8, 0.5, -15))
		Theme.MakeLabel(row, adv.Name, UDim2.new(0.24, -42, 1, 0), UDim2.new(0, 46, 0, 0), 14, Theme.TextPrimary, true)
		Theme.MakeLabel(row, adv.ClassId, UDim2.new(0.09, 0, 1, 0), UDim2.new(0.25, 0, 0, 0), 13, Theme.TextSecondary, false)
		Theme.MakeLabel(row, tostring(adv.Age), UDim2.new(0.05, 0, 1, 0), UDim2.new(0.35, 0, 0, 0), 13, Theme.TextSecondary, false, Enum.TextXAlignment.Center, Theme.FontMono)
		Theme.MakeLabel(row, tostring(adv.ExactOverall or 0), UDim2.new(0.06, 0, 1, 0), UDim2.new(0.41, 0, 0, 0), 15, Theme.GoldBright, true, Enum.TextXAlignment.Center, Theme.FontMono)
		Theme.MakeGradeCrest(row, adv.ExactPotential or "?", UDim2.new(0.505, -14, 0.5, -14), 28)

		local cCol = condColor(adv.Condition, sem)
		local track = Theme.MakeFrame(row, UDim2.new(0.06, 0, 0, 6), UDim2.new(0.54, 4, 0.5, -3), Theme.BgVoid, 0)
		Theme.Corner(track, 3)
		local fill = Theme.MakeFrame(track, UDim2.new(math.clamp(adv.Condition / 100, 0.04, 1), 0, 1, 0), nil, cCol, 0)
		Theme.Corner(fill, 3)
		Theme.MakeLabel(row, tostring(adv.Condition) .. "%", UDim2.new(0.045, 0, 1, 0), UDim2.new(0.605, 0, 0, 0), 12, cCol, true, Enum.TextXAlignment.Left, Theme.FontMono)

		Theme.MakeLabel(row, tostring(adv.Morale) .. "%", UDim2.new(0.07, 0, 1, 0), UDim2.new(0.66, 0, 0, 0), 13, Theme.TextPrimary, false, Enum.TextXAlignment.Center, Theme.FontMono)
		if adv.IsMercenary then
			Theme.MakeLabel(row, "MERC", UDim2.new(0.08, 0, 1, 0), UDim2.new(0.74, 0, 0, 0), 14, Theme.TextSecondary, false, Enum.TextXAlignment.Right, Theme.FontMono)
		else
			MedievalKit.GoldAmount(row, adv.Contract.WeeklyWage, {
				SizePx = 15,
				TextSize = 14,
				Color = Theme.TextSecondary,
				Size = UDim2.new(0.08, 0, 1, 0),
				Pos = UDim2.new(0.74, 0, 0, 0),
				AlignRight = true,
			})
		end
		MedievalKit.GoldAmount(row, adv.Valuation, {
			SizePx = 15,
			TextSize = 14,
			Color = Theme.ArcaneBright,
			Size = UDim2.new(0.08, 0, 1, 0),
			Pos = UDim2.new(0.83, 0, 0, 0),
			AlignRight = true,
		})

		local stText = if adv.Injury then ("INJ " .. tostring(adv.Injury.DaysRemaining) .. "d")
			elseif adv.AssignedExpeditionId then "DELVE"
			elseif adv.IsMercenary then "MERC"
			elseif adv.TransferListed then "SALE"
			else "READY"
		local stCol = if adv.Injury then sem.Danger elseif adv.AssignedExpeditionId then sem.Info elseif adv.TransferListed then Theme.Gold else sem.Positive
		Theme.MakeRuneTag(row, stText, stCol, UDim2.new(0.075, -4, 0, 24), UDim2.new(0.922, 0, 0.5, -12))

		row.MouseButton1Click:Connect(function()
			if hooks and hooks.OpenAdventurer then
				hooks.OpenAdventurer(adv.Id)
			end
		end)
	end

	if #list == 0 then
		Theme.MakeLabel(scroll, "No adventurers match this filter.", UDim2.new(1, 0, 0, 32), nil, 14, Theme.TextMuted, false, Enum.TextXAlignment.Center)
	end
end

return SquadView

--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Types = require(ReplicatedStorage.Shared.Types)
local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local ClassesConfig = require(ReplicatedStorage.Shared.Config.ClassesConfig)
local StatCalculator = require(ReplicatedStorage.Shared.Util.StatCalculator)

local StateStore = require(script.Parent.Parent.Parent.Controllers.StateStore)
local Theme = require(script.Parent.Parent.Theme)
local TooltipController = require(script.Parent.Parent.Components.TooltipController)
local MedievalKit = require(script.Parent.Parent.Components.MedievalKit)

local MarketView = {}

local activeSubTab: "OpenMarket" | "Mercenaries" | "Vault" = "OpenMarket"
local signYears = 3
local signRole: Types.SquadRolePromise = "Regular"

local function formatOvr(v: Types.ScoutedAdventurerView): string
	if v.ExactOverall then
		return tostring(v.ExactOverall)
	elseif v.OverallRange then
		return string.format("%d–%d", v.OverallRange.Min, v.OverallRange.Max)
	end
	return "?"
end

local function formatCoreStats(v: Types.ScoutedAdventurerView): string
	local keys: { Types.CoreStatKey } = { "STR", "DEX", "INT", "VIT", "WIS", "LCK" }
	local parts: { string } = {}
	for _, k in ipairs(keys) do
		if v.ExactStats then
			table.insert(parts, string.format("%s:%d", k, (v.ExactStats :: any)[k]))
		elseif v.StatRanges and v.StatRanges[k] then
			local r = v.StatRanges[k]
			table.insert(parts, string.format("%s:%d-%d", k, r.Min, r.Max))
		end
	end
	return table.concat(parts, "  ")
end

function MarketView.Render(container: Frame, state: Types.ClientStateSnapshot, subTab: string?)
	Theme.ClearChildren(container)
	local sem = Theme.GetSemantic()
	if subTab == "OpenMarket" then
		activeSubTab = "OpenMarket"
	elseif subTab == "Mercenaries" then
		activeSubTab = "Mercenaries"
	elseif subTab == "ArmoryOffers" or subTab == "Vault" then
		activeSubTab = "Vault"
	end

	-- Single full-height LedgerPanel (duplicate sub-nav bar removed; Row 2 Chrome switches sub-views)
	local panelTitle = if activeSubTab == "OpenMarket" then string.format("TRANSFER LEDGER (%d)", #state.MarketListings)
		elseif activeSubTab == "Mercenaries" then string.format("THE WAYFARER'S TAVERN (%d)", #state.MercenaryListings)
		else string.format("VAULT & ARMORY (%d)", #state.Inventory)
	local _, headRight, body = MedievalKit.LedgerPanel(container, panelTitle, UDim2.new(1, 0, 1, 0), nil, { GoldBorder = true })

	local canRefresh = state.Gold >= GameConfig.MARKET_REFRESH_COST
	local refreshBtn = MedievalKit.ForgedButton(headRight, "", UDim2.new(0, 144, 0, 30), UDim2.new(1, -144, 0.5, -15), {
		Variant = "Slate",
		Disabled = not canRefresh,
	})
	local rInner = Theme.MakeFrame(refreshBtn, UDim2.new(0, 0, 1, 0), UDim2.new(0.5, 0, 0, 0), Theme.BgVoid, 1)
	rInner.AnchorPoint = Vector2.new(0.5, 0)
	rInner.AutomaticSize = Enum.AutomaticSize.X
	local rLayout = Instance.new("UIListLayout")
	rLayout.SortOrder = Enum.SortOrder.LayoutOrder
	rLayout.FillDirection = Enum.FillDirection.Horizontal
	rLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	rLayout.Padding = UDim.new(0, 6)
	rLayout.Parent = rInner
	local rTxt = Theme.MakeLabel(rInner, "Refresh", UDim2.new(0, 0, 0, 20), nil, 14, if canRefresh then Theme.TextPrimary else Theme.TextMuted, true)
	rTxt.AutomaticSize = Enum.AutomaticSize.X
	rTxt.TextWrapped = false
	rTxt.LayoutOrder = 1
	local rCost = MedievalKit.GoldAmount(rInner, GameConfig.MARKET_REFRESH_COST, { SizePx = 15, TextSize = 14, Color = if canRefresh then Theme.GoldBright else Theme.TextMuted })
	rCost.LayoutOrder = 2
	if canRefresh then
		refreshBtn.MouseButton1Click:Connect(function()
			StateStore.Dispatch("RefreshMarket", {})
		end)
	end

	local scroll = Theme.MakeScrollList(body, UDim2.new(1, 0, 1, 0), nil, 10)

	if activeSubTab == "OpenMarket" then
		-- Contract Terms Strip (even 8px horizontal flow via UIListLayout)
		local termsBar = Theme.MakeFrame(scroll, UDim2.new(1, 0, 0, 46), nil, Theme.BgInset, 0.08)
		termsBar.LayoutOrder = 0
		Theme.Corner(termsBar, Theme.RadiusCard)
		Theme.Stroke(termsBar, Theme.Border, 1)
		Theme.Padding(termsBar, 12, 0)
		local tbLayout = Instance.new("UIListLayout")
		tbLayout.SortOrder = Enum.SortOrder.LayoutOrder
		tbLayout.FillDirection = Enum.FillDirection.Horizontal
		tbLayout.VerticalAlignment = Enum.VerticalAlignment.Center
		tbLayout.Padding = UDim.new(0, 8)
		tbLayout.Parent = termsBar

		local tLbl = Theme.MakeLabel(termsBar, "TERMS", UDim2.new(0, 68, 0, 22), nil, 14, Theme.GoldMuted, true)
		tLbl.LayoutOrder = 1
		for i, yrs in ipairs({ 2, 3, 4 }) do
			local yb = Theme.MakeButton(termsBar, tostring(yrs) .. "y", UDim2.new(0, 74, 0, 32), nil, if signYears == yrs then sem.BtnGold else Theme.BgCard, 14)
			yb.LayoutOrder = 1 + i
			yb.MouseButton1Click:Connect(function()
				signYears = yrs
				MarketView.Render(container, StateStore.Get())
			end)
		end
		local tSep = Theme.MakeFrame(termsBar, UDim2.new(0, 1, 0, 24), nil, Theme.Border, 0.25)
		tSep.LayoutOrder = 10
		local roles: { Types.SquadRolePromise } = { "Star", "Regular", "Prospect" }
		for i, rp in ipairs(roles) do
			local rb = Theme.MakeButton(termsBar, rp, UDim2.new(0, 108, 0, 32), nil, if signRole == rp then sem.BtnInfo else Theme.BgCard, 14)
			rb.LayoutOrder = 10 + i
			rb.MouseButton1Click:Connect(function()
				signRole = rp
				MarketView.Render(container, StateStore.Get())
			end)
		end

		for idx, m in ipairs(state.MarketListings) do
			local v = m.View
			local fullyScouted = (m.ScoutProgress >= 1)
			local cDef = ClassesConfig[v.ClassId]
			local card = Theme.MakeOrnatePanel(scroll, UDim2.new(1, 0, 0, 122), nil, if fullyScouted then Theme.BgParchment else Theme.BgCard, 0.02, fullyScouted)
			card.LayoutOrder = idx
			Theme.Padding(card, 12)

			Theme.MakeClassCrest(card, v.ClassId, cDef.AccentColor, 46, UDim2.new(0, 0, 0, 8))
			Theme.MakeLabel(
				card,
				string.format("%s • %s • %dy", v.Name, v.ClassId, v.Age),
				UDim2.new(0.58, -56, 0, 24),
				UDim2.new(0, 56, 0, 0),
				16,
				Theme.TextPrimary,
				true,
				Enum.TextXAlignment.Left,
				Theme.FontDisplay
			)
			Theme.MakeLabel(card, "From: " .. m.SourceGuildName, UDim2.new(0.45, -56, 0, 18), UDim2.new(0, 56, 0, 24), 14, Theme.TextMuted, false)
			Theme.MakeLabel(
				card,
				"OVR " .. formatOvr(v),
				UDim2.new(0.24, 0, 0, 24),
				UDim2.new(0.64, 0, 0, 0),
				15,
				sem.Gold,
				true,
				Enum.TextXAlignment.Right,
				Theme.FontMono
			)
			local gText = v.ExactPotential or v.PotentialRange or "?"
			local gCrest = Theme.MakeGradeCrest(card, gText, UDim2.new(1, if #gText > 1 then -58 else -28, 0, -2), 26)
			TooltipController.Bind(gCrest, "Grade " .. gText, "Scout this adventurer to narrow fog-of-war ranges and reveal true grade & traits.", "Potential Grade")

			local pips = math.floor(m.ScoutProgress * 5 + 0.01)
			local pipRow = Theme.MakeSegmentedPips(card, pips, 5, if fullyScouted then sem.Positive else sem.Info, UDim2.new(1, -92, 0, 26), 14)
			TooltipController.Bind(pipRow, "Scouting Clarity", "Higher Scouting Bureau levels and daily scouting reveal exact stats, mental ratings, passives, and hidden traits.", string.format("%d%% Revealed", math.floor(m.ScoutProgress * 100)))

			Theme.MakeLabel(card, formatCoreStats(v), UDim2.new(1, -330, 0, 20), UDim2.new(0, 56, 0, 44), 14, Theme.TextSecondary, false, Enum.TextXAlignment.Left, Theme.FontMono)

			local hiddenInfo = if v.MentalStatsRevealed and v.MentalStats
				then string.format("Brv %d • Tac %d • Cmp %d", v.MentalStats.Bravery, v.MentalStats.Tactics, v.MentalStats.Composure)
				else "Fog of War — Scout to reveal traits"
			Theme.MakeLabel(card, hiddenInfo, UDim2.new(1, -330, 0, 20), UDim2.new(0, 56, 0, 68), 14, if v.MentalStatsRevealed then sem.Info else Theme.TextMuted, false)

			local scoutBtn = Theme.MakeButton(
				card,
				if fullyScouted then "Scouted" elseif m.IsScouting then "Scouting" else "Scout",
				UDim2.new(0, 108, 0, 40),
				UDim2.new(1, -266, 0, 54),
				if fullyScouted then sem.BtnPositive elseif m.IsScouting then sem.BtnGold else sem.BtnInfo,
				14,
				fullyScouted or m.IsScouting
			)
			if not fullyScouted and not m.IsScouting then
				scoutBtn.MouseButton1Click:Connect(function()
					StateStore.Dispatch("ScoutTarget", { ListingId = m.Id })
				end)
			end

			local canAfford = state.Gold >= m.AskingPrice
			local signBtn = Theme.MakeButton(
				card,
				"",
				UDim2.new(0, 150, 0, 40),
				UDim2.new(1, -150, 0, 54),
				sem.BtnPositive,
				14,
				not canAfford
			)
			local sInner = Theme.MakeFrame(signBtn, UDim2.new(0, 0, 1, 0), UDim2.new(0.5, 0, 0, 0), Theme.BgVoid, 1)
			sInner.AnchorPoint = Vector2.new(0.5, 0)
			sInner.AutomaticSize = Enum.AutomaticSize.X
			local sLay = Instance.new("UIListLayout")
			sLay.SortOrder = Enum.SortOrder.LayoutOrder
			sLay.FillDirection = Enum.FillDirection.Horizontal
			sLay.VerticalAlignment = Enum.VerticalAlignment.Center
			sLay.Padding = UDim.new(0, 5)
			sLay.Parent = sInner
			local sTxt = Theme.MakeLabel(sInner, "Sign", UDim2.new(0, 0, 0, 20), nil, 14, if canAfford then Theme.TextPrimary else Theme.TextMuted, true)
			sTxt.AutomaticSize = Enum.AutomaticSize.X
			sTxt.TextWrapped = false
			sTxt.LayoutOrder = 1
			MedievalKit.GoldAmount(sInner, m.AskingPrice, { SizePx = 15, TextSize = 14, Color = if canAfford then Theme.GoldBright else Theme.TextMuted }).LayoutOrder = 2
			if canAfford then
				signBtn.MouseButton1Click:Connect(function()
					StateStore.Dispatch("SignAdventurer", { ListingId = m.Id, Years = signYears, RolePromise = signRole })
				end)
			end
		end
	elseif activeSubTab == "Mercenaries" then
		Theme.MakeHeaderBanner(scroll, "The Wayfarer's Tavern", "Short-term sellswords hired for 1 single expedition (fee + dungeon loot cut %).")
		for idx, mc in ipairs(state.MercenaryListings) do
			local v = mc.View
			local cDef = ClassesConfig[v.ClassId]
			local card = Theme.MakeOrnatePanel(scroll, UDim2.new(1, 0, 0, 84), nil, Theme.BgCard, 0.03, false)
			card.LayoutOrder = idx
			Theme.Padding(card, 12)
			Theme.MakeClassCrest(card, v.ClassId, cDef.AccentColor, 44, UDim2.new(0, 0, 0.5, -22))
			Theme.MakeLabel(card, string.format("%s • %s • OVR %s", v.Name, v.ClassId, formatOvr(v)), UDim2.new(0.68, -56, 0, 24), UDim2.new(0, 54, 0, 6), 16, Theme.TextPrimary, true, Enum.TextXAlignment.Left, Theme.FontDisplay)
			local feeRow = Theme.MakeFrame(card, UDim2.new(0.68, -56, 0, 22), UDim2.new(0, 54, 0, 32), Theme.BgCard, 1)
			local fl = Instance.new("UIListLayout")
			fl.SortOrder = Enum.SortOrder.LayoutOrder
			fl.FillDirection = Enum.FillDirection.Horizontal
			fl.VerticalAlignment = Enum.VerticalAlignment.Center
			fl.Padding = UDim.new(0, 6)
			fl.Parent = feeRow
			local fLbl = Theme.MakeLabel(feeRow, "Fee:", UDim2.new(0, 0, 0, 20), nil, 14, sem.Warning, false)
			fLbl.AutomaticSize = Enum.AutomaticSize.X
			fLbl.TextWrapped = false
			fLbl.LayoutOrder = 1
			MedievalKit.GoldAmount(feeRow, mc.RentalFee, { SizePx = 15, TextSize = 14, Color = Theme.GoldBright }).LayoutOrder = 2
			local cutLbl = Theme.MakeLabel(feeRow, string.format("•  Loot Cut: %d%%", mc.LootCut), UDim2.new(0, 0, 0, 20), nil, 14, sem.Warning, false, Enum.TextXAlignment.Left, Theme.FontMono)
			cutLbl.AutomaticSize = Enum.AutomaticSize.X
			cutLbl.TextWrapped = false
			cutLbl.LayoutOrder = 3
			local canRent = state.Gold >= mc.RentalFee
			local rentBtn = Theme.MakeButton(card, "Hire Mercenary", UDim2.new(0, 168, 0, 44), UDim2.new(1, -168, 0.5, -22), sem.BtnGold, 14, not canRent)
			if canRent then
				rentBtn.MouseButton1Click:Connect(function()
					StateStore.Dispatch("RentMercenary", { ListingId = mc.Id })
				end)
			end
		end
	else
		Theme.MakeHeaderBanner(scroll, "Guild Vault & Relics", "Appraisal multiplier: " .. string.format("%.2fx", state.Modifiers.AppraisalMult))
		for _, item in ipairs(state.Inventory) do
			local sellPrice = math.floor(item.BaseValue * state.Modifiers.AppraisalMult / 10 + 0.5) * 10
			local rColor = (GameConfig.RARITY_COLORS :: any)[item.Rarity] or Theme.TextPrimary
			local card = Theme.MakeOrnatePanel(scroll, UDim2.new(1, 0, 0, 76), nil, Theme.BgCard, 0.03, false)
			Theme.ApplyRarityFrame(card, item.Rarity, rColor)
			Theme.Padding(card, 12)
			Theme.MakeLabel(card, string.format("%s  [%s %s]", item.Name, item.Rarity, item.Slot), UDim2.new(0.56, 0, 0, 24), nil, 15, rColor, true, Enum.TextXAlignment.Left, Theme.FontDisplay)
			Theme.MakeLabel(card, item.PassiveDescription or item.Description, UDim2.new(0.56, 0, 0, 20), UDim2.new(0, 0, 0, 26), 14, Theme.TextSecondary, false)

			TooltipController.Bind(card, item.Name, item.Description, item.Rarity .. " " .. item.Slot)

			local sellBtn = Theme.MakeButton(card, "", UDim2.new(0, 170, 0, 42), UDim2.new(1, -172, 0.5, -21), sem.BtnDanger, 14)
			local slIn = Theme.MakeFrame(sellBtn, UDim2.new(0, 0, 1, 0), UDim2.new(0.5, 0, 0, 0), Theme.BgVoid, 1)
			slIn.AnchorPoint = Vector2.new(0.5, 0)
			slIn.AutomaticSize = Enum.AutomaticSize.X
			local slLay = Instance.new("UIListLayout")
			slLay.SortOrder = Enum.SortOrder.LayoutOrder
			slLay.FillDirection = Enum.FillDirection.Horizontal
			slLay.VerticalAlignment = Enum.VerticalAlignment.Center
			slLay.Padding = UDim.new(0, 6)
			slLay.Parent = slIn
			local slTxt = Theme.MakeLabel(slIn, "Sell", UDim2.new(0, 0, 0, 20), nil, 14, Theme.TextPrimary, true)
			slTxt.AutomaticSize = Enum.AutomaticSize.X
			slTxt.TextWrapped = false
			slTxt.LayoutOrder = 1
			MedievalKit.GoldAmount(slIn, sellPrice, { SizePx = 15, TextSize = 14, Color = Theme.GoldBright }).LayoutOrder = 2
			sellBtn.MouseButton1Click:Connect(function()
				StateStore.Dispatch("SellItem", { ItemId = item.Id })
			end)
		end

		Theme.MakeHeaderBanner(scroll, "Armory Shop", "Standard forged blades and armor for your guild roster.")
		for _, offer in ipairs(state.ArmoryOffers) do
			local card = Theme.MakeOrnatePanel(scroll, UDim2.new(1, 0, 0, 74), nil, Theme.BgCard, 0.03, false)
			local item = offer.Item
			local rColor = (GameConfig.RARITY_COLORS :: any)[item.Rarity] or Theme.TextPrimary
			Theme.ApplyRarityFrame(card, item.Rarity, rColor)
			Theme.Padding(card, 12)
			Theme.MakeLabel(card, string.format("%s  [%s %s]", item.Name, item.Rarity, item.Slot), UDim2.new(0.68, 0, 0, 24), nil, 15, Theme.TextPrimary, true, Enum.TextXAlignment.Left, Theme.FontDisplay)
			Theme.MakeLabel(card, item.Description, UDim2.new(0.68, 0, 0, 20), UDim2.new(0, 0, 0, 26), 14, Theme.TextSecondary, false)
			local canBuy = (not offer.Purchased) and (state.Gold >= offer.Price)
			local buyBtn = Theme.MakeButton(
				card,
				if offer.Purchased then "Sold Out" else "",
				UDim2.new(0, 156, 0, 42),
				UDim2.new(1, -156, 0.5, -21),
				sem.BtnPositive,
				14,
				not canBuy
			)
			if not offer.Purchased then
				local bIn = Theme.MakeFrame(buyBtn, UDim2.new(0, 0, 1, 0), UDim2.new(0.5, 0, 0, 0), Theme.BgVoid, 1)
				bIn.AnchorPoint = Vector2.new(0.5, 0)
				bIn.AutomaticSize = Enum.AutomaticSize.X
				local bLay = Instance.new("UIListLayout")
				bLay.SortOrder = Enum.SortOrder.LayoutOrder
				bLay.FillDirection = Enum.FillDirection.Horizontal
				bLay.VerticalAlignment = Enum.VerticalAlignment.Center
				bLay.Padding = UDim.new(0, 6)
				bLay.Parent = bIn
				local bTxt = Theme.MakeLabel(bIn, "Buy", UDim2.new(0, 0, 0, 20), nil, 14, if canBuy then Theme.TextPrimary else Theme.TextMuted, true)
				bTxt.AutomaticSize = Enum.AutomaticSize.X
				bTxt.TextWrapped = false
				bTxt.LayoutOrder = 1
				MedievalKit.GoldAmount(bIn, offer.Price, { SizePx = 15, TextSize = 14, Color = if canBuy then Theme.GoldBright else Theme.TextMuted }).LayoutOrder = 2
			end
			if canBuy then
				buyBtn.MouseButton1Click:Connect(function()
					StateStore.Dispatch("BuyArmoryItem", { OfferId = offer.OfferId })
				end)
			end
		end
	end
end

return MarketView

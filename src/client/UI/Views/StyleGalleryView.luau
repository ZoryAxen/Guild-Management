--!strict

-- Test-only UI Style Gallery / Showcase displaying all MedievalKit primitives
-- in default, disabled, veiled, and worst-case long-text states.

local Theme = require(script.Parent.Parent.Theme)
local AssetRegistry = require(script.Parent.Parent.AssetRegistry)
local MedievalKit = require(script.Parent.Parent.Components.MedievalKit)

local StyleGalleryView = {}

function StyleGalleryView.Render(container: Frame, onClose: () -> ())
	Theme.ClearChildren(container)

	local header = Theme.MakeFrame(container, UDim2.new(1, 0, 0, 44), nil, Theme.ChromeIron, 0)
	Theme.Corner(header, Theme.RadiusFrame)
	Theme.Stroke(header, Theme.BorderGold, 1.2)
	Theme.Padding(header, 12, 6)

	Theme.MakeLabel(
		header,
		"UI STYLE GALLERY  •  CANDLELIT IRON, SLATE & PARCHMENT",
		UDim2.new(1, -220, 1, 0),
		nil,
		15,
		Theme.GoldBright,
		true,
		Enum.TextXAlignment.Left,
		Theme.FontDisplay
	)
	local backBtn = MedievalKit.ForgedButton(header, "Return to Dashboard", UDim2.new(0, 196, 0, 30), UDim2.new(1, -196, 0.5, -15), {
		Variant = "Primary",
	})
	backBtn.MouseButton1Click:Connect(onClose)

	local scroll = Theme.MakeScrollList(container, UDim2.new(1, 0, 1, -54), UDim2.new(0, 0, 0, 54), 12)

	-- Section 1: Forged Buttons & Ribbon Tabs
	local s1, _, b1 = MedievalKit.LedgerPanel(scroll, "1. FORGED BUTTONS & RIBBON TABS", UDim2.new(1, 0, 0, 146), nil, { GoldBorder = false })
	s1.LayoutOrder = 1
	local variants: { { Name: string, Var: MedievalKit.ButtonVariant, Hotkey: string? } } = {
		{ Name = "Primary Gold", Var = "Primary", Hotkey = "E" },
		{ Name = "Forged Iron", Var = "Iron", Hotkey = nil },
		{ Name = "Crimson Wax", Var = "Crimson", Hotkey = nil },
		{ Name = "Aged Verdant", Var = "Verdant", Hotkey = nil },
		{ Name = "Cold Slate", Var = "Slate", Hotkey = nil },
		{ Name = "Disabled", Var = "Primary", Hotkey = nil },
	}
	for i, item in ipairs(variants) do
		MedievalKit.ForgedButton(b1, item.Name, UDim2.new(0.16, -6, 0, 38), UDim2.new((i - 1) * 0.166, 0, 0, 0), {
			Variant = item.Var,
			Disabled = item.Name == "Disabled",
			Hotkey = item.Hotkey,
		})
	end

	local tabRow = Theme.MakeFrame(b1, UDim2.new(1, 0, 0, 36), UDim2.new(0, 0, 0, 48), Theme.BgInset, 0.4)
	MedievalKit.RibbonTab(tabRow, "Active Tab", true, UDim2.new(0, 140, 0, 32), UDim2.new(0, 4, 0, 2))
	MedievalKit.RibbonTab(tabRow, "Priority Inbox", false, UDim2.new(0, 162, 0, 32), UDim2.new(0, 152, 0, 2), { Count = 3, UseWaxCount = true })
	MedievalKit.RibbonTab(tabRow, "Chronicle Feed", false, UDim2.new(0, 150, 0, 32), UDim2.new(0, 322, 0, 2))

	-- Section 2: Wax Seals & Risk Chips
	local s2, _, b2 = MedievalKit.LedgerPanel(scroll, "2. WAX SEALS & STATUS CHIPS", UDim2.new(1, 0, 0, 156), nil, { GoldBorder = false })
	s2.LayoutOrder = 2

	local counterSeal, _ = MedievalKit.WaxSealBadge(b2, { Mode = "Counter", Count = 3, SizePx = 38, AlwaysVisible = true })
	counterSeal.Position = UDim2.new(0, 8, 0, 8)
	Theme.MakeLabel(b2, "Priority Alert", UDim2.new(0, 110, 0, 20), UDim2.new(0, 56, 0, 16), 14, Theme.TextSecondary, false)

	local sabSeal, _ = MedievalKit.WaxSealBadge(b2, { Mode = "CrossedStamp", Text = "SABOTAGED", SizePx = 68, AlwaysVisible = true })
	sabSeal.Position = UDim2.new(0, 188, 0, 4)
	local decSeal, _ = MedievalKit.WaxSealBadge(b2, { Mode = "CrossedStamp", Text = "SEALED", SizePx = 68, AlwaysVisible = true })
	decSeal.Position = UDim2.new(0, 296, 0, 4)

	local chips: { { Label: string, Tone: MedievalKit.ChipTone } } = {
		{ Label = "POWER-UP", Tone = "Verdant" },
		{ Label = "SABOTAGE", Tone = "Crimson" },
		{ Label = "INJURED 3d", Tone = "Crimson" },
		{ Label = "SCOUTING 60%", Tone = "Slate" },
		{ Label = "SHAKEN UNDER PRESSURE", Tone = "Gold" },
		{ Label = "EXTREME RISK", Tone = "Crimson" },
	}
	for i, ch in ipairs(chips) do
		local xOff = (i - 1) % 3
		local yOff = math.floor((i - 1) / 3)
		MedievalKit.RiskChip(b2, ch.Label, ch.Tone, UDim2.new(0.19, -4, 0, 28), UDim2.new(0.41 + xOff * 0.196, 0, 0, 6 + yOff * 36), false)
	end

	-- Section 3 & 4: 1-20 Stat Bars & Worst-Case Hero Card / Selective Parchment Card
	local rowMid = Theme.MakeFrame(scroll, UDim2.new(1, 0, 0, 276), nil, Theme.BgVoid, 1)
	rowMid.LayoutOrder = 3

	local _, _, b3 = MedievalKit.LedgerPanel(rowMid, "3. 1-20 STAT BARS & WORST-CASE HERO", UDim2.new(0.50, -6, 1, 0), nil, { GoldBorder = true })
	MedievalKit.PortraitFrame(b3, "Tank", 74, UDim2.new(0, 0, 0, 2), { InjuredDays = 3, ScarCount = 2, VeteranRank = "V" })
	Theme.MakeLabel(b3, "Bartholomew Ironshield", UDim2.new(1, -88, 0, 24), UDim2.new(0, 86, 0, 2), 18, Theme.TextPrimary, true, Enum.TextXAlignment.Left, Theme.FontDisplay)
	Theme.MakeLabel(b3, "Tank  •  OVR 78  •  Tenure 142d  •  Kills 38", UDim2.new(1, -88, 0, 20), UDim2.new(0, 86, 0, 28), 14, Theme.GoldMuted, false, Enum.TextXAlignment.Left, Theme.FontMono)
	MedievalKit.RiskChip(b3, "FRONTLINE", "Slate", UDim2.new(0, 118, 0, 22), UDim2.new(0, 86, 0, 52), false)

	MedievalKit.StatBar20(b3, "STR", 20, { Delta = 3, Size = UDim2.new(0.49, -2, 0, 38), Pos = UDim2.new(0, 0, 0, 86) })
	MedievalKit.StatBar20(b3, "VIT", 14, { Size = UDim2.new(0.49, -2, 0, 38), Pos = UDim2.new(0.51, 2, 0, 86) })
	MedievalKit.StatBar20(b3, "BRAVERY", 5, { Delta = -2, Size = UDim2.new(0.49, -2, 0, 38), Pos = UDim2.new(0, 0, 0, 132) })
	MedievalKit.StatBar20(b3, "COMPOSURE", 8, { Veiled = true, WarningTag = "Shaken Under Pressure", Size = UDim2.new(0.49, -2, 0, 56), Pos = UDim2.new(0.51, 2, 0, 132) })

	-- Section 4: Selective Parchment Card (Worst-Case Long Poaching Letter)
	local _, _, b4 = MedievalKit.ParchmentCard(rowMid, "Poaching Ultimatum", UDim2.new(0.50, -6, 1, 0), UDim2.new(0.50, 6, 0, 0), {
		Subtitle = "OBSIDIAN VANGUARD  •  EXPIRES IN 3d",
		WaxSealText = "!",
		WaxSealStamped = false,
	})
	local bodyTxt = Theme.MakeLabel(
		b4,
		"Dear Guildmaster, Rival Guild 'Obsidian Vanguard' formally extends a lucrative transfer offer of 4,250 Gold for your veteran Tank Bartholomew Ironshield. Respond within 3 days before the offer expires.",
		UDim2.new(1, 0, 0, 108),
		UDim2.new(0, 0, 0, 0),
		14,
		Theme.InkSepia,
		false,
		Enum.TextXAlignment.Left,
		Theme.FontBody
	)
	bodyTxt.TextStrokeTransparency = 1
	bodyTxt.TextYAlignment = Enum.TextYAlignment.Top

	MedievalKit.ForgedButton(b4, "Accept 4,250 Gold", UDim2.new(0.48, -2, 0, 38), UDim2.new(0, 0, 1, -46), { Variant = "Verdant" })
	MedievalKit.ForgedButton(b4, "Reject Offer", UDim2.new(0.48, -2, 0, 38), UDim2.new(0.52, 2, 1, -46), { Variant = "Crimson" })

	-- Section 5: Progress Tracks & Asset Slot Fallbacks
	local s5, _, b5 = MedievalKit.LedgerPanel(scroll, "5. PARALLEL PROGRESS TRACKS & ASSET SLOTS", UDim2.new(1, 0, 0, 224), nil, { GoldBorder = false })
	s5.LayoutOrder = 4

	MedievalKit.ProgressTrack(b5, "Squad Alpha: Obsidian Crypts", "Sabotage Run • Iron Phalanx", 0.65, "2d left", "Crimson", UDim2.new(0.52, -8, 0, 52), UDim2.new(0, 0, 0, 0))
	MedievalKit.ProgressTrack(b5, "Infirmary: Bartholomew Ironshield", "Bruised Ribs • Chief Physician", 0.40, "3d left", "Slate", UDim2.new(0.52, -8, 0, 52), UDim2.new(0, 0, 0, 58))
	MedievalKit.ProgressTrack(b5, "Scouting: Unidentified Prospect", "Fog-of-War Probe • Spymaster", 0.80, "1d left", "Verdant", UDim2.new(0.52, -8, 0, 52), UDim2.new(0, 0, 0, 116))

	local assetRow = Theme.MakeFrame(b5, UDim2.new(0.48, 0, 0, 116), UDim2.new(0.52, 6, 0, 20), Theme.ChromeIron, 1)
	local arLay = Instance.new("UIListLayout")
	arLay.SortOrder = Enum.SortOrder.LayoutOrder
	arLay.FillDirection = Enum.FillDirection.Horizontal
	arLay.VerticalAlignment = Enum.VerticalAlignment.Center
	arLay.Padding = UDim.new(0, 10)
	arLay.Parent = assetRow

	local a1 = AssetRegistry.RenderSlot(assetRow, "Portrait:Mage", UDim2.new(0, 82, 0, 96))
	a1.LayoutOrder = 1
	local a2 = AssetRegistry.RenderSlot(assetRow, "Item:Weapon", UDim2.new(0, 82, 0, 82))
	a2.LayoutOrder = 2
	local a3 = AssetRegistry.RenderSlot(assetRow, "Item:Artifact", UDim2.new(0, 82, 0, 82))
	a3.LayoutOrder = 3
	local a4 = AssetRegistry.RenderSlot(assetRow, "Boss:iron_warlord", UDim2.new(0, 148, 0, 106))
	a4.LayoutOrder = 4
end

return StyleGalleryView

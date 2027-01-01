--!strict

-- Dark Medieval Guild Chronicle — Reusable Stylized Component Kit
-- Built on Theme.luau tokens & AssetRegistry.luau aspect-locked slots.

local TweenService = game:GetService("TweenService")

local SettingsStore = require(script.Parent.Parent.Parent.Controllers.SettingsStore)
local Theme = require(script.Parent.Parent.Theme)
local AssetRegistry = require(script.Parent.Parent.AssetRegistry)

export type ButtonVariant = "Primary" | "Iron" | "Crimson" | "Verdant" | "Slate" | "Parchment"
export type ChipTone = "Gold" | "Crimson" | "Verdant" | "Slate" | "Neutral"

export type PanelOpts = {
	GoldBorder: boolean?,
	HeaderHeight: number?,
	PaddingX: number?,
	PaddingY: number?,
	ShowRivets: boolean?,
	BgColor: Color3?,
}

export type ParchmentOpts = {
	HeaderHeight: number?,
	PaddingX: number?,
	PaddingY: number?,
	WaxSealText: string?,
	WaxSealStamped: boolean?,
	Subtitle: string?,
}

export type ButtonOpts = {
	Variant: ButtonVariant?,
	Disabled: boolean?,
	TextSize: number?,
	Hotkey: string?,
	AlignX: Enum.TextXAlignment?,
}

export type WaxSealOpts = {
	Mode: "Counter" | "CrossedStamp" | "Charter",
	Count: number?,
	Text: string?,
	SizePx: number?,
	AlwaysVisible: boolean?,
}

export type RibbonTabOpts = {
	Count: number?,
	TextSize: number?,
	UseWaxCount: boolean?,
}

export type StatBarOpts = {
	Delta: number?,
	Veiled: boolean?,
	WarningTag: string?,
	MaxValue: number?,
	Size: UDim2?,
	Pos: UDim2?,
}

export type PortraitOpts = {
	InjuredDays: number?,
	ScarCount: number?,
	VeteranRank: string?,
	AccentColor: Color3?,
}

local MedievalKit = {}

local function lighten(c: Color3, amount: number): Color3
	return Color3.new(
		math.clamp(c.R + amount, 0, 1),
		math.clamp(c.G + amount, 0, 1),
		math.clamp(c.B + amount, 0, 1)
	)
end

local function resolveToneColors(tone: ChipTone, onParchment: boolean?): (Color3, Color3, Color3)
	-- returns (borderColor, textColor, bgFill)
	if onParchment then
		if tone == "Crimson" then
			return Color3.fromRGB(142, 36, 32), Color3.fromRGB(122, 26, 22), Color3.fromRGB(214, 190, 162)
		elseif tone == "Verdant" then
			return Color3.fromRGB(64, 98, 62), Color3.fromRGB(46, 78, 45), Color3.fromRGB(198, 204, 174)
		elseif tone == "Slate" then
			return Color3.fromRGB(64, 90, 112), Color3.fromRGB(48, 70, 88), Color3.fromRGB(196, 200, 186)
		elseif tone == "Gold" then
			return Color3.fromRGB(146, 106, 34), Color3.fromRGB(108, 74, 18), Color3.fromRGB(218, 200, 158)
		end
		return Color3.fromRGB(110, 88, 61), Theme.InkSepia, Color3.fromRGB(208, 192, 162)
	end

	local sem = Theme.GetSemantic()
	if tone == "Crimson" then
		return Theme.WaxCrimson, sem.Danger, Color3.fromRGB(52, 26, 24)
	elseif tone == "Verdant" then
		return Theme.Verdant, sem.Positive, Color3.fromRGB(28, 42, 29)
	elseif tone == "Slate" then
		return Theme.SlateBlue, sem.Info, Color3.fromRGB(28, 38, 46)
	elseif tone == "Gold" then
		return Theme.BorderGold, Theme.GoldBright, Color3.fromRGB(48, 39, 26)
	end
	return Theme.Border, Theme.TextSecondary, Theme.BgInset
end

local function placeCornerRivets(panel: Frame, color: Color3)
	local offsets = {
		UDim2.new(0, 5, 0, 5),
		UDim2.new(1, -10, 0, 5),
		UDim2.new(0, 5, 1, -10),
		UDim2.new(1, -10, 1, -10),
	}
	for _, pos in ipairs(offsets) do
		local rivet = Theme.MakeFrame(panel, UDim2.new(0, 5, 0, 5), pos, color, 0.08)
		rivet.Rotation = 45
		rivet.ZIndex = panel.ZIndex + 3
		Theme.Stroke(rivet, Color3.fromRGB(24, 18, 14), 1)
	end
end

local function placeBracketCorners(target: Frame, color: Color3)
	local tlH = Theme.MakeFrame(target, UDim2.new(0, 10, 0, 2), UDim2.new(0, 0, 0, 0), color, 0.1)
	local tlV = Theme.MakeFrame(target, UDim2.new(0, 2, 0, 10), UDim2.new(0, 0, 0, 0), color, 0.1)
	local brH = Theme.MakeFrame(target, UDim2.new(0, 10, 0, 2), UDim2.new(1, -10, 1, -2), color, 0.1)
	local brV = Theme.MakeFrame(target, UDim2.new(0, 2, 0, 10), UDim2.new(1, -2, 1, -10), color, 0.1)
	tlH.ZIndex = target.ZIndex + 2
	tlV.ZIndex = target.ZIndex + 2
	brH.ZIndex = target.ZIndex + 2
	brV.ZIndex = target.ZIndex + 2
end

local function resolveVariantColors(variant: ButtonVariant): (Color3, Color3, Color3)
	-- returns (bgColor, strokeColor, textColor) — all verified >= 5.9:1 WCAG AA
	if variant == "Primary" then
		return Color3.fromRGB(200, 155, 60), Color3.fromRGB(236, 204, 124), Theme.InkOnGold
	elseif variant == "Crimson" then
		return Theme.WaxCrimson, Color3.fromRGB(204, 102, 92), Theme.TextPrimary
	elseif variant == "Verdant" then
		return Color3.fromRGB(58, 92, 57), Color3.fromRGB(137, 196, 132), Theme.TextPrimary
	elseif variant == "Slate" then
		return Color3.fromRGB(58, 87, 110), Color3.fromRGB(150, 192, 222), Theme.TextPrimary
	elseif variant == "Parchment" then
		return Color3.fromRGB(64, 48, 36), Color3.fromRGB(110, 88, 61), Color3.fromRGB(237, 226, 206)
	end
	return Color3.fromRGB(48, 41, 36), Theme.BorderLight, Theme.TextPrimary
end

-- 1. Wax Seal Badge (Counter disc, Dignified Charter seal, or Crossed-Out Stamp)
function MedievalKit.WaxSealBadge(parent: Instance, opts: WaxSealOpts): (Frame, TextLabel)
	local sz = opts.SizePx or (if opts.Mode == "CrossedStamp" then 72 elseif opts.Mode == "Charter" then 44 else 20)
	local seal = Theme.MakeFrame(parent, UDim2.new(0, sz, 0, sz), nil, Theme.WaxCrimson, 0)
	seal.ZIndex = (parent:IsA("GuiObject") and parent.ZIndex or 1) + 4
	Theme.Corner(seal, math.floor(sz / 2))
	Theme.Stroke(seal, Color3.fromRGB(198, 108, 92), if opts.Mode ~= "Counter" then 1.8 else 1.2)

	local inner = Theme.MakeFrame(
		seal,
		UDim2.new(1, -math.max(4, math.floor(sz * 0.16)), 1, -math.max(4, math.floor(sz * 0.16))),
		UDim2.new(0.5, 0, 0.5, 0),
		Color3.fromRGB(110, 24, 20),
		0.15
	)
	inner.AnchorPoint = Vector2.new(0.5, 0.5)
	inner.ZIndex = seal.ZIndex + 1
	Theme.Corner(inner, math.floor(sz / 2))
	Theme.Stroke(inner, Color3.fromRGB(228, 186, 114), 1)

	if opts.Mode == "Charter" then
		-- Dignified uncrossed crimson wax seal with gold embossed diamond & monogram
		local crest = Theme.MakeFrame(inner, UDim2.new(0.58, 0, 0.58, 0), UDim2.new(0.5, 0, 0.5, 0), Theme.Gold, 0.72)
		crest.AnchorPoint = Vector2.new(0.5, 0.5)
		crest.Rotation = 45
		crest.ZIndex = inner.ZIndex + 1
		Theme.Stroke(crest, Theme.GoldBright, 1)

		local lbl = Theme.MakeLabel(
			seal,
			opts.Text or "G",
			UDim2.new(1, 0, 1, 0),
			nil,
			math.max(14, math.floor(sz * 0.40)),
			Theme.GoldBright,
			true,
			Enum.TextXAlignment.Center,
			Theme.FontDisplay
		)
		lbl.ZIndex = crest.ZIndex + 1
		seal.Visible = true
		return seal, lbl
	end

	if opts.Mode == "CrossedStamp" then
		local slash1 = Theme.MakeFrame(seal, UDim2.new(0.86, 0, 0, 2), UDim2.new(0.5, 0, 0.5, 0), Color3.fromRGB(237, 226, 206), 0.15)
		slash1.AnchorPoint = Vector2.new(0.5, 0.5)
		slash1.Rotation = 35
		slash1.ZIndex = seal.ZIndex + 2

		local slash2 = Theme.MakeFrame(seal, UDim2.new(0.86, 0, 0, 2), UDim2.new(0.5, 0, 0.5, 0), Color3.fromRGB(237, 226, 206), 0.15)
		slash2.AnchorPoint = Vector2.new(0.5, 0.5)
		slash2.Rotation = -35
		slash2.ZIndex = seal.ZIndex + 2

		local ribbon = Theme.MakeFrame(seal, UDim2.new(1, 18, 0, 22), UDim2.new(0.5, 0, 0.5, 0), Color3.fromRGB(36, 22, 20), 0.04)
		ribbon.AnchorPoint = Vector2.new(0.5, 0.5)
		ribbon.Rotation = -10
		ribbon.ZIndex = seal.ZIndex + 3
		Theme.Corner(ribbon, Theme.RadiusSharp)
		Theme.Stroke(ribbon, Theme.Gold, 1.2)

		local lbl = Theme.MakeLabel(
			ribbon,
			opts.Text or "SEALED",
			UDim2.new(1, -6, 1, 0),
			UDim2.new(0, 3, 0, 0),
			14,
			Theme.GoldBright,
			true,
			Enum.TextXAlignment.Center,
			Theme.FontDisplay
		)
		lbl.ZIndex = ribbon.ZIndex + 1
		return seal, lbl
	end

	local countVal = opts.Count or 0
	local lbl = Theme.MakeLabel(
		seal,
		opts.Text or tostring(countVal),
		UDim2.new(1, 0, 1, 0),
		nil,
		14,
		Theme.TextPrimary,
		true,
		Enum.TextXAlignment.Center,
		Theme.FontMono
	)
	lbl.ZIndex = seal.ZIndex + 2
	seal.Visible = (opts.AlwaysVisible == true) or (countVal > 0)
	return seal, lbl
end

-- 2. Forged Iron / Burnished Gold Button with physical 1-2px press offset
function MedievalKit.ForgedButton(
	parent: Instance,
	label: string,
	size: UDim2,
	pos: UDim2?,
	opts: ButtonOpts?
): TextButton
	local isDisabled = (opts and opts.Disabled == true) or false
	local variant: ButtonVariant = (opts and opts.Variant) or "Iron"
	local baseBg, baseStroke, baseText = resolveVariantColors(variant)
	if isDisabled then
		baseBg = Theme.BtnDisabled
		baseStroke = Color3.fromRGB(68, 56, 44)
		baseText = Theme.TextMuted
	end

	local highContrast = SettingsStore.Get().HighContrastText
	local restPos = pos or UDim2.new(0, 0, 0, 0)
	local pressPos = UDim2.new(restPos.X.Scale, restPos.X.Offset, restPos.Y.Scale, restPos.Y.Offset + 2)

	local b = Instance.new("TextButton")
	b.Size = size
	b.Position = restPos
	b.BackgroundColor3 = baseBg
	b.BackgroundTransparency = if isDisabled then 0.15 else 0
	b.Text = label
	b.TextSize = math.max(14, (opts and opts.TextSize) or 14)
	b.TextColor3 = baseText
	b.TextStrokeColor3 = Theme.TextOutline
	b.TextStrokeTransparency = if highContrast and not isDisabled then 0.35 else 1
	b.Font = Theme.FontUI
	b.TextXAlignment = (opts and opts.AlignX) or Enum.TextXAlignment.Center
	b.BorderSizePixel = 0
	b.AutoButtonColor = false
	b.Active = not isDisabled
	b.Selectable = not isDisabled
	if not isDisabled then
		b.SelectionImageObject = Theme.MakeFocusRing()
	end
	b.Parent = parent

	Theme.Corner(b, Theme.RadiusCard)
	local stroke = Theme.Stroke(b, baseStroke, if variant == "Primary" and not isDisabled then 1.5 else 1.2)

	-- Top bevel glint + bottom recessed forged shadow (tactile plate feel)
	if not isDisabled then
		local glint = Theme.MakeFrame(b, UDim2.new(1, -6, 0, 1), UDim2.new(0, 3, 0, 1), Color3.fromRGB(255, 244, 218), 0.42)
		glint.ZIndex = b.ZIndex + 1
		local foot = Theme.MakeFrame(b, UDim2.new(1, -4, 0, 2), UDim2.new(0, 2, 1, -2), Color3.fromRGB(16, 12, 10), 0.45)
		foot.ZIndex = b.ZIndex + 1
	end

	if opts and opts.Hotkey and opts.Hotkey ~= "" then
		local btnPad = Instance.new("UIPadding")
		btnPad.PaddingRight = UDim.new(0, 30)
		btnPad.Parent = b
		local hk = Theme.MakeFrame(b, UDim2.new(0, 22, 0, 18), UDim2.new(1, 2, 0.5, -9), Color3.fromRGB(28, 21, 16), 0.15)
		hk.ZIndex = b.ZIndex + 2
		Theme.Corner(hk, Theme.RadiusSharp)
		Theme.Stroke(hk, baseStroke, 1)
		local hkLbl = Theme.MakeLabel(hk, opts.Hotkey, UDim2.new(1, 0, 1, 0), nil, 14, Theme.TextPrimary, true, Enum.TextXAlignment.Center, Theme.FontMono)
		hkLbl.ZIndex = hk.ZIndex + 1
	end

	if not isDisabled then
		local hoverBg = lighten(baseBg, 0.08)
		local pressBg = lighten(baseBg, -0.06)
		local hoverStroke = Theme.GoldBright

		local function applyVisual(bg: Color3, st: Color3, p: UDim2, dur: number)
			if SettingsStore.Get().ReduceMotion then
				b.BackgroundColor3 = bg
				stroke.Color = st
				b.Position = p
			else
				local ti = TweenInfo.new(dur, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
				TweenService:Create(b, ti, { BackgroundColor3 = bg, Position = p }):Play()
				TweenService:Create(stroke, ti, { Color = st }):Play()
			end
		end

		b.MouseEnter:Connect(function() applyVisual(hoverBg, hoverStroke, restPos, 0.10) end)
		b.MouseLeave:Connect(function() applyVisual(baseBg, baseStroke, restPos, 0.10) end)
		b.SelectionGained:Connect(function() applyVisual(hoverBg, hoverStroke, restPos, 0.10) end)
		b.SelectionLost:Connect(function() applyVisual(baseBg, baseStroke, restPos, 0.10) end)
		b.MouseButton1Down:Connect(function() applyVisual(pressBg, hoverStroke, pressPos, 0.05) end)
		b.MouseButton1Up:Connect(function() applyVisual(hoverBg, hoverStroke, restPos, 0.08) end)
	end

	return b
end

-- 3. Ledger Panel (Forged Iron / Slate-Vellum outer frame + brass rivets + serif header)
function MedievalKit.LedgerPanel(
	parent: Instance,
	title: string,
	size: UDim2,
	pos: UDim2?,
	opts: PanelOpts?
): (Frame, Frame, Frame)
	local goldBorder = (opts and opts.GoldBorder == true) or false
	local headerH = (opts and opts.HeaderHeight) or 40
	local padX = (opts and opts.PaddingX) or Theme.SpaceMD
	local padY = (opts and opts.PaddingY) or 10

	local panel = Theme.MakeFrame(parent, size, pos, (opts and opts.BgColor) or Theme.ChromeIron, 0.01)
	Theme.Corner(panel, Theme.RadiusFrame)
	Theme.Stroke(panel, if goldBorder then Theme.BorderGold else Theme.Border, if goldBorder then 1.4 else 1.2)
	Theme.ApplyGradient(panel, Color3.fromRGB(255, 255, 255), Color3.fromRGB(224, 214, 202), 90)

	local topGlint = Theme.MakeFrame(panel, UDim2.new(1, -12, 0, 1), UDim2.new(0, 6, 0, 1), Theme.BorderLight, 0.42)
	topGlint.ZIndex = panel.ZIndex + 2
	local botBevel = Theme.MakeFrame(panel, UDim2.new(1, -6, 0, 2), UDim2.new(0, 3, 1, -2), Color3.fromRGB(12, 10, 9), 0.35)
	botBevel.ZIndex = panel.ZIndex + 2

	if not opts or opts.ShowRivets ~= false then
		placeCornerRivets(panel, if goldBorder then Theme.Gold else Theme.BorderLight)
	end

	local head = Theme.MakeFrame(panel, UDim2.new(1, 0, 0, headerH), UDim2.new(0, 0, 0, 0), Theme.SlateVellum, 0.20)
	Theme.Corner(head, Theme.RadiusFrame)
	local sep = Theme.MakeFrame(panel, UDim2.new(1, 0, 0, 1), UDim2.new(0, 0, 0, headerH), if goldBorder then Theme.BorderGold else Theme.Border, 0.25)
	sep.ZIndex = panel.ZIndex + 2

	Theme.MakeLabel(
		head,
		title,
		UDim2.new(0.56, -12, 1, 0),
		UDim2.new(0, 14, 0, 0),
		14,
		Theme.GoldBright,
		true,
		Enum.TextXAlignment.Left,
		Theme.FontDisplay
	)

	local rightSlot = Theme.MakeFrame(head, UDim2.new(0.46, -14, 1, -8), UDim2.new(0.54, 0, 0, 4), Theme.ChromeIron, 1)
	local body = Theme.MakeFrame(panel, UDim2.new(1, 0, 1, -(headerH + 1)), UDim2.new(0, 0, 0, headerH + 1), Theme.ChromeIron, 1)
	Theme.Padding(body, padX, padY)

	return panel, rightSlot, body
end

-- 4. Selective Warm Aged Parchment Card (#DFD0B2 + sepia ink #261E18)
function MedievalKit.ParchmentCard(
	parent: Instance,
	title: string,
	size: UDim2,
	pos: UDim2?,
	opts: ParchmentOpts?
): (Frame, Frame, Frame)
	local headerH = (opts and opts.HeaderHeight) or 42
	local padX = (opts and opts.PaddingX) or Theme.SpaceLG
	local padY = (opts and opts.PaddingY) or Theme.SpaceMD

	local card = Theme.MakeFrame(parent, size, pos, Theme.SurfaceParchment, 0)
	Theme.Corner(card, Theme.RadiusFrame)
	Theme.Stroke(card, Theme.Border, 1.8)
	Theme.ApplyGradient(card, Color3.fromRGB(255, 252, 246), Color3.fromRGB(232, 218, 194), 100)

	local innerBorder = Theme.MakeFrame(card, UDim2.new(1, -10, 1, -10), UDim2.new(0, 5, 0, 5), Theme.SurfaceParchment, 1)
	innerBorder.ZIndex = card.ZIndex + 1
	Theme.Corner(innerBorder, Theme.RadiusSharp)
	Theme.Stroke(innerBorder, Color3.fromRGB(162, 134, 96), 1)

	placeBracketCorners(innerBorder, Color3.fromRGB(110, 88, 61))

	local head = Theme.MakeFrame(card, UDim2.new(1, -16, 0, headerH), UDim2.new(0, 8, 0, 6), Theme.SurfaceParchment, 1)
	head.ZIndex = card.ZIndex + 2

	local titleLbl = Theme.MakeLabel(
		head,
		title,
		UDim2.new(0.70, -8, 0, 24),
		UDim2.new(0, 8, 0, if opts and opts.Subtitle then 2 else 8),
		16,
		Theme.InkSepia,
		true,
		Enum.TextXAlignment.Left,
		Theme.FontDisplay
	)
	titleLbl.TextStrokeTransparency = 1
	titleLbl.ZIndex = head.ZIndex + 1

	if opts and opts.Subtitle then
		local sub = Theme.MakeLabel(
			head,
			opts.Subtitle,
			UDim2.new(0.70, -8, 0, 18),
			UDim2.new(0, 8, 0, 24),
			14,
			Theme.InkSepiaMuted,
			false,
			Enum.TextXAlignment.Left,
			Theme.FontMono
		)
		sub.TextStrokeTransparency = 1
		sub.ZIndex = head.ZIndex + 1
	end

	local rightSlot = Theme.MakeFrame(head, UDim2.new(0.32, -8, 1, -4), UDim2.new(0.68, 0, 0, 2), Theme.SurfaceParchment, 1)
	rightSlot.ZIndex = head.ZIndex + 1

	local sep = Theme.MakeFrame(card, UDim2.new(1, -24, 0, 1), UDim2.new(0, 12, 0, headerH + 8), Color3.fromRGB(142, 114, 78), 0.25)
	sep.ZIndex = card.ZIndex + 2

	if opts and opts.WaxSealText then
		local isCharter = (not opts.WaxSealStamped) and (opts.WaxSealText == "G" or opts.WaxSealText == "I" or opts.WaxSealText == "CHARTER")
		local sealFrame = MedievalKit.WaxSealBadge(card, {
			Mode = if opts.WaxSealStamped then "CrossedStamp" elseif isCharter then "Charter" else "Counter",
			Text = if isCharter then "G" else opts.WaxSealText,
			SizePx = if opts.WaxSealStamped then 64 elseif isCharter then 42 else 36,
			AlwaysVisible = true,
		})
		sealFrame.AnchorPoint = Vector2.new(1, 0)
		sealFrame.Position = UDim2.new(1, -14, 0, 10)
	end

	-- Ornamental manuscript footer rule (prevents tall parchments feeling like blank beige slabs)
	local footRule = Theme.MakeFrame(card, UDim2.new(1, -32, 0, 1), UDim2.new(0, 16, 1, -13), Color3.fromRGB(142, 114, 78), 0.40)
	footRule.ZIndex = card.ZIndex + 2
	local footDiamond = Theme.MakeFrame(card, UDim2.new(0, 6, 0, 6), UDim2.new(0.5, 0, 1, -12), Color3.fromRGB(142, 114, 78), 0.25)
	footDiamond.AnchorPoint = Vector2.new(0.5, 0.5)
	footDiamond.Rotation = 45
	footDiamond.ZIndex = card.ZIndex + 3

	local body = Theme.MakeFrame(card, UDim2.new(1, 0, 1, -(headerH + 14)), UDim2.new(0, 0, 0, headerH + 10), Theme.SurfaceParchment, 1)
	body.ZIndex = card.ZIndex + 2
	Theme.Padding(body, padX, padY)

	return card, rightSlot, body
end

-- 5. Ribbon / Bookmark Tab
function MedievalKit.RibbonTab(
	parent: Instance,
	label: string,
	active: boolean,
	size: UDim2,
	pos: UDim2?,
	opts: RibbonTabOpts?
): TextButton
	local hasCount = opts ~= nil and opts.Count ~= nil and (opts.Count :: number) > 0
	local b = Instance.new("TextButton")
	b.Size = size
	b.Position = pos or UDim2.new(0, 0, 0, 0)
	b.BackgroundColor3 = if active then Theme.SlateVellum else Theme.BgInset
	b.Text = label
	b.TextSize = math.max(14, (opts and opts.TextSize) or 14)
	b.TextColor3 = if active then Theme.GoldBright else Theme.TextSecondary
	b.Font = if active then Theme.FontUI else Theme.FontBody
	b.BorderSizePixel = 0
	b.AutoButtonColor = false
	b.Selectable = true
	b.SelectionImageObject = Theme.MakeFocusRing()
	if hasCount then
		b.TextXAlignment = Enum.TextXAlignment.Left
		local pad = Instance.new("UIPadding")
		pad.PaddingLeft = UDim.new(0, 10)
		pad.Parent = b
	end
	b.Parent = parent

	Theme.Corner(b, Theme.RadiusSharp)
	Theme.Stroke(b, if active then Theme.BorderGold else Theme.Border, if active then 1.2 else 1)

	local indicator = Theme.MakeFrame(b, UDim2.new(1, 0, 0, 2), UDim2.new(0, 0, 1, -2), Theme.Gold, if active then 0 else 1)
	indicator.Name = "ActiveBar"
	indicator.ZIndex = b.ZIndex + 1

	if opts and opts.UseWaxCount then
		local badge, _ = MedievalKit.WaxSealBadge(b, {
			Mode = "Counter",
			Count = opts.Count or 0,
			SizePx = 20,
		})
		badge.Name = "TabCountBadge"
		badge.AnchorPoint = Vector2.new(1, 0.5)
		badge.Position = UDim2.new(1, -5, 0.5, 0)
	end

	return b
end

-- 6. Risk / Status Chip (tightly paired shape pip + text, centered cleanly at any width)
function MedievalKit.RiskChip(
	parent: Instance,
	label: string,
	tone: ChipTone,
	size: UDim2,
	pos: UDim2?,
	onParchment: boolean?
): Frame
	local borderCol, textCol, bgCol = resolveToneColors(tone, onParchment)
	local chip = Theme.MakeFrame(parent, size, pos, bgCol, 0)
	chip.ClipsDescendants = true
	Theme.Corner(chip, 3)
	Theme.Stroke(chip, borderCol, 1.2)

	local inner = Theme.MakeFrame(chip, UDim2.new(1, -10, 1, 0), UDim2.new(0.5, 0, 0, 0), bgCol, 1)
	inner.AnchorPoint = Vector2.new(0.5, 0)
	local layout = Instance.new("UIListLayout")
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.FillDirection = Enum.FillDirection.Horizontal
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	layout.VerticalAlignment = Enum.VerticalAlignment.Center
	layout.Padding = UDim.new(0, 6)
	layout.Parent = inner

	local pip = Theme.MakeFrame(inner, UDim2.new(0, 6, 0, 6), nil, borderCol, 0)
	pip.LayoutOrder = 1
	if tone == "Crimson" or tone == "Gold" then
		pip.Rotation = 45
	elseif tone == "Verdant" then
		Theme.Corner(pip, 3)
	end

	local lbl = Theme.MakeLabel(
		inner,
		label,
		UDim2.new(0, 0, 1, 0),
		nil,
		14,
		textCol,
		true,
		Enum.TextXAlignment.Left,
		Theme.FontUI
	)
	lbl.AutomaticSize = Enum.AutomaticSize.X
	lbl.TextWrapped = false
	lbl.TextTruncate = Enum.TextTruncate.AtEnd
	lbl.TextStrokeTransparency = 1
	lbl.LayoutOrder = 2
	return chip
end

-- 7. Segmented 1-20 Stat Bar (4 blocks of 5 pips + tabular value + optional delta / veil / warning)
function MedievalKit.StatBar20(
	parent: Instance,
	statLabel: string,
	value: number,
	opts: StatBarOpts?
): Frame
	local maxVal = (opts and opts.MaxValue) or 20
	local veiled = (opts and opts.Veiled == true) or false
	local delta = if opts then opts.Delta else nil
	local rowH = if opts and opts.WarningTag then 56 else 38
	local row = Theme.MakeFrame(parent, (opts and opts.Size) or UDim2.new(1, 0, 0, rowH), opts and opts.Pos, Theme.BgInset, 0.35)
	Theme.Corner(row, Theme.RadiusSharp)
	Theme.Stroke(row, Theme.Border, 1)
	Theme.Padding(row, 8, 4)

	local tierColor = if veiled then Theme.SlateBlueText
		elseif value >= 16 then Theme.GoldBright
		elseif value >= 12 then Theme.VerdantText
		elseif value >= 8 then Theme.TextPrimary
		else Theme.CrimsonText

	Theme.MakeLabel(row, statLabel, UDim2.new(0.45, 0, 0, 18), UDim2.new(0, 0, 0, 0), 14, Theme.TextSecondary, true, Enum.TextXAlignment.Left, Theme.FontUI)

	local valText = if veiled then "??" else string.format("%d/%d", math.clamp(value, 0, maxVal), maxVal)
	Theme.MakeLabel(row, valText, UDim2.new(0.32, 0, 0, 18), UDim2.new(0.45, 0, 0, 0), 14, tierColor, true, Enum.TextXAlignment.Right, Theme.FontMono)

	if delta and delta ~= 0 and not veiled then
		local dStr = if delta > 0 then ("+" .. tostring(delta)) else tostring(delta)
		local dCol = if delta > 0 then Theme.VerdantText else Theme.CrimsonText
		Theme.MakeLabel(row, dStr, UDim2.new(0.23, 0, 0, 18), UDim2.new(0.77, 0, 0, 0), 14, dCol, true, Enum.TextXAlignment.Right, Theme.FontMono)
	end

	-- 20-pip segmented track (grouped visually into 4 clusters of 5)
	local bar = Theme.MakeFrame(row, UDim2.new(1, 0, 0, 8), UDim2.new(0, 0, 0, 20), Theme.DeskObsidian, 0)
	Theme.Corner(bar, 2)
	local filledCount = if veiled then 0 else math.clamp(value, 0, maxVal)
	local pipW = 1 / maxVal
	for i = 1, maxVal do
		local isGroupEnd = (i % 5 == 0) and (i < maxVal)
		local pip = Theme.MakeFrame(
			bar,
			UDim2.new(pipW, if isGroupEnd then -3 else -1, 1, -2),
			UDim2.new((i - 1) * pipW, 0, 0, 1),
			if i <= filledCount then tierColor elseif veiled then Color3.fromRGB(48, 60, 72) else Color3.fromRGB(46, 40, 35),
			0
		)
		Theme.Corner(pip, 1)
	end

	if opts and opts.WarningTag and opts.WarningTag ~= "" then
		MedievalKit.RiskChip(row, opts.WarningTag, if veiled then "Slate" else "Crimson", UDim2.new(1, 0, 0, 18), UDim2.new(0, 0, 0, 31), false)
	end

	return row
end

-- 8. Parallel Operations Progress Track
function MedievalKit.ProgressTrack(
	parent: Instance,
	title: string,
	subtitle: string,
	progress01: number,
	daysText: string,
	tone: ChipTone,
	size: UDim2,
	pos: UDim2?
): Frame
	local borderCol, textCol, _ = resolveToneColors(tone, false)
	local row = Theme.MakeFrame(parent, size, pos, Theme.SlateVellum, 0)
	Theme.Corner(row, Theme.RadiusCard)
	Theme.Stroke(row, Theme.Border, 1)

	local accent = Theme.MakeFrame(row, UDim2.new(0, 3, 1, -8), UDim2.new(0, 0, 0, 4), borderCol, 0)
	Theme.Corner(accent, 1)

	local titleLbl = Theme.MakeLabel(row, title, UDim2.new(1, -104, 0, 18), UDim2.new(0, 10, 0, 4), 14, Theme.TextPrimary, true, Enum.TextXAlignment.Left, Theme.FontUI)
	titleLbl.TextTruncate = Enum.TextTruncate.AtEnd

	local subLbl = Theme.MakeLabel(row, subtitle, UDim2.new(1, -104, 0, 18), UDim2.new(0, 10, 0, 21), 14, Theme.TextMuted, false, Enum.TextXAlignment.Left, Theme.FontBody)
	subLbl.TextTruncate = Enum.TextTruncate.AtEnd

	Theme.MakeLabel(row, daysText, UDim2.new(0, 88, 0, 18), UDim2.new(1, -96, 0, 6), 14, textCol, true, Enum.TextXAlignment.Right, Theme.FontMono)

	local track = Theme.MakeFrame(row, UDim2.new(1, -20, 0, 6), UDim2.new(0, 10, 1, -10), Theme.DeskObsidian, 0)
	Theme.Corner(track, 2)
	Theme.Stroke(track, Theme.Border, 1)
	local fill = Theme.MakeFrame(track, UDim2.new(math.clamp(progress01, 0.03, 1), 0, 1, 0), nil, borderCol, 0)
	Theme.Corner(fill, 2)
	return row
end

-- 9. Portrait Frame (wraps AssetRegistry with badge slots)
function MedievalKit.PortraitFrame(
	parent: Instance,
	classId: string,
	sizePx: number,
	pos: UDim2?,
	opts: PortraitOpts?
): Frame
	local wrap = Theme.MakeFrame(parent, UDim2.new(0, sizePx, 0, sizePx), pos, Theme.BgInset, 1)
	AssetRegistry.RenderSlot(wrap, "Portrait:" .. classId, UDim2.new(1, 0, 1, 0), UDim2.new(0.5, 0, 0.5, 0), {
		Accent = opts and opts.AccentColor,
		LockAspect = true,
	}).AnchorPoint = Vector2.new(0.5, 0.5)

	if opts and opts.VeteranRank and opts.VeteranRank ~= "" then
		local rankBadge = Theme.MakeFrame(wrap, UDim2.new(0, 20, 0, 18), UDim2.new(0, -4, 0, -4), Theme.ChromeIron, 0)
		Theme.Corner(rankBadge, Theme.RadiusSharp)
		Theme.Stroke(rankBadge, Theme.Gold, 1)
		Theme.MakeLabel(rankBadge, opts.VeteranRank, UDim2.new(1, 0, 1, 0), nil, 14, Theme.GoldBright, true, Enum.TextXAlignment.Center, Theme.FontDisplay)
	end

	if opts and opts.InjuredDays and opts.InjuredDays > 0 then
		local inj = Theme.MakeFrame(wrap, UDim2.new(0, 30, 0, 18), UDim2.new(1, -26, 0, -4), Theme.WaxCrimson, 0)
		Theme.Corner(inj, Theme.RadiusSharp)
		Theme.Stroke(inj, Color3.fromRGB(220, 130, 118), 1)
		Theme.MakeLabel(inj, tostring(opts.InjuredDays) .. "d", UDim2.new(1, 0, 1, 0), nil, 14, Theme.TextPrimary, true, Enum.TextXAlignment.Center, Theme.FontMono)
	end

	if opts and opts.ScarCount and opts.ScarCount > 0 then
		local scarLabel = if opts.ScarCount == 1 then "1 Scar" else (tostring(opts.ScarCount) .. " Scars")
		local scar = Theme.MakeFrame(wrap, UDim2.new(1, 4, 0, 18), UDim2.new(0.5, 0, 1, 2), Color3.fromRGB(48, 28, 26), 0)
		scar.AnchorPoint = Vector2.new(0.5, 1)
		Theme.Corner(scar, Theme.RadiusSharp)
		Theme.Stroke(scar, Theme.CrimsonText, 1)
		Theme.MakeLabel(scar, scarLabel, UDim2.new(1, 0, 1, 0), nil, 14, Theme.CrimsonText, true, Enum.TextXAlignment.Center, Theme.FontUI)
	end

	return wrap
end

-- 10. Modal Frame (candlelit scrim + LedgerPanel/ParchmentCard + forged close button)
function MedievalKit.ModalFrame(
	parent: Instance,
	title: string,
	size: UDim2,
	useParchment: boolean?
): (Frame, Frame, Frame, TextButton)
	local scrim = Theme.MakeFrame(parent, UDim2.new(1, 0, 1, 0), nil, Theme.DeskObsidian, 0.35)
	scrim.Active = true
	scrim.ZIndex = 48

	local card: Frame
	local rightSlot: Frame
	local body: Frame
	if useParchment then
		card, rightSlot, body = MedievalKit.ParchmentCard(scrim, title, size, UDim2.new(0.5, 0, 0.5, 0))
	else
		card, rightSlot, body = MedievalKit.LedgerPanel(scrim, title, size, UDim2.new(0.5, 0, 0.5, 0), { GoldBorder = true })
	end
	card.AnchorPoint = Vector2.new(0.5, 0.5)
	card.ZIndex = 49

	local closeBtn = MedievalKit.ForgedButton(rightSlot, "X", UDim2.new(0, 32, 0, 28), UDim2.new(1, -32, 0.5, -14), {
		Variant = if useParchment then "Parchment" else "Crimson",
		TextSize = 14,
	})
	closeBtn.ZIndex = 51

	return scrim, card, body, closeBtn
end

-- 11. Medieval Gold Coin Icon (wraps circularly masked AssetRegistry Icon:GoldCoin)
function MedievalKit.GoldIcon(parent: Instance, sizePx: number, pos: UDim2?): Frame
	return AssetRegistry.RenderSlot(parent, "Icon:GoldCoin", UDim2.new(0, sizePx, 0, sizePx), pos, { LockAspect = true })
end

-- 12. Gold Currency Display ([Coin Icon] 2,500)
function MedievalKit.GoldAmount(
	parent: Instance,
	amount: number,
	opts: {
		SizePx: number?,
		TextSize: number?,
		Color: Color3?,
		Prefix: string?,
		Suffix: string?,
		ShowSign: boolean?,
		Size: UDim2?,
		Pos: UDim2?,
		AlignRight: boolean?,
	}?
): Frame
	local iconPx = (opts and opts.SizePx) or 16
	local txtSize = (opts and opts.TextSize) or 14
	local col = (opts and opts.Color) or Theme.GoldBright
	local rounded = math.floor(amount + 0.5)
	local sign = if rounded < 0 then "-" elseif (opts and opts.ShowSign and rounded > 0) then "+" else ""
	local s = tostring(math.abs(rounded))
	local out = s:reverse():gsub("(%d%d%d)", "%1,"):reverse()
	if out:sub(1, 1) == "," then
		out = out:sub(2)
	end
	local text = ((opts and opts.Prefix) or "") .. sign .. out .. ((opts and opts.Suffix) or "")

	local row = Theme.MakeFrame(parent, (opts and opts.Size) or UDim2.new(0, 0, 0, math.max(iconPx, 20)), opts and opts.Pos, Theme.BgVoid, 1)
	if not (opts and opts.Size) then
		row.AutomaticSize = Enum.AutomaticSize.X
	end
	local layout = Instance.new("UIListLayout")
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.FillDirection = Enum.FillDirection.Horizontal
	layout.VerticalAlignment = Enum.VerticalAlignment.Center
	layout.Padding = UDim.new(0, 4)
	if opts and opts.AlignRight then
		layout.HorizontalAlignment = Enum.HorizontalAlignment.Right
	end
	layout.Parent = row

	local icon = MedievalKit.GoldIcon(row, iconPx)
	icon.LayoutOrder = 1
	local lbl = Theme.MakeLabel(row, text, UDim2.new(0, 0, 0, 20), nil, txtSize, col, true, Enum.TextXAlignment.Left, Theme.FontMono)
	lbl.AutomaticSize = Enum.AutomaticSize.X
	lbl.TextWrapped = false
	lbl.LayoutOrder = 2
	return row
end

return MedievalKit

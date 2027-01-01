--!strict

local TweenService = game:GetService("TweenService")

local SettingsStore = require(script.Parent.Parent.Controllers.SettingsStore)

export type BadgeShape = "Diamond" | "Triangle" | "Square" | "Circle"

local Theme = {
	-- Candlelit Iron, Slate & Ledger Parchment Palette (Dark Medieval Guild Chronicle)
	-- Deep Atmosphere & Structural Chrome
	DeskObsidian = Color3.fromRGB(20, 17, 16),       -- #141110
	DeskWalnut = Color3.fromRGB(30, 25, 22),         -- #1E1916
	ChromeIron = Color3.fromRGB(36, 31, 28),         -- #241F1C
	SlateVellum = Color3.fromRGB(42, 37, 33),        -- #2A2521
	SurfaceParchment = Color3.fromRGB(223, 208, 178),     -- #DFD0B2 (high-focus documents)
	SurfaceParchmentEdge = Color3.fromRGB(203, 185, 150), -- #CBB996

	-- Legacy Surface Aliases (keep Phase C views compatible)
	BgVoid = Color3.fromRGB(20, 17, 16),             -- #141110
	BgDark = Color3.fromRGB(30, 25, 22),             -- #1E1916
	BgInset = Color3.fromRGB(25, 21, 19),            -- #191513
	BgPanel = Color3.fromRGB(36, 31, 28),            -- #241F1C
	BgCard = Color3.fromRGB(42, 37, 33),             -- #2A2521
	BgCardHover = Color3.fromRGB(53, 46, 40),        -- #352E28
	BgParchment = Color3.fromRGB(49, 41, 34),        -- #312922 (dark vellum highlight)
	CrimsonBanner = Color3.fromRGB(142, 36, 32),     -- #8E2420

	-- Brass / Bronze Hairlines & Burnished Gold
	Border = Color3.fromRGB(110, 88, 61),            -- #6E583D muted brass hairline
	BorderLight = Color3.fromRGB(154, 125, 84),      -- #9A7D54 bevel glint / rivets
	BorderGold = Color3.fromRGB(200, 155, 60),       -- #C89B3C burnished gold
	Gold = Color3.fromRGB(200, 155, 60),             -- #C89B3C
	GoldBright = Color3.fromRGB(228, 190, 106),      -- #E4BE6A
	GoldMuted = Color3.fromRGB(168, 148, 118),       -- #A89476

	-- Strict 4-Accent Semantic System
	WaxCrimson = Color3.fromRGB(142, 36, 32),        -- #8E2420 seals / alerts / danger
	CrimsonText = Color3.fromRGB(232, 122, 114),     -- #E87A72 WCAG AA readable red on slate (5.79:1)
	Verdant = Color3.fromRGB(74, 112, 73),           -- #4A7049 healthy / positive / sabotaged
	VerdantText = Color3.fromRGB(137, 196, 132),     -- #89C484 WCAG AA readable green on slate (7.36:1)
	SlateBlue = Color3.fromRGB(79, 109, 133),        -- #4F6D85 scouting / intel / timers
	SlateBlueText = Color3.fromRGB(150, 192, 222),   -- #96C0DE WCAG AA readable blue on slate (7.97:1)

	Ember = Color3.fromRGB(184, 82, 51),
	Arcane = Color3.fromRGB(79, 109, 133),
	ArcaneBright = Color3.fromRGB(150, 192, 222),
	Frost = Color3.fromRGB(150, 192, 222),

	-- Cream Ink (dark surfaces), Stamped Dark Ink (on burnished gold), & Sepia Ink (parchment)
	TextPrimary = Color3.fromRGB(237, 226, 206),     -- #EDE2CE (11.82:1 on SlateVellum)
	TextSecondary = Color3.fromRGB(204, 192, 172),   -- #CCC0AC
	TextMuted = Color3.fromRGB(172, 160, 142),       -- #ACA08E (5.90:1 on SlateVellum, 6.35:1 on ChromeIron)
	InkOnGold = Color3.fromRGB(28, 21, 16),          -- #1C1510 (7.05:1 on Burnished Gold #C89B3C)
	InkSepia = Color3.fromRGB(38, 30, 24),           -- #261E18 (10.77:1 on Parchment)
	InkSepiaMuted = Color3.fromRGB(90, 74, 59),      -- #5A4A3B (5.57:1 on Parchment)
	TextOutline = Color3.fromRGB(14, 11, 10),

	-- Base semantic colors (prefer Theme.GetSemantic() for colorblind support)
	AccentGreen = Color3.fromRGB(137, 196, 132),
	AccentRed = Color3.fromRGB(232, 122, 114),
	AccentBlue = Color3.fromRGB(150, 192, 222),
	AccentAmber = Color3.fromRGB(228, 190, 106),
	AccentPurple = Color3.fromRGB(178, 148, 204),

	-- Crisp Forged Button Fills
	BtnGreen = Color3.fromRGB(58, 92, 57),
	BtnRed = Color3.fromRGB(142, 36, 32),
	BtnEmber = Color3.fromRGB(142, 46, 32),
	BtnBlue = Color3.fromRGB(58, 87, 110),
	BtnGold = Color3.fromRGB(200, 155, 60),
	BtnNeutral = Color3.fromRGB(48, 41, 36),
	BtnDisabled = Color3.fromRGB(30, 26, 23),

	-- Spacing & Corner Radius Tokens (tight medieval craft)
	SpaceXS = 4,
	SpaceSM = 8,
	SpaceMD = 12,
	SpaceLG = 16,
	SpaceXL = 24,
	RadiusSharp = 2,
	RadiusCard = 4,
	RadiusFrame = 4,

	-- Clean Built-In Roblox Fonts (Medieval Serif Display + Legible Sans + Mandatory Tabular Numerals)
	FontDisplay = Enum.Font.Merriweather,
	FontUI = Enum.Font.GothamBold,
	FontBody = Enum.Font.GothamMedium,
	FontMono = Enum.Font.RobotoMono,
}

local CLASS_MONOGRAMS: { [string]: string } = {
	Tank = "T",
	Warrior = "W",
	Mage = "M",
	Cleric = "C",
	Ranger = "R",
	Summoner = "S",
	Bard = "B",
	Guild = "G",
}

local function lighten(c: Color3, amount: number): Color3
	return Color3.new(
		math.clamp(c.R + amount, 0, 1),
		math.clamp(c.G + amount, 0, 1),
		math.clamp(c.B + amount, 0, 1)
	)
end

function Theme.GetSemantic(): SettingsStore.SemanticPalette
	return SettingsStore.GetSemanticPalette()
end

function Theme.Corner(parent: Instance, radius: number?): UICorner
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, radius or 6)
	c.Parent = parent
	return c
end

function Theme.Stroke(parent: Instance, color: Color3?, thickness: number?): UIStroke
	local s = Instance.new("UIStroke")
	s.Color = color or Theme.Border
	s.Thickness = thickness or 1
	s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	s.Parent = parent
	return s
end

function Theme.Padding(parent: Instance, px: number, py: number?): UIPadding
	local p = Instance.new("UIPadding")
	local y = py or px
	p.PaddingLeft = UDim.new(0, px)
	p.PaddingRight = UDim.new(0, px)
	p.PaddingTop = UDim.new(0, y)
	p.PaddingBottom = UDim.new(0, y)
	p.Parent = parent
	return p
end

function Theme.ApplyGradient(parent: Instance, topColor: Color3?, bottomColor: Color3?, rotation: number?): UIGradient
	local g = Instance.new("UIGradient")
	local top = topColor or Color3.fromRGB(255, 255, 255)
	local bot = bottomColor or Color3.fromRGB(224, 218, 210)
	g.Color = ColorSequence.new(top, bot)
	g.Rotation = rotation or 90
	g.Parent = parent
	return g
end

function Theme.MakeFocusRing(): Frame
	local ring = Instance.new("Frame")
	ring.Name = "FocusRing"
	ring.Size = UDim2.new(1, 6, 1, 6)
	ring.Position = UDim2.new(0, -3, 0, -3)
	ring.BackgroundTransparency = 1
	ring.BorderSizePixel = 0
	Theme.Corner(ring, 8)
	Theme.Stroke(ring, Theme.Gold, 2.5)
	return ring
end

function Theme.MakeFrame(parent: Instance, size: UDim2, pos: UDim2?, bgColor: Color3?, alpha: number?): Frame
	local f = Instance.new("Frame")
	f.Size = size
	f.Position = pos or UDim2.new(0, 0, 0, 0)
	f.BackgroundColor3 = bgColor or Theme.BgPanel
	f.BackgroundTransparency = alpha or 0
	f.BorderSizePixel = 0
	f.Parent = parent
	return f
end

-- Clean medieval panel: rounded corner + crisp iron/gold stroke + subtle bright sheen.
-- NO corner studs or hairlines inside UIPadding (prevents piercing title letters).
function Theme.MakeOrnatePanel(
	parent: Instance,
	size: UDim2,
	pos: UDim2?,
	bgColor: Color3?,
	alpha: number?,
	goldBorder: boolean?
): Frame
	local base = bgColor or Theme.BgPanel
	local f = Theme.MakeFrame(parent, size, pos, base, alpha or 0.02)
	Theme.Corner(f, 8)
	Theme.Stroke(f, if goldBorder then Theme.BorderGold else Theme.Border, if goldBorder then 1.5 else 1)
	Theme.ApplyGradient(f, Color3.fromRGB(255, 255, 255), Color3.fromRGB(224, 218, 210), 90)
	return f
end

-- Compact FM-style numeric attribute tile (gold border marks key class stat)
function Theme.MakeStatTile(
	parent: Instance,
	statName: string,
	value: number,
	isKey: boolean,
	size: UDim2,
	pos: UDim2?
): Frame
	local tile = Theme.MakeFrame(parent, size, pos, Theme.BgInset, 0)
	Theme.Corner(tile, 6)
	Theme.Stroke(tile, if isKey then Theme.BorderGold else Theme.Border, if isKey then 1.6 else 1)

	Theme.MakeLabel(
		tile,
		statName,
		UDim2.new(1, -4, 0, 18),
		UDim2.new(0, 2, 0, 7),
		14,
		if isKey then Theme.Gold else Theme.TextMuted,
		true,
		Enum.TextXAlignment.Center,
		Theme.FontUI
	)
	Theme.MakeLabel(
		tile,
		tostring(value),
		UDim2.new(1, -4, 0, 26),
		UDim2.new(0, 2, 0, 27),
		20,
		if value >= 75 then Theme.Gold else Theme.TextPrimary,
		true,
		Enum.TextXAlignment.Center,
		Theme.FontMono
	)
	return tile
end

-- Rarity framing without color alone
function Theme.ApplyRarityFrame(frame: Frame, rarity: string, accentColor: Color3)
	local stroke = frame:FindFirstChildOfClass("UIStroke")
	if not stroke then
		stroke = Theme.Stroke(frame, accentColor, 1)
	end
	if rarity == "Legendary" then
		stroke.Color = Theme.Gold
		stroke.Thickness = 2.2
	elseif rarity == "Epic" then
		stroke.Color = accentColor
		stroke.Thickness = 2.0
	elseif rarity == "Rare" then
		stroke.Color = accentColor
		stroke.Thickness = 1.6
	elseif rarity == "Uncommon" then
		stroke.Color = accentColor
		stroke.Thickness = 1.3
	else
		stroke.Color = Theme.Border
		stroke.Thickness = 1.0
	end
end

function Theme.MakeDivider(parent: Instance, yPos: UDim2?, gold: boolean?): Frame
	local wrap = Instance.new("Frame")
	wrap.Size = UDim2.new(1, 0, 0, 8)
	wrap.Position = yPos or UDim2.new(0, 0, 0, 0)
	wrap.BackgroundTransparency = 1
	wrap.BorderSizePixel = 0
	wrap.Parent = parent

	local col = if gold then Theme.BorderGold else Theme.Border
	local left = Instance.new("Frame")
	left.Size = UDim2.new(0.5, -9, 0, 1)
	left.Position = UDim2.new(0, 0, 0.5, 0)
	left.BackgroundColor3 = col
	left.BackgroundTransparency = 0.25
	left.BorderSizePixel = 0
	left.Parent = wrap

	local right = Instance.new("Frame")
	right.Size = UDim2.new(0.5, -9, 0, 1)
	right.Position = UDim2.new(0.5, 9, 0.5, 0)
	right.BackgroundColor3 = col
	right.BackgroundTransparency = 0.25
	right.BorderSizePixel = 0
	right.Parent = wrap

	local diamond = Instance.new("Frame")
	diamond.AnchorPoint = Vector2.new(0.5, 0.5)
	diamond.Size = UDim2.new(0, 5, 0, 5)
	diamond.Position = UDim2.new(0.5, 0, 0.5, 0)
	diamond.Rotation = 45
	diamond.BackgroundColor3 = if gold then Theme.Gold else Theme.GoldMuted
	diamond.BorderSizePixel = 0
	diamond.Parent = wrap

	return wrap
end

function Theme.MakeLabel(
	parent: Instance,
	text: string,
	size: UDim2,
	pos: UDim2?,
	textSize: number?,
	color: Color3?,
	bold: boolean?,
	alignX: Enum.TextXAlignment?,
	fontOverride: Enum.Font?
): TextLabel
	local highContrast = SettingsStore.Get().HighContrastText
	local l = Instance.new("TextLabel")
	l.Size = size
	l.Position = pos or UDim2.new(0, 0, 0, 0)
	l.BackgroundTransparency = 1
	l.Text = text
	l.TextSize = math.max(14, textSize or 14)
	l.TextColor3 = color or Theme.TextPrimary
	l.Font = fontOverride or (if bold then Theme.FontUI else Theme.FontBody)
	l.TextXAlignment = alignX or Enum.TextXAlignment.Left
	l.TextYAlignment = Enum.TextYAlignment.Center
	l.TextWrapped = true
	l.LineHeight = 1.28
	l.TextStrokeColor3 = Theme.TextOutline
	-- Clean crisp text: no fuzzy outline by default (enabled only in High Contrast mode)
	l.TextStrokeTransparency = if highContrast then 0.35 else 1
	l.Parent = parent
	return l
end

function Theme.MakeHeaderBanner(parent: Instance, title: string, subtitle: string?, rightText: string?): Frame
	local h = Theme.MakeFrame(parent, UDim2.new(1, 0, 0, if subtitle then 46 else 32), nil, Theme.BgPanel, 1)
	Theme.MakeLabel(
		h,
		title,
		UDim2.new(if rightText then 0.66 else 1, 0, 0, 24),
		UDim2.new(0, 0, 0, 0),
		18,
		Theme.Gold,
		true,
		Enum.TextXAlignment.Left,
		Theme.FontDisplay
	)
	if subtitle then
		Theme.MakeLabel(
			h,
			subtitle,
			UDim2.new(if rightText then 0.72 else 1, 0, 0, 18),
			UDim2.new(0, 0, 0, 22),
			14,
			Theme.TextMuted,
			false,
			Enum.TextXAlignment.Left,
			Theme.FontBody
		)
	end
	if rightText then
		Theme.MakeLabel(
			h,
			rightText,
			UDim2.new(0.34, 0, 0, 24),
			UDim2.new(0.66, 0, 0, 0),
			14,
			Theme.GoldMuted,
			true,
			Enum.TextXAlignment.Right,
			Theme.FontMono
		)
	end
	Theme.MakeDivider(h, UDim2.new(0, 0, 1, -4), true)
	return h
end

function Theme.MakeHeraldicBadge(
	parent: Instance,
	text: string,
	color: Color3,
	pos: UDim2?,
	size: UDim2?,
	shape: BadgeShape?
): Frame
	local b = Theme.MakeFrame(parent, size or UDim2.new(0, 88, 0, 24), pos, Theme.BgInset, 0)
	Theme.Corner(b, 4)
	Theme.Stroke(b, color, 1.2)

	local sh = shape or "Diamond"
	local pip = Instance.new("Frame")
	pip.AnchorPoint = Vector2.new(0, 0.5)
	pip.Size = UDim2.new(0, 6, 0, 6)
	pip.Position = UDim2.new(0, 7, 0.5, 0)
	pip.BackgroundColor3 = color
	pip.BorderSizePixel = 0
	if sh == "Diamond" or sh == "Triangle" then
		pip.Rotation = 45
	elseif sh == "Circle" then
		Theme.Corner(pip, 3)
	end
	pip.Parent = b

	Theme.MakeLabel(
		b,
		text,
		UDim2.new(1, -20, 1, 0),
		UDim2.new(0, 16, 0, 0),
		14,
		color,
		true,
		Enum.TextXAlignment.Center,
		Theme.FontUI
	)
	return b
end

function Theme.MakeClassCrest(
	parent: Instance,
	classId: string,
	accentColor: Color3,
	sizePx: number,
	pos: UDim2?
): Frame
	local outer = Theme.MakeFrame(
		parent,
		UDim2.new(0, sizePx, 0, sizePx),
		pos,
		if classId == "Guild" then Theme.CrimsonBanner else Theme.BgInset,
		0
	)
	Theme.Corner(outer, math.max(6, math.floor(sizePx * 0.22)))
	Theme.Stroke(outer, accentColor, 1.6)

	local inner = Instance.new("Frame")
	inner.AnchorPoint = Vector2.new(0.5, 0.5)
	inner.Size = UDim2.new(0.60, 0, 0.60, 0)
	inner.Position = UDim2.new(0.5, 0, 0.5, 0)
	inner.Rotation = 45
	inner.BackgroundColor3 = accentColor
	inner.BackgroundTransparency = 0.80
	inner.BorderSizePixel = 0
	inner.Parent = outer
	Theme.Stroke(inner, accentColor, 1)

	local letter = CLASS_MONOGRAMS[classId] or string.sub(classId, 1, 1):upper()
	Theme.MakeLabel(
		outer,
		letter,
		UDim2.new(1, 0, 1, 0),
		nil,
		math.max(14, math.floor(sizePx * 0.46)),
		if classId == "Guild" then Theme.Gold else Theme.TextPrimary,
		true,
		Enum.TextXAlignment.Center,
		Theme.FontDisplay
	)
	return outer
end

function Theme.MakeNavIcon(parent: Instance, tabId: string, color: Color3, pos: UDim2): Frame
	local box = Instance.new("Frame")
	box.Size = UDim2.new(0, 20, 0, 20)
	box.Position = pos
	box.BackgroundTransparency = 1
	box.BorderSizePixel = 0
	box.Parent = parent

	if tabId == "Inbox" then
		local env = Theme.MakeFrame(box, UDim2.new(0, 16, 0, 11), UDim2.new(0, 2, 0, 4), color, 0.85)
		Theme.Corner(env, 2)
		Theme.Stroke(env, color, 1.4)
		local seal = Theme.MakeFrame(box, UDim2.new(0, 5, 0, 5), UDim2.new(0, 7, 0, 7), color, 0)
		Theme.Corner(seal, 3)
	elseif tabId == "Squad" or tabId == "Party" then
		local sh = Theme.MakeFrame(box, UDim2.new(0, 12, 0, 12), UDim2.new(0, 4, 0, 4), color, 0.78)
		sh.Rotation = 45
		Theme.Stroke(sh, color, 1.5)
		local core = Theme.MakeFrame(box, UDim2.new(0, 4, 0, 4), UDim2.new(0, 8, 0, 8), color, 0)
		core.Rotation = 45
	elseif tabId == "Dungeons" or tabId == "Expeditions" then
		local b1 = Theme.MakeFrame(box, UDim2.new(0, 16, 0, 2), UDim2.new(0, 2, 0, 9), color, 0)
		b1.Rotation = 45
		local b2 = Theme.MakeFrame(box, UDim2.new(0, 16, 0, 2), UDim2.new(0, 2, 0, 9), color, 0)
		b2.Rotation = -45
		local tip = Theme.MakeFrame(box, UDim2.new(0, 5, 0, 5), UDim2.new(0, 7, 0, 7), color, 0)
		Theme.Corner(tip, 3)
	elseif tabId == "Market" or tabId == "Recruitment" then
		local coin = Theme.MakeFrame(box, UDim2.new(0, 14, 0, 14), UDim2.new(0, 3, 0, 3), color, 0.78)
		Theme.Corner(coin, 7)
		Theme.Stroke(coin, color, 1.5)
		local dot = Theme.MakeFrame(box, UDim2.new(0, 5, 0, 5), UDim2.new(0, 7, 0, 7), color, 0)
		dot.Rotation = 45
	elseif tabId == "Facilities" or tabId == "Guildhall" then
		local keep = Theme.MakeFrame(box, UDim2.new(0, 14, 0, 10), UDim2.new(0, 3, 0, 8), color, 0.78)
		Theme.Stroke(keep, color, 1.4)
		for _, cx in ipairs({ 3, 8, 13 }) do
			Theme.MakeFrame(box, UDim2.new(0, 4, 0, 5), UDim2.new(0, cx, 0, 3), color, 0)
		end
	elseif tabId == "Portal" then
		local outer = Theme.MakeFrame(box, UDim2.new(0, 14, 0, 14), UDim2.new(0, 3, 0, 3), color, 0.80)
		Theme.Corner(outer, 7)
		Theme.Stroke(outer, color, 1.5)
		local core = Theme.MakeFrame(box, UDim2.new(0, 6, 0, 6), UDim2.new(0, 7, 0, 7), color, 0)
		core.Rotation = 45
	else
		local base = Theme.MakeFrame(box, UDim2.new(0, 16, 0, 3), UDim2.new(0, 2, 0, 13), color, 0)
		for _, cx in ipairs({ 2, 8, 14 }) do
			local pt = Theme.MakeFrame(box, UDim2.new(0, 4, 0, 6), UDim2.new(0, cx, 0, if cx == 8 then 4 else 6), color, 0.15)
			pt.Rotation = 45
		end
		base.ZIndex = box.ZIndex + 1
	end

	return box
end

function Theme.MakeSegmentedPips(
	parent: Instance,
	current: number,
	maxCount: number,
	activeColor: Color3,
	pos: UDim2?,
	pipSize: number?
): Frame
	local sz = pipSize or 14
	local row = Theme.MakeFrame(parent, UDim2.new(0, maxCount * (sz + 4), 0, sz), pos, Theme.BgCard, 1)
	for i = 1, maxCount do
		local filled = i <= current
		local pip = Theme.MakeFrame(
			row,
			UDim2.new(0, sz, 0, sz - 2),
			UDim2.new(0, (i - 1) * (sz + 4), 0, 1),
			if filled then activeColor else Theme.BgInset,
			0
		)
		Theme.Corner(pip, 2)
		Theme.Stroke(pip, if filled then lighten(activeColor, 0.15) else Theme.Border, 1)
	end
	return row
end

function Theme.DrawMapEdge(
	parent: Instance,
	x1: number,
	y1: number,
	x2: number,
	y2: number,
	color: Color3,
	thickness: number?,
	zIndex: number?
): Frame
	local dx = x2 - x1
	local dy = y2 - y1
	local len = math.sqrt(dx * dx + dy * dy)
	local angle = math.deg(math.atan2(dy, dx))
	local line = Instance.new("Frame")
	line.AnchorPoint = Vector2.new(0.5, 0.5)
	line.Position = UDim2.new(0, (x1 + x2) / 2, 0, (y1 + y2) / 2)
	line.Size = UDim2.new(0, math.max(1, len), 0, thickness or 2)
	line.Rotation = angle
	line.BackgroundColor3 = color
	line.BorderSizePixel = 0
	line.ZIndex = zIndex or 1
	line.Parent = parent
	return line
end

-- Crisp solid button with NO UIGradient (so TextColor3 is NEVER darkened!)
function Theme.MakeButton(
	parent: Instance,
	text: string,
	size: UDim2,
	pos: UDim2?,
	bgColor: Color3?,
	textSize: number?,
	disabled: boolean?
): TextButton
	local isDisabled = disabled == true
	local baseColor = if isDisabled then Theme.BtnDisabled else (bgColor or Theme.BtnNeutral)
	local highContrast = SettingsStore.Get().HighContrastText

	local b = Instance.new("TextButton")
	b.Size = size
	b.Position = pos or UDim2.new(0, 0, 0, 0)
	b.BackgroundColor3 = baseColor
	b.BackgroundTransparency = if isDisabled then 0.15 else 0
	local isGoldFill = not isDisabled and (baseColor == Theme.BtnGold or baseColor == Theme.Gold or baseColor == Theme.GetSemantic().BtnGold)
	b.Text = text
	b.TextSize = math.max(14, textSize or 14)
	b.TextColor3 = if isDisabled then Theme.TextMuted elseif isGoldFill then Theme.InkOnGold else Theme.TextPrimary
	b.TextStrokeColor3 = Theme.TextOutline
	b.TextStrokeTransparency = if highContrast and not isDisabled and not isGoldFill then 0.35 else 1
	b.Font = Theme.FontUI
	b.BorderSizePixel = 0
	b.AutoButtonColor = false
	b.Active = not isDisabled
	b.Selectable = not isDisabled
	if not isDisabled then
		b.SelectionImageObject = Theme.MakeFocusRing()
	end
	b.Parent = parent

	Theme.Corner(b, 6)
	local restStroke = if isDisabled then Theme.Border else lighten(baseColor, 0.20)
	local stroke = Theme.Stroke(b, restStroke, if isDisabled then 1 else 1.2)

	if not isDisabled then
		local hoverColor = lighten(baseColor, 0.08)
		local pressColor = lighten(baseColor, -0.05)
		local hoverStroke = Theme.Gold

		local function applyState(bg: Color3, st: Color3, dur: number)
			if SettingsStore.Get().ReduceMotion then
				b.BackgroundColor3 = bg
				stroke.Color = st
			else
				local ti = TweenInfo.new(dur, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
				TweenService:Create(b, ti, { BackgroundColor3 = bg }):Play()
				TweenService:Create(stroke, ti, { Color = st }):Play()
			end
		end

		b.MouseEnter:Connect(function() applyState(hoverColor, hoverStroke, 0.11) end)
		b.MouseLeave:Connect(function() applyState(baseColor, restStroke, 0.11) end)
		b.SelectionGained:Connect(function() applyState(hoverColor, hoverStroke, 0.10) end)
		b.SelectionLost:Connect(function() applyState(baseColor, restStroke, 0.10) end)
		b.MouseButton1Down:Connect(function() applyState(pressColor, hoverStroke, 0.06) end)
		b.MouseButton1Up:Connect(function() applyState(hoverColor, hoverStroke, 0.09) end)
	end

	return b
end

-- Padded ScrollingFrame so child UIStroke borders are NEVER clipped on any edge!
function Theme.MakeScrollList(parent: Instance, size: UDim2, pos: UDim2?, gap: number?): ScrollingFrame
	local s = Instance.new("ScrollingFrame")
	s.Size = size
	s.Position = pos or UDim2.new(0, 0, 0, 0)
	s.BackgroundTransparency = 1
	s.BorderSizePixel = 0
	s.ScrollBarThickness = 6
	s.ScrollBarImageColor3 = Theme.BorderGold
	s.ScrollBarImageTransparency = 0.2
	s.AutomaticCanvasSize = Enum.AutomaticSize.Y
	s.CanvasSize = UDim2.new(0, 0, 0, 0)
	s.Parent = parent

	local pad = Instance.new("UIPadding")
	pad.PaddingLeft = UDim.new(0, 4)
	pad.PaddingRight = UDim.new(0, 12)
	pad.PaddingTop = UDim.new(0, 4)
	pad.PaddingBottom = UDim.new(0, 8)
	pad.Parent = s

	local layout = Instance.new("UIListLayout")
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Padding = UDim.new(0, gap or 8)
	layout.Parent = s
	return s
end

function Theme.MakeStatBar(
	parent: Instance,
	label: string,
	valueText: string,
	pct: number,
	fillColor: Color3,
	width: UDim2,
	pos: UDim2?
): Frame
	local row = Theme.MakeFrame(parent, width, pos, Theme.BgCard, 1)
	Theme.MakeLabel(row, label, UDim2.new(0.58, 0, 0, 18), UDim2.new(0, 0, 0, 0), 14, Theme.TextSecondary, true, Enum.TextXAlignment.Left, Theme.FontUI)
	Theme.MakeLabel(row, valueText, UDim2.new(0.42, 0, 0, 18), UDim2.new(0.58, 0, 0, 0), 14, Theme.TextPrimary, true, Enum.TextXAlignment.Right, Theme.FontMono)
	local track = Theme.MakeFrame(row, UDim2.new(1, 0, 0, 8), UDim2.new(0, 0, 0, 20), Theme.BgInset, 0)
	Theme.Corner(track, 4)
	Theme.Stroke(track, Theme.Border, 1)
	local clamped = math.clamp(pct, 0.02, 1)
	local fill = Theme.MakeFrame(track, UDim2.new(clamped, 0, 1, 0), nil, fillColor, 0)
	Theme.Corner(fill, 4)
	return row
end

function Theme.PotentialColor(pot: string?): Color3
	if pot == "S" then return Color3.fromRGB(248, 206, 86) end
	if pot == "A" then return Color3.fromRGB(198, 146, 248) end
	if pot == "B" then return Color3.fromRGB(122, 180, 248) end
	if pot == "C" then return Color3.fromRGB(108, 208, 138) end
	return Theme.TextSecondary
end

-- Crisp standalone letter-grade crest (S / A / B / C / D) without "Pot" prefix
function Theme.MakeGradeCrest(parent: Instance, gradeText: string, pos: UDim2?, sizePx: number?): Frame
	local sz = sizePx or 28
	local baseLetter = string.sub(gradeText, 1, 1):upper()
	local gradeCol = Theme.PotentialColor(baseLetter)
	local width = if #gradeText > 1 then math.max(sz + 24, 56) else sz

	local frame = Theme.MakeFrame(parent, UDim2.new(0, width, 0, sz), pos, Theme.BgInset, 0)
	Theme.Corner(frame, 5)
	Theme.Stroke(frame, gradeCol, if baseLetter == "S" or baseLetter == "A" then 1.8 else 1.3)

	Theme.MakeLabel(
		frame,
		gradeText,
		UDim2.new(1, 0, 1, 0),
		nil,
		math.max(14, math.floor(sz * 0.56)),
		gradeCol,
		true,
		Enum.TextXAlignment.Center,
		Theme.FontDisplay
	)
	return frame
end

function Theme.AnimateEnter(guiObj: GuiObject)
	if SettingsStore.Get().ReduceMotion then
		return
	end
	local targetPos = guiObj.Position
	guiObj.Position = UDim2.new(targetPos.X.Scale, targetPos.X.Offset, targetPos.Y.Scale, targetPos.Y.Offset + 8)
	TweenService:Create(
		guiObj,
		TweenInfo.new(0.16, Enum.EasingStyle.Quint, Enum.EasingDirection.Out),
		{ Position = targetPos }
	):Play()
end

-- Ironcrest Stone Tile with inset brass corner rivets (no corner overlap) + 38px header + padded body
function Theme.MakeStoneTile(
	parent: Instance,
	title: string,
	size: UDim2,
	pos: UDim2?,
	goldBorder: boolean?
): (Frame, Frame, Frame)
	local tile = Theme.MakeFrame(parent, size, pos, Theme.BgPanel, 0.02)
	Theme.Corner(tile, Theme.RadiusFrame)
	Theme.Stroke(tile, if goldBorder then Theme.BorderGold else Theme.Border, if goldBorder then 1.4 else 1)
	Theme.ApplyGradient(tile, Color3.fromRGB(255, 255, 255), Color3.fromRGB(218, 210, 200), 90)

	-- Clean inset brass corner rivets (safe from outer rounded stroke & title text)
	local rivetCol = if goldBorder then Theme.Gold else Theme.BorderLight
	for _, rPos in ipairs({
		UDim2.new(0, 5, 0, 5),
		UDim2.new(1, -9, 0, 5),
		UDim2.new(0, 5, 1, -9),
		UDim2.new(1, -9, 1, -9),
	}) do
		local rivet = Theme.MakeFrame(tile, UDim2.new(0, 4, 0, 4), rPos, rivetCol, 0.2)
		rivet.ZIndex = tile.ZIndex + 3
		Theme.Corner(rivet, 1)
	end

	-- Header bar
	local head = Theme.MakeFrame(tile, UDim2.new(1, 0, 0, 38), UDim2.new(0, 0, 0, 0), Theme.BgCard, 0.25)
	Theme.Corner(head, Theme.RadiusFrame)
	local headBorder = Theme.MakeFrame(tile, UDim2.new(1, 0, 0, 1), UDim2.new(0, 0, 0, 38), Theme.Border, 0.2)
	headBorder.ZIndex = tile.ZIndex + 1

	Theme.MakeLabel(
		head,
		title,
		UDim2.new(0.58, -12, 1, 0),
		UDim2.new(0, 14, 0, 0),
		14,
		Theme.Gold,
		true,
		Enum.TextXAlignment.Left,
		Theme.FontDisplay
	)

	local rightSlot = Theme.MakeFrame(head, UDim2.new(0.45, -14, 1, -8), UDim2.new(0.55, 0, 0, 4), Theme.BgPanel, 1)

	local body = Theme.MakeFrame(tile, UDim2.new(1, 0, 1, -39), UDim2.new(0, 0, 0, 39), Theme.BgPanel, 1)
	Theme.Padding(body, 12, 10)

	return tile, rightSlot, body
end

-- Crimson-iron heraldic guild shield with crossed procedural blades
function Theme.MakeHeraldicShield(parent: Instance, sizeW: number, sizeH: number, pos: UDim2?): Frame
	local shield = Theme.MakeFrame(parent, UDim2.new(0, sizeW, 0, sizeH), pos, Color3.fromRGB(92, 22, 22), 0)
	Theme.Corner(shield, math.floor(sizeW * 0.28))
	Theme.Stroke(shield, Theme.Gold, 2)
	Theme.ApplyGradient(shield, Color3.fromRGB(255, 232, 210), Color3.fromRGB(165, 118, 108), 145)

	local inner = Theme.MakeFrame(shield, UDim2.new(1, -6, 1, -6), UDim2.new(0, 3, 0, 3), Color3.fromRGB(64, 14, 14), 0.35)
	Theme.Corner(inner, math.floor(sizeW * 0.20))

	local bladeLen = math.floor(sizeW * 0.62)
	local b1 = Theme.MakeFrame(shield, UDim2.new(0, bladeLen, 0, 2), UDim2.new(0.5, 0, 0.5, 0), Theme.GoldBright, 0)
	b1.AnchorPoint = Vector2.new(0.5, 0.5)
	b1.Rotation = 45
	local b2 = Theme.MakeFrame(shield, UDim2.new(0, bladeLen, 0, 2), UDim2.new(0.5, 0, 0.5, 0), Theme.GoldBright, 0)
	b2.AnchorPoint = Vector2.new(0.5, 0.5)
	b2.Rotation = -45

	local boss = Theme.MakeFrame(shield, UDim2.new(0, 7, 0, 7), UDim2.new(0.5, 0, 0.5, 0), Theme.GoldBright, 0)
	boss.AnchorPoint = Vector2.new(0.5, 0.5)
	boss.Rotation = 45
	return shield
end

-- Procedural Runic Astrolabe Readiness Ring (20 radial segments + dark inner dial)
function Theme.MakeAstrolabeRing(
	parent: Instance,
	pct: number,
	caption: string,
	diameter: number,
	pos: UDim2?
): Frame
	local clamped = math.clamp(math.floor(pct + 0.5), 0, 100)
	local ring = Theme.MakeFrame(parent, UDim2.new(0, diameter, 0, diameter), pos, Theme.BgInset, 0)
	Theme.Corner(ring, math.floor(diameter / 2))
	Theme.Stroke(ring, Theme.BorderGold, 1.3)

	local segCount = 20
	local filledSegs = math.floor((clamped / 100) * segCount + 0.5)
	local radius = (diameter / 2) - 9
	local cx = diameter / 2
	local cy = diameter / 2
	local fillCol = if clamped >= 70 then Theme.ArcaneBright elseif clamped >= 45 then Theme.Gold else Theme.AccentRed

	for i = 0, segCount - 1 do
		local deg = (i / segCount) * 360 - 90
		local rad = math.rad(deg)
		local seg = Theme.MakeFrame(
			ring,
			UDim2.new(0, 5, 0, 10),
			UDim2.new(0, cx + math.cos(rad) * radius, 0, cy + math.sin(rad) * radius),
			if i < filledSegs then fillCol else Color3.fromRGB(48, 42, 36),
			0
		)
		seg.AnchorPoint = Vector2.new(0.5, 0.5)
		seg.Rotation = deg + 90
		Theme.Corner(seg, 2)
	end

	local innerSize = diameter - 26
	local inner = Theme.MakeFrame(ring, UDim2.new(0, innerSize, 0, innerSize), UDim2.new(0.5, 0, 0.5, 0), Theme.BgDark, 0)
	inner.AnchorPoint = Vector2.new(0.5, 0.5)
	Theme.Corner(inner, math.floor(innerSize / 2))
	Theme.Stroke(inner, Theme.Border, 1)

	Theme.MakeLabel(
		inner,
		tostring(clamped) .. "%",
		UDim2.new(1, -4, 0, 22),
		UDim2.new(0, 2, 0.5, -16),
		17,
		fillCol,
		true,
		Enum.TextXAlignment.Center,
		Theme.FontDisplay
	)
	Theme.MakeLabel(
		inner,
		caption,
		UDim2.new(1, -4, 0, 16),
		UDim2.new(0, 2, 0.5, 3),
		10,
		Theme.TextMuted,
		false,
		Enum.TextXAlignment.Center,
		Theme.FontUI
	)
	return ring
end

-- Crimson wax-seal notification pill badge
function Theme.MakeWaxBadge(parent: Instance, count: number, pos: UDim2?): (Frame, TextLabel)
	local badge = Theme.MakeFrame(parent, UDim2.new(0, 22, 0, 18), pos or UDim2.new(1, -26, 0.5, -9), Color3.fromRGB(168, 42, 34), 0)
	Theme.Corner(badge, 9)
	Theme.Stroke(badge, Color3.fromRGB(238, 178, 128), 1)
	local lbl = Theme.MakeLabel(badge, tostring(count), UDim2.new(1, 0, 1, 0), nil, 11, Theme.TextPrimary, true, Enum.TextXAlignment.Center, Theme.FontMono)
	badge.Visible = count > 0
	return badge, lbl
end

-- Compact bordered dark rune tag pill
function Theme.MakeRuneTag(parent: Instance, text: string, accentColor: Color3, size: UDim2?, pos: UDim2?): Frame
	local pill = Theme.MakeFrame(parent, size or UDim2.new(0, 96, 0, 22), pos, Theme.BgInset, 0)
	Theme.Corner(pill, 4)
	Theme.Stroke(pill, accentColor, 1)
	Theme.MakeLabel(pill, text, UDim2.new(1, -8, 1, 0), UDim2.new(0, 4, 0, 0), 12, accentColor, true, Enum.TextXAlignment.Center, Theme.FontUI)
	return pill
end

function Theme.ClearChildren(parent: Instance)
	for _, c in ipairs(parent:GetChildren()) do
		if
			not c:IsA("UIListLayout")
			and not c:IsA("UIPadding")
			and not c:IsA("UICorner")
			and not c:IsA("UIStroke")
			and not c:IsA("UIGradient")
		then
			c:Destroy()
		end
	end
end

return Theme

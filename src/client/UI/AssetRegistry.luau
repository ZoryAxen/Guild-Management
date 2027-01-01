--!strict

-- Centralized Asset Slot Registry for custom painted/AI art drop-in.
-- Populate AssetUri with a custom art URI when ready; empty slots automatically
-- render crisp, aspect-locked procedural medieval fallbacks.

local Theme = require(script.Parent.Theme)

export type FallbackKind = "Portrait" | "Emblem" | "Item" | "Boss" | "WaxSeal" | "Surface" | "Coin"

export type AssetSlotDef = {
	SlotKey: string,
	AssetUri: string?,
	AspectRatio: number,
	FallbackKind: FallbackKind,
	DefaultLabel: string,
	AccentColor: Color3?,
}

export type RenderSlotOpts = {
	Label: string?,
	Accent: Color3?,
	LockAspect: boolean?,
	BgColor: Color3?,
}

local AssetRegistry = {}

AssetRegistry.Slots = {
	-- Class Portraits (0.85 vertical bust ratio)
	["Portrait:Tank"] = { SlotKey = "Portrait:Tank", AssetUri = nil, AspectRatio = 0.85, FallbackKind = "Portrait", DefaultLabel = "T", AccentColor = Color3.fromRGB(134, 176, 208) },
	["Portrait:Warrior"] = { SlotKey = "Portrait:Warrior", AssetUri = nil, AspectRatio = 0.85, FallbackKind = "Portrait", DefaultLabel = "W", AccentColor = Color3.fromRGB(214, 92, 84) },
	["Portrait:Mage"] = { SlotKey = "Portrait:Mage", AssetUri = nil, AspectRatio = 0.85, FallbackKind = "Portrait", DefaultLabel = "M", AccentColor = Color3.fromRGB(164, 132, 188) },
	["Portrait:Cleric"] = { SlotKey = "Portrait:Cleric", AssetUri = nil, AspectRatio = 0.85, FallbackKind = "Portrait", DefaultLabel = "C", AccentColor = Color3.fromRGB(228, 190, 106) },
	["Portrait:Ranger"] = { SlotKey = "Portrait:Ranger", AssetUri = nil, AspectRatio = 0.85, FallbackKind = "Portrait", DefaultLabel = "R", AccentColor = Color3.fromRGB(122, 176, 118) },
	["Portrait:Summoner"] = { SlotKey = "Portrait:Summoner", AssetUri = nil, AspectRatio = 0.85, FallbackKind = "Portrait", DefaultLabel = "S", AccentColor = Color3.fromRGB(142, 168, 196) },
	["Portrait:Bard"] = { SlotKey = "Portrait:Bard", AssetUri = nil, AspectRatio = 0.85, FallbackKind = "Portrait", DefaultLabel = "B", AccentColor = Color3.fromRGB(200, 155, 60) },

	-- Guild Emblem
	["Emblem:Guild"] = { SlotKey = "Emblem:Guild", AssetUri = nil, AspectRatio = 0.90, FallbackKind = "Emblem", DefaultLabel = "G", AccentColor = Color3.fromRGB(200, 155, 60) },

	-- Equipment Slots
	["Item:Weapon"] = { SlotKey = "Item:Weapon", AssetUri = nil, AspectRatio = 1.0, FallbackKind = "Item", DefaultLabel = "WPN", AccentColor = Color3.fromRGB(214, 92, 84) },
	["Item:Armor"] = { SlotKey = "Item:Armor", AssetUri = nil, AspectRatio = 1.0, FallbackKind = "Item", DefaultLabel = "ARM", AccentColor = Color3.fromRGB(134, 176, 208) },
	["Item:Artifact"] = { SlotKey = "Item:Artifact", AssetUri = nil, AspectRatio = 1.0, FallbackKind = "Item", DefaultLabel = "REL", AccentColor = Color3.fromRGB(200, 155, 60) },

	-- Calamity Boss Cards
	["Boss:iron_warlord"] = { SlotKey = "Boss:iron_warlord", AssetUri = nil, AspectRatio = 1.4, FallbackKind = "Boss", DefaultLabel = "IRON WARLORD", AccentColor = Color3.fromRGB(214, 92, 84) },
	["Boss:mire_sovereign"] = { SlotKey = "Boss:mire_sovereign", AssetUri = nil, AspectRatio = 1.4, FallbackKind = "Boss", DefaultLabel = "MIRE SOVEREIGN", AccentColor = Color3.fromRGB(122, 176, 118) },
	["Boss:hollow_choir"] = { SlotKey = "Boss:hollow_choir", AssetUri = nil, AspectRatio = 1.4, FallbackKind = "Boss", DefaultLabel = "HOLLOW CHOIR", AccentColor = Color3.fromRGB(134, 176, 208) },

	-- Seals & Currency Icons
	["Icon:GoldCoin"] = { SlotKey = "Icon:GoldCoin", AssetUri = "rbxassetid://118077384047397", AspectRatio = 1.0, FallbackKind = "Coin", DefaultLabel = "", AccentColor = Color3.fromRGB(228, 190, 106) },
	["WaxSeal:Priority"] = { SlotKey = "WaxSeal:Priority", AssetUri = nil, AspectRatio = 1.0, FallbackKind = "WaxSeal", DefaultLabel = "!", AccentColor = Color3.fromRGB(142, 36, 32) },
	["WaxSeal:Sabotaged"] = { SlotKey = "WaxSeal:Sabotaged", AssetUri = nil, AspectRatio = 1.0, FallbackKind = "WaxSeal", DefaultLabel = "X", AccentColor = Color3.fromRGB(142, 36, 32) },

	-- Surfaces / Backgrounds
	["Surface:Parchment"] = { SlotKey = "Surface:Parchment", AssetUri = nil, AspectRatio = 1.5, FallbackKind = "Surface", DefaultLabel = "", AccentColor = Color3.fromRGB(223, 208, 178) },
	["Surface:IronChrome"] = { SlotKey = "Surface:IronChrome", AssetUri = nil, AspectRatio = 1.5, FallbackKind = "Surface", DefaultLabel = "", AccentColor = Color3.fromRGB(36, 31, 28) },
	["Bg:WarRoom"] = { SlotKey = "Bg:WarRoom", AssetUri = nil, AspectRatio = 1.77, FallbackKind = "Surface", DefaultLabel = "", AccentColor = Color3.fromRGB(20, 17, 16) },
	["Bg:Dungeon"] = { SlotKey = "Bg:Dungeon", AssetUri = nil, AspectRatio = 1.77, FallbackKind = "Surface", DefaultLabel = "", AccentColor = Color3.fromRGB(22, 19, 18) },
} :: { [string]: AssetSlotDef }

function AssetRegistry.GetSlot(slotKey: string): AssetSlotDef
	local found = AssetRegistry.Slots[slotKey]
	if found then
		return found
	end
	return {
		SlotKey = slotKey,
		AssetUri = nil,
		AspectRatio = 1.0,
		FallbackKind = "Item",
		DefaultLabel = string.sub(slotKey, 1, 3):upper(),
		AccentColor = Theme.Gold,
	}
end

local function drawEmblemFallback(host: Frame, accent: Color3)
	host.BackgroundColor3 = Color3.fromRGB(92, 26, 23)
	Theme.ApplyGradient(host, Color3.fromRGB(255, 232, 212), Color3.fromRGB(162, 118, 108), 145)
	local inner = Theme.MakeFrame(host, UDim2.new(1, -6, 1, -6), UDim2.new(0, 3, 0, 3), Color3.fromRGB(58, 16, 15), 0.35)
	Theme.Corner(inner, Theme.RadiusSharp)
	Theme.Stroke(inner, accent, 1)

	local b1 = Theme.MakeFrame(host, UDim2.new(0.62, 0, 0, 2), UDim2.new(0.5, 0, 0.5, 0), Theme.GoldBright, 0)
	b1.AnchorPoint = Vector2.new(0.5, 0.5)
	b1.Rotation = 45
	local b2 = Theme.MakeFrame(host, UDim2.new(0.62, 0, 0, 2), UDim2.new(0.5, 0, 0.5, 0), Theme.GoldBright, 0)
	b2.AnchorPoint = Vector2.new(0.5, 0.5)
	b2.Rotation = -45
	local boss = Theme.MakeFrame(host, UDim2.new(0, 6, 0, 6), UDim2.new(0.5, 0, 0.5, 0), Theme.GoldBright, 0)
	boss.AnchorPoint = Vector2.new(0.5, 0.5)
	boss.Rotation = 45
end

local function drawPortraitFallback(host: Frame, label: string, accent: Color3)
	Theme.ApplyGradient(host, Color3.fromRGB(56, 48, 42), Color3.fromRGB(26, 22, 19), 90)
	-- Subtle heraldic shoulder silhouette
	local torso = Theme.MakeFrame(host, UDim2.new(0.76, 0, 0.38, 0), UDim2.new(0.5, 0, 1, 2), Color3.fromRGB(30, 25, 22), 0.15)
	torso.AnchorPoint = Vector2.new(0.5, 1)
	Theme.Corner(torso, 12)
	Theme.Stroke(torso, accent, 1)

	local diamond = Theme.MakeFrame(host, UDim2.new(0.58, 0, 0.48, 0), UDim2.new(0.5, 0, 0.42, 0), accent, 0.80)
	diamond.AnchorPoint = Vector2.new(0.5, 0.5)
	diamond.Rotation = 45
	Theme.Stroke(diamond, accent, 1.2)

	Theme.MakeLabel(
		host,
		label,
		UDim2.new(1, 0, 1, 0),
		nil,
		18,
		Theme.TextPrimary,
		true,
		Enum.TextXAlignment.Center,
		Theme.FontDisplay
	)
end

local function drawItemFallback(host: Frame, label: string, accent: Color3)
	Theme.ApplyGradient(host, Color3.fromRGB(50, 44, 38), Color3.fromRGB(24, 20, 18), 90)
	local frame = Theme.MakeFrame(host, UDim2.new(0.68, 0, 0.68, 0), UDim2.new(0.5, 0, 0.5, 0), accent, 0.84)
	frame.AnchorPoint = Vector2.new(0.5, 0.5)
	frame.Rotation = 45
	Theme.Stroke(frame, accent, 1.2)

	Theme.MakeLabel(
		host,
		label,
		UDim2.new(1, -6, 0, 20),
		UDim2.new(0, 3, 0.5, -10),
		14,
		accent,
		true,
		Enum.TextXAlignment.Center,
		Theme.FontMono
	)
end

local function drawBossFallback(host: Frame, label: string, accent: Color3)
	Theme.ApplyGradient(host, Color3.fromRGB(54, 26, 24), Color3.fromRGB(20, 15, 14), 90)
	-- Crown / iron crest silhouette
	local crest = Theme.MakeFrame(host, UDim2.new(0.52, 0, 0.56, 0), UDim2.new(0.5, 0, 0.44, 0), accent, 0.78)
	crest.AnchorPoint = Vector2.new(0.5, 0.5)
	crest.Rotation = 45
	Theme.Stroke(crest, accent, 1.6)

	local core = Theme.MakeFrame(host, UDim2.new(0.24, 0, 0.28, 0), UDim2.new(0.5, 0, 0.44, 0), Theme.Gold, 0.35)
	core.AnchorPoint = Vector2.new(0.5, 0.5)
	core.Rotation = 45

	local banner = Theme.MakeFrame(host, UDim2.new(1, 0, 0, 22), UDim2.new(0, 0, 1, -22), Color3.fromRGB(16, 12, 11), 0.25)
	Theme.MakeLabel(
		banner,
		label,
		UDim2.new(1, -8, 1, 0),
		UDim2.new(0, 4, 0, 0),
		14,
		Theme.TextPrimary,
		true,
		Enum.TextXAlignment.Center,
		Theme.FontDisplay
	)
end

local function drawWaxSealFallback(host: Frame, label: string, accent: Color3)
	host.BackgroundColor3 = accent
	Theme.Corner(host, 99)
	Theme.Stroke(host, Color3.fromRGB(196, 112, 92), 1.4)
	local inner = Theme.MakeFrame(host, UDim2.new(1, -6, 1, -6), UDim2.new(0.5, 0, 0.5, 0), Color3.fromRGB(116, 26, 22), 0.25)
	inner.AnchorPoint = Vector2.new(0.5, 0.5)
	Theme.Corner(inner, 99)
	Theme.Stroke(inner, Color3.fromRGB(228, 190, 106), 1)
	Theme.MakeLabel(host, label, UDim2.new(1, 0, 1, 0), nil, 14, Theme.TextPrimary, true, Enum.TextXAlignment.Center, Theme.FontDisplay)
end

function AssetRegistry.RenderSlot(
	parent: Instance,
	slotKey: string,
	size: UDim2,
	pos: UDim2?,
	opts: RenderSlotOpts?
): Frame
	local slot = AssetRegistry.GetSlot(slotKey)
	local accent = (opts and opts.Accent) or slot.AccentColor or Theme.Gold
	local label = (opts and opts.Label) or slot.DefaultLabel
	local lockAspect = if opts and opts.LockAspect == false then false else true

	local host = Theme.MakeFrame(parent, size, pos, (opts and opts.BgColor) or Theme.BgInset, if slot.FallbackKind == "Coin" then 1 else 0)
	host.Name = "Slot_" .. slotKey
	host.ClipsDescendants = true
	Theme.Corner(host, if slot.FallbackKind == "Coin" then 99 else Theme.RadiusCard)
	if slot.FallbackKind ~= "Coin" then
		Theme.Stroke(host, if slot.FallbackKind == "Emblem" then Theme.BorderGold else Theme.Border, 1.2)
	end

	if lockAspect then
		local ratio = Instance.new("UIAspectRatioConstraint")
		ratio.AspectRatio = slot.AspectRatio
		ratio.AspectType = Enum.AspectType.FitWithinMaxSize
		ratio.DominantAxis = Enum.DominantAxis.Height
		ratio.Parent = host
	end

	if slot.AssetUri and slot.AssetUri ~= "" then
		local img = Instance.new("ImageLabel")
		img.Size = UDim2.new(1, 0, 1, 0)
		img.BackgroundTransparency = 1
		img.Image = slot.AssetUri
		img.ScaleType = Enum.ScaleType.Crop
		if slot.FallbackKind == "Coin" then
			-- Slightly zoom past the dark square margin around the 88% round coin
			img.AnchorPoint = Vector2.new(0.5, 0.5)
			img.Position = UDim2.new(0.5, 0, 0.5, 0)
			img.Size = UDim2.new(1.16, 0, 1.16, 0)
			Theme.Corner(img, 99)
		end
		img.Parent = host
		return host
	end

	if slot.FallbackKind == "Coin" then
		host.BackgroundColor3 = Color3.fromRGB(200, 155, 60)
		host.BackgroundTransparency = 0
		Theme.Corner(host, 99)
		Theme.Stroke(host, Theme.GoldBright, 1.2)
		return host
	elseif slot.FallbackKind == "Emblem" then
		drawEmblemFallback(host, accent)
	elseif slot.FallbackKind == "Portrait" then
		drawPortraitFallback(host, label, accent)
	elseif slot.FallbackKind == "Boss" then
		drawBossFallback(host, label, accent)
	elseif slot.FallbackKind == "WaxSeal" then
		drawWaxSealFallback(host, label, accent)
	elseif slot.FallbackKind == "Surface" then
		Theme.ApplyGradient(host, accent, Theme.BgVoid, 90)
	else
		drawItemFallback(host, label, accent)
	end

	return host
end

return AssetRegistry

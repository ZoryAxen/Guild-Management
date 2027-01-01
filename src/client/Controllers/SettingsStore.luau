--!strict

local Workspace = game:GetService("Workspace")

export type ColorblindMode = "Off" | "Deuteranopia" | "Tritanopia"

export type SettingsData = {
	UiScale: number,
	SafeZonePct: number,
	ColorblindMode: ColorblindMode,
	ReduceMotion: boolean,
	HighContrastText: boolean,
}

export type SemanticPalette = {
	Positive: Color3,
	Danger: Color3,
	Warning: Color3,
	Info: Color3,
	Gold: Color3,
	BtnPositive: Color3,
	BtnDanger: Color3,
	BtnInfo: Color3,
	BtnGold: Color3,
}

local SettingsStore = {}

local data: SettingsData = {
	UiScale = 1.0,
	SafeZonePct = 0.025,
	ColorblindMode = "Off",
	ReduceMotion = false,
	HighContrastText = false,
}

local listeners: { (SettingsData) -> () } = {}
local initialized = false

local function computeEffectiveScale(): number
	local cam = Workspace.CurrentCamera
	local vp = if cam then cam.ViewportSize else Vector2.new(1600, 900)
	local baseW = vp.X / 1520
	local baseH = vp.Y / 860
	local autoScale = math.clamp(math.min(baseW, baseH), 0.80, 1.25)
	return math.clamp(autoScale * data.UiScale, 0.72, 1.50)
end

local function emit()
	for _, fn in ipairs(listeners) do
		fn(data)
	end
end

function SettingsStore.Init()
	if initialized then
		return
	end
	initialized = true
	local cam = Workspace.CurrentCamera
	if cam then
		cam:GetPropertyChangedSignal("ViewportSize"):Connect(function()
			emit()
		end)
	end
end

function SettingsStore.Get(): SettingsData
	return data
end

function SettingsStore.GetEffectiveScale(): number
	return computeEffectiveScale()
end

function SettingsStore.Update(partial: {
	UiScale: number?,
	SafeZonePct: number?,
	ColorblindMode: ColorblindMode?,
	ReduceMotion: boolean?,
	HighContrastText: boolean?,
})
	if partial.UiScale ~= nil then
		data.UiScale = math.clamp(partial.UiScale, 0.85, 1.30)
	end
	if partial.SafeZonePct ~= nil then
		data.SafeZonePct = math.clamp(partial.SafeZonePct, 0, 0.05)
	end
	if partial.ColorblindMode ~= nil then
		data.ColorblindMode = partial.ColorblindMode
	end
	if partial.ReduceMotion ~= nil then
		data.ReduceMotion = partial.ReduceMotion
	end
	if partial.HighContrastText ~= nil then
		data.HighContrastText = partial.HighContrastText
	end
	emit()
end

function SettingsStore.Subscribe(fn: (SettingsData) -> ())
	table.insert(listeners, fn)
end

function SettingsStore.GetSemanticPalette(): SemanticPalette
	if data.ColorblindMode == "Deuteranopia" then
		return {
			Positive = Color3.fromRGB(76, 196, 240),
			Danger = Color3.fromRGB(242, 122, 62),
			Warning = Color3.fromRGB(248, 206, 86),
			Info = Color3.fromRGB(182, 146, 248),
			Gold = Color3.fromRGB(248, 214, 112),
			BtnPositive = Color3.fromRGB(38, 108, 142),
			BtnDanger = Color3.fromRGB(154, 72, 34),
			BtnInfo = Color3.fromRGB(92, 68, 138),
			BtnGold = Color3.fromRGB(164, 124, 42),
		}
	elseif data.ColorblindMode == "Tritanopia" then
		return {
			Positive = Color3.fromRGB(66, 206, 196),
			Danger = Color3.fromRGB(242, 92, 120),
			Warning = Color3.fromRGB(244, 198, 122),
			Info = Color3.fromRGB(112, 168, 250),
			Gold = Color3.fromRGB(246, 204, 120),
			BtnPositive = Color3.fromRGB(36, 116, 110),
			BtnDanger = Color3.fromRGB(148, 44, 68),
			BtnInfo = Color3.fromRGB(48, 92, 152),
			BtnGold = Color3.fromRGB(158, 118, 44),
		}
	end
	return {
		Positive = Color3.fromRGB(122, 176, 118), -- Aged Verdant (readable on slate)
		Danger = Color3.fromRGB(214, 92, 84),     -- Crimson Wax (readable on slate)
		Warning = Color3.fromRGB(217, 162, 67),   -- Tarnished Amber
		Info = Color3.fromRGB(134, 176, 208),     -- Cold Slate-Blue (readable on slate)
		Gold = Color3.fromRGB(200, 155, 60),      -- Burnished Gold (#C89B3C)
		BtnPositive = Color3.fromRGB(62, 96, 61), -- #3E603D
		BtnDanger = Color3.fromRGB(142, 36, 32),  -- #8E2420
		BtnInfo = Color3.fromRGB(63, 91, 112),    -- #3F5B70
		BtnGold = Color3.fromRGB(156, 118, 38),   -- #9C7626
	}
end

return SettingsStore

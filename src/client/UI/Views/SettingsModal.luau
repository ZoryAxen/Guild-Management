--!strict

local StateStore = require(script.Parent.Parent.Parent.Controllers.StateStore)
local SettingsStore = require(script.Parent.Parent.Parent.Controllers.SettingsStore)
local InputPromptService = require(script.Parent.Parent.Parent.Controllers.InputPromptService)
local Theme = require(script.Parent.Parent.Theme)

local SettingsModal = {}

function SettingsModal.Mount(
	parent: Instance,
	onOpenChange: ((boolean) -> ())?,
	onOpenStyleGallery: (() -> ())?
): (() -> (), () -> boolean)
	local overlay = Theme.MakeFrame(parent, UDim2.new(1, 0, 1, 0), nil, Theme.BgVoid, 0.25)
	overlay.Active = true
	overlay.Visible = false
	overlay.ZIndex = 48

	local panel = Theme.MakeOrnatePanel(overlay, UDim2.new(0, 620, 0, 520), UDim2.new(0.5, -310, 0.5, -260), Theme.BgPanel, 0.01, true)
	panel.ZIndex = 49
	Theme.Padding(panel, 20)

	local function setOpen(open: boolean)
		overlay.Visible = open
		if onOpenChange then
			onOpenChange(open)
		end
	end

	local function render()
		Theme.ClearChildren(panel)
		local s = SettingsStore.Get()
		local sem = Theme.GetSemantic()

		Theme.MakeHeaderBanner(panel, "Display & Accessibility", "All changes apply instantly across the guild interface.", InputPromptService.GetDevice())

		local scroll = Theme.MakeScrollList(panel, UDim2.new(1, 0, 1, -112), UDim2.new(0, 0, 0, 52), 12)

		local function addRow(labelText: string, options: { { Label: string, Active: boolean, OnClick: () -> () } })
			local row = Theme.MakeFrame(scroll, UDim2.new(1, -6, 0, 64), nil, Theme.BgCard, 0.05)
			Theme.Corner(row, 6)
			Theme.Stroke(row, Theme.Border, 1)
			Theme.Padding(row, 10, 6)
			Theme.MakeLabel(row, labelText, UDim2.new(1, 0, 0, 18), nil, 14, Theme.Gold, true)

			local w = 1 / #options
			for i, opt in ipairs(options) do
				local b = Theme.MakeButton(
					row,
					opt.Label,
					UDim2.new(w, -6, 0, 32),
					UDim2.new((i - 1) * w, 3, 0, 22),
					if opt.Active then sem.BtnGold else Theme.BtnNeutral,
					14
				)
				b.MouseButton1Click:Connect(function()
					opt.OnClick()
					render()
				end)
			end
		end

		addRow("UI Scale", {
			{ Label = "85%", Active = s.UiScale == 0.85, OnClick = function() SettingsStore.Update({ UiScale = 0.85 }) end },
			{ Label = "100%", Active = s.UiScale == 1.0, OnClick = function() SettingsStore.Update({ UiScale = 1.0 }) end },
			{ Label = "115%", Active = s.UiScale == 1.15, OnClick = function() SettingsStore.Update({ UiScale = 1.15 }) end },
			{ Label = "130%", Active = s.UiScale == 1.30, OnClick = function() SettingsStore.Update({ UiScale = 1.30 }) end },
		})

		addRow("Safe Zone Margin (TV / Overscan)", {
			{ Label = "0%", Active = s.SafeZonePct == 0, OnClick = function() SettingsStore.Update({ SafeZonePct = 0 }) end },
			{ Label = "2.5%", Active = s.SafeZonePct == 0.025, OnClick = function() SettingsStore.Update({ SafeZonePct = 0.025 }) end },
			{ Label = "5%", Active = s.SafeZonePct == 0.05, OnClick = function() SettingsStore.Update({ SafeZonePct = 0.05 }) end },
		})

		addRow("Colorblind Palette Mode", {
			{ Label = "Off", Active = s.ColorblindMode == "Off", OnClick = function() SettingsStore.Update({ ColorblindMode = "Off" }) end },
			{ Label = "Deuteranopia", Active = s.ColorblindMode == "Deuteranopia", OnClick = function() SettingsStore.Update({ ColorblindMode = "Deuteranopia" }) end },
			{ Label = "Tritanopia", Active = s.ColorblindMode == "Tritanopia", OnClick = function() SettingsStore.Update({ ColorblindMode = "Tritanopia" }) end },
		})

		addRow("UI Motion & Transitions", {
			{ Label = "Full Motion", Active = not s.ReduceMotion, OnClick = function() SettingsStore.Update({ ReduceMotion = false }) end },
			{ Label = "Reduce Motion", Active = s.ReduceMotion, OnClick = function() SettingsStore.Update({ ReduceMotion = true }) end },
		})

		addRow("Text Outline Contrast", {
			{ Label = "Standard", Active = not s.HighContrastText, OnClick = function() SettingsStore.Update({ HighContrastText = false }) end },
			{ Label = "High Contrast", Active = s.HighContrastText, OnClick = function() SettingsStore.Update({ HighContrastText = true }) end },
		})

		local st = StateStore.Get()
		local pauseInj = st and st.InterruptPrefs and st.InterruptPrefs.PauseOnInjuryRecovered == true
		addRow("Smart Clock: Pause When Injury Heals", {
			{ Label = "Silent (Chronicle)", Active = not pauseInj, OnClick = function() StateStore.Dispatch("SetInterruptPrefs", { PauseOnInjuryRecovered = false }) end },
			{ Label = "Pause Clock", Active = pauseInj, OnClick = function() StateStore.Dispatch("SetInterruptPrefs", { PauseOnInjuryRecovered = true }) end },
		})

		-- Live Controls Legend
		local legend = Theme.MakeFrame(scroll, UDim2.new(1, -6, 0, 56), nil, Theme.BgInset, 0.05)
		Theme.Corner(legend, 6)
		Theme.Padding(legend, 10, 6)
		Theme.MakeLabel(
			legend,
			string.format(
				"Controls (%s):  %s Next Day  •  %s/%s Tabs  •  %s Settings  •  %s Back",
				InputPromptService.GetDevice(),
				InputPromptService.GetPrompt("AdvanceDay"),
				InputPromptService.GetPrompt("PrevTab"),
				InputPromptService.GetPrompt("NextTab"),
				InputPromptService.GetPrompt("Settings"),
				InputPromptService.GetPrompt("Back")
			),
			UDim2.new(1, 0, 1, 0),
			nil,
			14,
			Theme.TextSecondary,
			false
		)

		if onOpenStyleGallery then
			local galBtn = Theme.MakeButton(panel, "UI Style Gallery", UDim2.new(0.46, -4, 0, 44), UDim2.new(0, 0, 1, -44), Theme.BtnNeutral, 14)
			galBtn.MouseButton1Click:Connect(function()
				setOpen(false)
				onOpenStyleGallery()
			end)
			local closeBtn = Theme.MakeButton(panel, "Close " .. InputPromptService.GetPrompt("Back"), UDim2.new(0.54, -4, 0, 44), UDim2.new(0.46, 4, 1, -44), sem.BtnInfo, 15)
			closeBtn.MouseButton1Click:Connect(function()
				setOpen(false)
			end)
		else
			local closeBtn = Theme.MakeButton(panel, "Close " .. InputPromptService.GetPrompt("Back"), UDim2.new(1, 0, 0, 44), UDim2.new(0, 0, 1, -44), sem.BtnInfo, 15)
			closeBtn.MouseButton1Click:Connect(function()
				setOpen(false)
			end)
		end
	end

	local function toggle()
		local nextState = not overlay.Visible
		setOpen(nextState)
		if nextState then
			render()
			Theme.AnimateEnter(panel)
		end
	end

	local function isOpen(): boolean
		return overlay.Visible
	end

	InputPromptService.Subscribe(function()
		if overlay.Visible then
			render()
		end
	end)

	return toggle, isOpen
end

return SettingsModal

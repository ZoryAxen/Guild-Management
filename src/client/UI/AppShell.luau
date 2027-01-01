--!strict

local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Types = require(ReplicatedStorage.Shared.Types)
local DungeonsConfig = require(ReplicatedStorage.Shared.Config.DungeonsConfig)
local FacilitiesConfig = require(ReplicatedStorage.Shared.Config.FacilitiesConfig)
local StatCalculator = require(ReplicatedStorage.Shared.Util.StatCalculator)

local StateStore = require(script.Parent.Parent.Controllers.StateStore)
local SettingsStore = require(script.Parent.Parent.Controllers.SettingsStore)
local InputPromptService = require(script.Parent.Parent.Controllers.InputPromptService)
local Theme = require(script.Parent.Theme)

local NotificationQueue = require(script.Parent.Components.NotificationQueue)
local TooltipController = require(script.Parent.Components.TooltipController)
local TomeDrawer = require(script.Parent.Components.TomeDrawer)

local PortalView = require(script.Parent.Views.PortalView)
local InboxView = require(script.Parent.Views.InboxView)
local SquadView = require(script.Parent.Views.SquadView)
local DungeonsView = require(script.Parent.Views.DungeonsView)
local MarketView = require(script.Parent.Views.MarketView)
local FacilitiesView = require(script.Parent.Views.FacilitiesView)
local WarLedgerView = require(script.Parent.Views.WarLedgerView)
local LiveExpeditionModal = require(script.Parent.Views.LiveExpeditionModal)
local SettingsModal = require(script.Parent.Views.SettingsModal)

local AppShell = {}

type PrimaryTab = "Portal" | "Party" | "Expeditions" | "Recruitment" | "Guildhall" | "WarLedger"
type SubDef = { Id: string, Label: string, IsDrawer: boolean? }

local SUB_NAV: { [PrimaryTab]: { SubDef } } = {
	Portal = {
		{ Id = "Portal", Label = "Guild Portal" },
		{ Id = "Inbox", Label = "Priority Inbox" },
		{ Id = "Codex", Label = "GuildPedia Tome", IsDrawer = true },
	},
	Party = {
		{ Id = "Roster", Label = "Sworn Roster" },
		{ Id = "Armory", Label = "Armory & Vault" },
		{ Id = "Infirmary", Label = "Infirmary Watch" },
	},
	Expeditions = {
		{ Id = "Prep", Label = "Expedition Prep" },
		{ Id = "Intel", Label = "Opposition Intel" },
		{ Id = "Active", Label = "Active Delves" },
	},
	Recruitment = {
		{ Id = "OpenMarket", Label = "Transfer Ledger" },
		{ Id = "Mercenaries", Label = "Mercenary Tavern" },
		{ Id = "ArmoryOffers", Label = "Armory Offers" },
	},
	Guildhall = {
		{ Id = "Estate", Label = "Facilities & Staff" },
		{ Id = "Ledger", Label = "Vault & Ledger" },
	},
	WarLedger = {
		{ Id = "Calamity", Label = "War Ledger" },
		{ Id = "Calendar", Label = "120d Schedule" },
		{ Id = "Legends", Label = "Legends & Fallen" },
	},
}

local TAB_ORDER: { PrimaryTab } = { "Portal", "Party", "Expeditions", "Recruitment", "Guildhall", "WarLedger" }
local TAB_LABELS: { [PrimaryTab]: string } = {
	Portal = "Portal",
	Party = "Party",
	Expeditions = "Expeditions",
	Recruitment = "Recruitment",
	Guildhall = "Guildhall",
	WarLedger = "War Ledger",
}

local currentTab: PrimaryTab = "Portal"
local currentSubTab: string = "Portal"
local preselectExtraId: string? = nil
local isAdvancingDay = false
local isClockRunning = false
local isLiveModalOpen = false
local isSettingsOpen = false
local seals: { TomeDrawer.SealEntry } = {}

function AppShell.Mount(playerGui: PlayerGui, initialState: Types.ClientStateSnapshot)
	local gui = Instance.new("ScreenGui")
	gui.Name = "GuildmasterDashboard"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.Parent = playerGui

	local uiScale = Instance.new("UIScale")
	uiScale.Scale = SettingsStore.GetEffectiveScale()
	uiScale.Parent = gui

	-- Full-screen opaque pure-2D Obsidian backdrop with subtle ember top glow
	local backdrop = Theme.MakeFrame(gui, UDim2.new(1, 0, 1, 0), nil, Color3.fromRGB(255, 255, 255), 0)
	backdrop.Name = "Backdrop"
	backdrop.ZIndex = 0
	backdrop.Active = true
	Theme.ApplyGradient(backdrop, Color3.fromRGB(22, 17, 14), Theme.BgVoid, 90)

	local emberGlow = Theme.MakeFrame(backdrop, UDim2.new(1, 0, 0, 160), nil, Color3.fromRGB(255, 255, 255), 0)
	emberGlow.ZIndex = 1
	local eGrad = Instance.new("UIGradient")
	eGrad.Color = ColorSequence.new(Theme.Ember, Theme.Ember)
	eGrad.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.84),
		NumberSequenceKeypoint.new(0.55, 0.95),
		NumberSequenceKeypoint.new(1, 1),
	})
	eGrad.Rotation = 90
	eGrad.Parent = emberGlow

	-- Safe Zone Root
	local safeRoot = Theme.MakeFrame(gui, UDim2.new(1, 0, 1, 0), nil, Theme.BgVoid, 1)
	safeRoot.Name = "SafeRoot"
	safeRoot.ZIndex = 1
	local safePad = Instance.new("UIPadding")
	safePad.Parent = safeRoot

	local function applySafeZone()
		local s = SettingsStore.Get()
		local scale = math.max(0.5, SettingsStore.GetEffectiveScale())
		local cam = Workspace.CurrentCamera
		local vp = if cam then cam.ViewportSize else Vector2.new(1600, 900)
		local insetTop, _ = GuiService:GetGuiInset()
		local marginX = math.floor((vp.X / scale) * s.SafeZonePct)
		local marginY = math.floor((vp.Y / scale) * s.SafeZonePct)
		safePad.PaddingLeft = UDim.new(0, math.max(10, marginX))
		safePad.PaddingRight = UDim.new(0, math.max(10, marginX))
		safePad.PaddingTop = UDim.new(0, math.max(6, marginY + math.floor(insetTop.Y / scale)))
		safePad.PaddingBottom = UDim.new(0, math.max(8, marginY))
		uiScale.Scale = scale
	end
	applySafeZone()

	-- Default Pinned Seals (max 4)
	seals = {}
	if DungeonsConfig.List[1] then
		table.insert(seals, { Id = "dng_" .. DungeonsConfig.List[1].Id, Label = DungeonsConfig.List[1].Name, Kind = "Dungeon", TargetId = DungeonsConfig.List[1].Id })
	end
	if initialState.Roster[1] then
		local topHero = initialState.Roster[1]
		table.insert(seals, { Id = "adv_" .. topHero.Id, Label = string.split(topHero.Name, " ")[1] .. " (" .. topHero.ClassId .. ")", Kind = "Adventurer", TargetId = topHero.Id })
	end
	table.insert(seals, { Id = "tab_exp", Label = "Expeditions", Kind = "Tab", TargetId = "Expeditions" })

	-- Main Chrome Container
	local chrome = Theme.MakeFrame(safeRoot, UDim2.new(1, 0, 1, 0), UDim2.new(0.5, 0, 0.5, 0), Theme.BgVoid, 1)
	chrome.AnchorPoint = Vector2.new(0.5, 0.5)
	chrome.ZIndex = 2
	local maxSize = Instance.new("UISizeConstraint")
	maxSize.MaxSize = Vector2.new(1660, 990)
	maxSize.Parent = chrome

	-- ========================================================================
	-- TOP CHROME (98px: 58px Primary Bar + 38px Secondary Sub-Nav & Seals Bar)
	-- ========================================================================
	local topChrome = Theme.MakeFrame(chrome, UDim2.new(1, 0, 0, 98), nil, Theme.BgPanel, 0.02)
	topChrome.ZIndex = 15
	Theme.Corner(topChrome, 7)
	Theme.Stroke(topChrome, Theme.BorderGold, 1.2)
	Theme.ApplyGradient(topChrome, Color3.fromRGB(255, 255, 255), Color3.fromRGB(205, 196, 184), 90)

	local primaryBar = Theme.MakeFrame(topChrome, UDim2.new(1, 0, 0, 58), nil, Theme.BgPanel, 1)
	primaryBar.ZIndex = 16
	Theme.Padding(primaryBar, 12, 6)

	-- Brand Cluster (left, 184px)
	Theme.MakeHeraldicShield(primaryBar, 34, 38, UDim2.new(0, 0, 0.5, -19))
	local guildLabel = Theme.MakeLabel(primaryBar, "", UDim2.new(0, 140, 0, 22), UDim2.new(0, 42, 0, 2), 14, Theme.GoldBright, true, Enum.TextXAlignment.Left, Theme.FontDisplay)
	guildLabel.TextTruncate = Enum.TextTruncate.AtEnd
	local guildSub = Theme.MakeLabel(primaryBar, "", UDim2.new(0, 140, 0, 18), UDim2.new(0, 42, 0, 24), 13, Theme.TextMuted, false, Enum.TextXAlignment.Left, Theme.FontMono)

	-- 6 Primary Tabs inside carved stone pill bar
	local tabBar = Theme.MakeFrame(primaryBar, UDim2.new(0, 520, 0, 38), UDim2.new(0, 190, 0.5, -19), Theme.BgInset, 0)
	Theme.Corner(tabBar, 6)
	Theme.Stroke(tabBar, Theme.Border, 1)
	Theme.Padding(tabBar, 3, 3)
	local tabLayout = Instance.new("UIListLayout")
	tabLayout.FillDirection = Enum.FillDirection.Horizontal
	tabLayout.Padding = UDim.new(0, 2)
	tabLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	tabLayout.Parent = tabBar

	local tabWidgets: { [PrimaryTab]: { Button: TextButton, Badge: Frame?, BadgeLbl: TextLabel? } } = {}

	-- Command Search Box
	local searchWrap = Theme.MakeFrame(primaryBar, UDim2.new(1, -1012, 0, 34), UDim2.new(0, 716, 0.5, -17), Theme.BgInset, 0)
	searchWrap.ZIndex = 25
	Theme.Corner(searchWrap, 5)
	Theme.Stroke(searchWrap, Theme.Border, 1)
	local searchConstraint = Instance.new("UISizeConstraint")
	searchConstraint.MinSize = Vector2.new(90, 0)
	searchConstraint.MaxSize = Vector2.new(240, math.huge)
	searchConstraint.Parent = searchWrap

	local searchBox = Instance.new("TextBox")
	searchBox.Size = UDim2.new(1, -28, 1, 0)
	searchBox.Position = UDim2.new(0, 8, 0, 0)
	searchBox.BackgroundTransparency = 1
	searchBox.Text = ""
	searchBox.PlaceholderText = "Search heroes, crypts..."
	searchBox.PlaceholderColor3 = Theme.TextMuted
	searchBox.TextColor3 = Theme.TextPrimary
	searchBox.Font = Theme.FontBody
	searchBox.TextSize = 13
	searchBox.TextXAlignment = Enum.TextXAlignment.Left
	searchBox.ClearTextOnFocus = false
	searchBox.ZIndex = 26
	searchBox.Parent = searchWrap

	local slashHint = Theme.MakeLabel(searchWrap, "/", UDim2.new(0, 18, 0, 20), UDim2.new(1, -22, 0.5, -10), 12, Theme.TextMuted, true, Enum.TextXAlignment.Center, Theme.FontMono)
	slashHint.ZIndex = 26

	local searchDropdown = Theme.MakeFrame(topChrome, UDim2.new(0, 290, 0, 0), UDim2.new(0, 716, 0, 56), Theme.BgCard, 0)
	searchDropdown.AutomaticSize = Enum.AutomaticSize.Y
	searchDropdown.ZIndex = 55
	searchDropdown.Visible = false
	Theme.Corner(searchDropdown, 6)
	Theme.Stroke(searchDropdown, Theme.BorderGold, 1.2)
	local sdLayout = Instance.new("UIListLayout")
	sdLayout.SortOrder = Enum.SortOrder.LayoutOrder
	sdLayout.Parent = searchDropdown

	-- Right Cluster: Date Pill + Advance Day Ember Button + Settings
	local rightCluster = Theme.MakeFrame(primaryBar, UDim2.new(0, 288, 1, 0), UDim2.new(1, -288, 0, 0), Theme.BgPanel, 1)
	local dateLabel = Theme.MakeLabel(rightCluster, "", UDim2.new(0, 108, 0, 20), UDim2.new(0, 0, 0, 3), 13, Theme.TextPrimary, true, Enum.TextXAlignment.Right, Theme.FontUI)
	local statusLabel = Theme.MakeLabel(rightCluster, "", UDim2.new(0, 108, 0, 18), UDim2.new(0, 0, 0, 22), 12, Theme.Gold, false, Enum.TextXAlignment.Right, Theme.FontMono)
	local continueBtn = Theme.MakeButton(rightCluster, "ADVANCE DAY", UDim2.new(0, 130, 0, 38), UDim2.new(0, 114, 0.5, -19), Theme.BtnEmber, 13)
	local cfgBtn = Theme.MakeButton(rightCluster, "CFG", UDim2.new(0, 38, 0, 38), UDim2.new(1, -38, 0.5, -19), Theme.BtnNeutral, 12)
	TooltipController.Bind(cfgBtn, "Display Settings", "Adjust UI scale, safe zones, colorblind palette, and reduced motion.", InputPromptService.GetPrompt("Settings"))

	-- Secondary Bar (divider + Sub-Nav + Pinned Seals)
	local divider = Theme.MakeFrame(topChrome, UDim2.new(1, 0, 0, 1), UDim2.new(0, 0, 0, 58), Theme.Border, 0.25)
	divider.ZIndex = 16

	local secondaryBar = Theme.MakeFrame(topChrome, UDim2.new(1, 0, 0, 39), UDim2.new(0, 0, 0, 59), Theme.BgInset, 0.35)
	secondaryBar.ZIndex = 16
	Theme.Padding(secondaryBar, 12, 4)

	local subLinksRow = Theme.MakeFrame(secondaryBar, UDim2.new(0.42, 0, 1, 0), nil, Theme.BgInset, 1)
	local slLayout = Instance.new("UIListLayout")
	slLayout.FillDirection = Enum.FillDirection.Horizontal
	slLayout.Padding = UDim.new(0, 6)
	slLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	slLayout.Parent = subLinksRow

	local deadlinesRow = Theme.MakeFrame(secondaryBar, UDim2.new(0.32, 0, 1, 0), UDim2.new(0.42, 0, 0, 0), Theme.BgInset, 1)
	local dlLayout = Instance.new("UIListLayout")
	dlLayout.SortOrder = Enum.SortOrder.LayoutOrder
	dlLayout.FillDirection = Enum.FillDirection.Horizontal
	dlLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	dlLayout.Padding = UDim.new(0, 6)
	dlLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	dlLayout.Parent = deadlinesRow

	local sealsRow = Theme.MakeFrame(secondaryBar, UDim2.new(0.26, 0, 1, 0), UDim2.new(0.74, 0, 0, 0), Theme.BgInset, 1)
	local srLayout = Instance.new("UIListLayout")
	srLayout.SortOrder = Enum.SortOrder.LayoutOrder
	srLayout.FillDirection = Enum.FillDirection.Horizontal
	srLayout.HorizontalAlignment = Enum.HorizontalAlignment.Right
	srLayout.Padding = UDim.new(0, 6)
	srLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	srLayout.Parent = sealsRow

	-- Full-Width Content Canvas
	local contentBasePos = UDim2.new(0, 0, 0, 106)
	local content = Theme.MakeFrame(chrome, UDim2.new(1, 0, 1, -106), contentBasePos, Theme.BgVoid, 1)
	content.ZIndex = 2

	-- Mount Global Overlays
	NotificationQueue.Mount(safeRoot)
	TooltipController.Mount(gui)
	StateStore.SubscribeToast(function(ok: boolean, msg: string)
		NotificationQueue.Push(ok, msg)
	end)

	local toggleSettings, getSettingsOpen = SettingsModal.Mount(safeRoot, function(open: boolean)
		isSettingsOpen = open
	end)
	cfgBtn.MouseButton1Click:Connect(toggleSettings)

	local renderCurrent: (state: Types.ClientStateSnapshot, animate: boolean?) -> ()
	local navigate: (tab: string, subTab: string?, extraId: string?) -> ()

	local function isSealPinned(sealId: string): boolean
		for _, s in ipairs(seals) do
			if s.Id == sealId then return true end
		end
		return false
	end

	local function renderSeals()
		Theme.ClearChildren(sealsRow)
		local lbl = Theme.MakeLabel(sealsRow, "SEALS:", UDim2.new(0, 48, 0, 22), nil, 11, Theme.TextMuted, true, Enum.TextXAlignment.Right, Theme.FontUI)
		lbl.LayoutOrder = 0
		for idx, seal in ipairs(seals) do
			local chip = Theme.MakeButton(sealsRow, seal.Label, UDim2.new(0, math.clamp(#seal.Label * 7 + 22, 68, 138), 0, 24), nil, Theme.BgCard, 12)
			chip.LayoutOrder = idx
			chip.MouseButton1Click:Connect(function()
				if seal.Kind == "Adventurer" then
					TomeDrawer.OpenAdventurer(seal.TargetId)
				elseif seal.Kind == "Dungeon" then
					TomeDrawer.OpenDungeon(seal.TargetId)
				else
					navigate(seal.TargetId, nil, nil)
				end
			end)
		end
	end

	local function togglePinSeal(seal: TomeDrawer.SealEntry)
		for i, s in ipairs(seals) do
			if s.Id == seal.Id then
				table.remove(seals, i)
				renderSeals()
				NotificationQueue.Push(true, "Unpinned seal: " .. seal.Label)
				return
			end
		end
		if #seals >= 4 then
			table.remove(seals, 1)
		end
		table.insert(seals, seal)
		renderSeals()
		NotificationQueue.Push(true, "Pinned seal: " .. seal.Label)
	end

	TomeDrawer.Mount(safeRoot, {
		GetState = function() return StateStore.Get() end,
		OnNavigate = function(tab: string, subTab: string?, extraId: string?)
			navigate(tab, subTab, extraId)
		end,
		OnPinSeal = togglePinSeal,
		IsPinned = isSealPinned,
	})

	local function stopSmartClock()
		isClockRunning = false
	end

	local function triggerAdvanceDay()
		if isLiveModalOpen or isSettingsOpen then
			return
		end
		if isClockRunning then
			stopSmartClock()
			continueBtn.Text = "CONTINUE ›"
			continueBtn.BackgroundColor3 = Theme.BtnEmber
			return
		end
		local st = StateStore.Get()
		if st.Calamity and st.Calamity.InOffSeason then
			navigate("WarLedger", "Calamity", nil)
			NotificationQueue.Push(true, "Off-Season active — open War Ledger to begin next year.")
			return
		end
		if st.HasUrgentInbox then
			navigate("Portal", "Inbox", nil)
			NotificationQueue.Push(false, "Respond to the urgent Priority Writ first.")
			return
		end
		isClockRunning = true
		continueBtn.Text = "PAUSE ■"
		continueBtn.BackgroundColor3 = Theme.BtnNeutral

		task.spawn(function()
			local steps = 0
			while isClockRunning and steps < 30 and not isLiveModalOpen and not isSettingsOpen do
				isAdvancingDay = true
				local res = StateStore.Dispatch("AdvanceDay", {})
				isAdvancingDay = false
				steps += 1
				if not res or not res.Ok then
					isClockRunning = false
					break
				end
				local extra = res.Extra
				if extra and extra.Interrupted then
					isClockRunning = false
					if extra.Reason then
						NotificationQueue.Push(extra.Category ~= "Finance", extra.Reason)
					end
					break
				end
				task.wait(0.18)
			end
			isClockRunning = false
			renderCurrent(StateStore.Get(), false)
		end)
	end

	continueBtn.MouseButton1Click:Connect(triggerAdvanceDay)

	local function renderSubNav()
		Theme.ClearChildren(subLinksRow)
		local defs = SUB_NAV[currentTab] or {}
		for idx, def in ipairs(defs) do
			local active = (not def.IsDrawer) and (currentSubTab == def.Id)
			local btn = Theme.MakeButton(
				subLinksRow,
				def.Label,
				UDim2.new(0, math.clamp(#def.Label * 7 + 26, 92, 152), 0, 26),
				nil,
				if active then Theme.BgParchment else Theme.BgInset,
				12
			)
			btn.LayoutOrder = idx
			if active then
				local s = btn:FindFirstChildOfClass("UIStroke")
				if s then s.Color = Theme.BorderGold end
				btn.TextColor3 = Theme.GoldBright
			else
				btn.TextColor3 = Theme.TextSecondary
			end
			btn.MouseButton1Click:Connect(function()
				if def.IsDrawer and def.Id == "Codex" then
					TomeDrawer.OpenCodex()
				else
					currentSubTab = def.Id
					preselectExtraId = nil
					renderCurrent(StateStore.Get(), false)
				end
			end)
		end
	end

	renderCurrent = function(state: Types.ClientStateSnapshot, animate: boolean?)
		local sem = Theme.GetSemantic()
		guildLabel.Text = state.GuildName:upper()
		guildSub.Text = string.format("T%d • %s", state.GuildTier, StatCalculator.FormatGold(state.Gold))
		dateLabel.Text = state.FormattedDate

		if state.Calamity and state.Calamity.InOffSeason then
			statusLabel.Text = "OFF-SEASON"
			statusLabel.TextColor3 = Theme.GoldBright
		elseif state.HasUrgentInbox then
			statusLabel.Text = "Urgent Writ!"
			statusLabel.TextColor3 = Theme.AccentRed
		elseif #state.ActiveExpeditions > 0 then
			statusLabel.Text = tostring(#state.ActiveExpeditions) .. " Active Delve"
			statusLabel.TextColor3 = Theme.ArcaneBright
		else
			statusLabel.Text = "Smart Clock Ready"
			statusLabel.TextColor3 = Theme.Gold
		end

		if isClockRunning then
			continueBtn.Text = "PAUSE ■"
			continueBtn.BackgroundColor3 = Theme.BtnNeutral
		elseif state.Calamity and state.Calamity.InOffSeason then
			continueBtn.Text = "OFF-SEASON ›"
			continueBtn.BackgroundColor3 = sem.BtnGold
		elseif state.HasUrgentInbox then
			continueBtn.Text = "URGENT WRIT ›"
			continueBtn.BackgroundColor3 = sem.BtnGold
		else
			continueBtn.Text = "CONTINUE ›"
			continueBtn.BackgroundColor3 = Theme.BtnEmber
		end

		for _, id in ipairs(TAB_ORDER) do
			local w = tabWidgets[id]
			if w then
				local active = (currentTab == id)
				w.Button.BackgroundColor3 = if active then Theme.BgCardHover else Theme.BgInset
				w.Button.TextColor3 = if active then Theme.GoldBright else Theme.TextSecondary
				local stroke = w.Button:FindFirstChildOfClass("UIStroke")
				if stroke then
					stroke.Color = if active then Theme.BorderGold else Color3.fromRGB(0, 0, 0)
					stroke.Transparency = if active then 0 else 1
				end
				if id == "Portal" and w.Badge and w.BadgeLbl then
					local count = state.UnreadInboxCount
					w.Badge.Visible = count > 0
					w.BadgeLbl.Text = tostring(count)
				end
			end
		end

		renderSubNav()
		-- Pinned Horizon Deadlines (strictly top 2-3 nearest, uncluttered)
		Theme.ClearChildren(deadlinesRow)
		local pList = state.PinnedDeadlines or {}
		for idx = 1, math.min(3, #pList) do
			local dl = pList[idx]
			local tagCol = if dl.Kind == "Calamity" then sem.Danger
				elseif dl.Kind == "Salvage" then sem.Warning
				elseif dl.Kind == "Vanguard" then Theme.Gold
				elseif dl.Kind == "Wage" then Theme.AccentRed
				else sem.Info
			local short = string.format("%s %dd", dl.Kind, dl.DaysLeft)
			local chip = Theme.MakeButton(deadlinesRow, short, UDim2.new(0, math.clamp(#short * 7 + 18, 72, 118), 0, 24), nil, Theme.BgCard, 11)
			chip.LayoutOrder = idx
			chip.TextColor3 = tagCol
			local st = chip:FindFirstChildOfClass("UIStroke")
			if st then st.Color = tagCol end
			chip.MouseButton1Click:Connect(function()
				navigate("WarLedger", "Calendar", nil)
			end)
		end
		renderSeals()

		local portalHooks: PortalView.PortalHooks = {
			OnNavigate = function(tab, sub, extra) navigate(tab, sub, extra) end,
			OpenAdventurer = function(advId) TomeDrawer.OpenAdventurer(advId) end,
			OpenMissive = function(evId) TomeDrawer.OpenMissive(evId) end,
			OpenDungeon = function(dId) TomeDrawer.OpenDungeon(dId) end,
			OpenCodex = function() TomeDrawer.OpenCodex() end,
			AdvanceDay = triggerAdvanceDay,
		}

		if currentTab == "Portal" then
			if currentSubTab == "Inbox" then
				InboxView.Render(content, state, preselectExtraId)
			else
				PortalView.Render(content, state, portalHooks)
			end
		elseif currentTab == "Party" then
			SquadView.Render(content, state, currentSubTab, {
				OpenAdventurer = function(advId: string) TomeDrawer.OpenAdventurer(advId) end,
			})
		elseif currentTab == "Expeditions" then
			DungeonsView.Render(content, state, currentSubTab, {
				PreselectDungeonId = preselectExtraId,
				OpenDungeon = function(dId: string) TomeDrawer.OpenDungeon(dId) end,
			})
		elseif currentTab == "Recruitment" then
			MarketView.Render(content, state, currentSubTab)
		elseif currentTab == "Guildhall" then
			FacilitiesView.Render(content, state, currentSubTab)
		elseif currentTab == "WarLedger" then
			WarLedgerView.Render(content, state, currentSubTab, {
				OnOpenLive = function(_expId: string)
					isLiveModalOpen = true
				end,
			})
		end

		preselectExtraId = nil

		if animate then
			content.Position = contentBasePos
			Theme.AnimateEnter(content)
		end
	end

	navigate = function(tab: string, subTab: string?, extraId: string?)
		local matched: PrimaryTab? = nil
		for _, t in ipairs(TAB_ORDER) do
			if t == tab then matched = t break end
		end
		if not matched then return end
		TooltipController.Hide()
		currentTab = matched
		if subTab then
			currentSubTab = subTab
		else
			local defs = SUB_NAV[matched]
			currentSubTab = if defs and defs[1] then defs[1].Id else matched
		end
		preselectExtraId = extraId
		renderCurrent(StateStore.Get(), true)
	end

	-- Create 6 Primary Tab buttons
	for idx, id in ipairs(TAB_ORDER) do
		local w = if id == "Portal" then 84 elseif id == "Expeditions" then 96 elseif id == "Recruitment" then 98 elseif id == "WarLedger" then 94 elseif id == "Guildhall" then 84 else 70
		local btn = Theme.MakeButton(tabBar, TAB_LABELS[id] or id, UDim2.new(0, w, 0, 30), nil, Theme.BgInset, 13)
		btn.LayoutOrder = idx
		local badge: Frame? = nil
		local badgeLbl: TextLabel? = nil
		if id == "Portal" then
			btn.TextXAlignment = Enum.TextXAlignment.Left
			local pad = Instance.new("UIPadding")
			pad.PaddingLeft = UDim.new(0, 12)
			pad.Parent = btn
			badge, badgeLbl = Theme.MakeWaxBadge(btn, initialState.UnreadInboxCount, UDim2.new(1, -26, 0.5, -9))
		end
		tabWidgets[id] = { Button = btn, Badge = badge, BadgeLbl = badgeLbl }
		btn.MouseButton1Click:Connect(function()
			navigate(id, nil, nil)
		end)
	end

	-- Command Search filtering
	local function updateSearchResults(query: string)
		Theme.ClearChildren(searchDropdown)
		local q = string.lower(string.gsub(query, "^%s*(.-)%s*$", "%1"))
		if #q == 0 then
			searchDropdown.Visible = false
			return
		end
		local st = StateStore.Get()
		local results: { { Label: string, Kind: string, Run: () -> () } } = {}
		for _, a in ipairs(st.Roster) do
			if string.find(string.lower(a.Name), q, 1, true) or string.find(string.lower(a.ClassId), q, 1, true) then
				table.insert(results, { Label = a.Name, Kind = a.ClassId, Run = function() TomeDrawer.OpenAdventurer(a.Id) end })
			end
		end
		for _, d in ipairs(DungeonsConfig.List) do
			if string.find(string.lower(d.Name), q, 1, true) then
				table.insert(results, { Label = d.Name, Kind = "Dungeon", Run = function() TomeDrawer.OpenDungeon(d.Id) end })
			end
		end
		for _, fid in ipairs(FacilitiesConfig.Order) do
			local def = FacilitiesConfig.Defs[fid]
			if string.find(string.lower(def.Name), q, 1, true) then
				table.insert(results, { Label = def.Name, Kind = "Estate", Run = function() navigate("Guildhall", "Estate", nil) end })
			end
		end
		if string.find("guildpedia tome codex help", q, 1, true) then
			table.insert(results, { Label = "GuildPedia Tome", Kind = "Codex", Run = function() TomeDrawer.OpenCodex() end })
		end

		if #results == 0 then
			Theme.MakeLabel(searchDropdown, "No matching entries.", UDim2.new(1, -16, 0, 30), UDim2.new(0, 8, 0, 0), 13, Theme.TextMuted, false)
		else
			for i = 1, math.min(6, #results) do
				local item = results[i]
				local row = Theme.MakeButton(searchDropdown, "", UDim2.new(1, 0, 0, 32), nil, Theme.BgCard, 13)
				row.LayoutOrder = i
				Theme.MakeLabel(row, item.Label, UDim2.new(1, -90, 1, 0), UDim2.new(0, 10, 0, 0), 13, Theme.TextPrimary, false)
				Theme.MakeLabel(row, item.Kind:upper(), UDim2.new(0, 76, 1, 0), UDim2.new(1, -82, 0, 0), 11, Theme.Gold, true, Enum.TextXAlignment.Right, Theme.FontMono)
				row.MouseButton1Click:Connect(function()
					searchBox.Text = ""
					searchDropdown.Visible = false
					item.Run()
				end)
			end
		end
		searchDropdown.Visible = true
	end

	searchBox:GetPropertyChangedSignal("Text"):Connect(function()
		updateSearchResults(searchBox.Text)
	end)
	searchBox.FocusLost:Connect(function()
		task.delay(0.15, function()
			if not searchBox:IsFocused() then
				searchDropdown.Visible = false
			end
		end)
	end)

	-- Keyboard & Controller Shortcuts
	local function cycleTab(delta: number)
		local idx = table.find(TAB_ORDER, currentTab) or 1
		local nextIdx = ((idx - 1 + delta) % #TAB_ORDER) + 1
		navigate(TAB_ORDER[nextIdx], nil, nil)
	end

	UserInputService.InputBegan:Connect(function(input, gameProcessed)
		if UserInputService:GetFocusedTextBox() ~= nil then
			if input.KeyCode == Enum.KeyCode.Escape then
				searchDropdown.Visible = false
			end
			return
		end
		if gameProcessed then return end
		local kc = input.KeyCode
		if kc == Enum.KeyCode.Slash then
			searchBox:CaptureFocus()
		elseif kc == Enum.KeyCode.Space or kc == Enum.KeyCode.ButtonY then
			if not TomeDrawer.IsOpen() then triggerAdvanceDay() end
		elseif kc == Enum.KeyCode.Q or kc == Enum.KeyCode.ButtonL1 then
			if not isLiveModalOpen and not isSettingsOpen and not TomeDrawer.IsOpen() then cycleTab(-1) end
		elseif kc == Enum.KeyCode.E or kc == Enum.KeyCode.ButtonR1 then
			if not isLiveModalOpen and not isSettingsOpen and not TomeDrawer.IsOpen() then cycleTab(1) end
		elseif kc == Enum.KeyCode.Tab or kc == Enum.KeyCode.ButtonStart then
			if not isLiveModalOpen then toggleSettings() end
		elseif kc == Enum.KeyCode.Escape or kc == Enum.KeyCode.ButtonB then
			if TomeDrawer.IsOpen() then
				TomeDrawer.Close()
			elseif getSettingsOpen() then
				toggleSettings()
			end
		end
	end)

	SettingsStore.Subscribe(function()
		applySafeZone()
		renderCurrent(StateStore.Get(), false)
	end)
	InputPromptService.Subscribe(function()
		renderCurrent(StateStore.Get(), false)
	end)

	local onLiveTick = LiveExpeditionModal.Mount(safeRoot, function(open: boolean)
		isLiveModalOpen = open
	end)
	StateStore.SubscribeLiveTick(onLiveTick)
	StateStore.Subscribe(function(newState)
		if not isLiveModalOpen then
			renderCurrent(newState, false)
		end
		if TomeDrawer.IsOpen() then
			TomeDrawer.Refresh(newState)
		end
	end)

	renderCurrent(initialState, true)
end

return AppShell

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
local AssetRegistry = require(script.Parent.AssetRegistry)
local MedievalKit = require(script.Parent.Components.MedievalKit)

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
local StyleGalleryView = require(script.Parent.Views.StyleGalleryView)
local LiveExpeditionModal = require(script.Parent.Views.LiveExpeditionModal)
local SettingsModal = require(script.Parent.Views.SettingsModal)

local AppShell = {}

type PrimaryTab = "Portal" | "Party" | "Expeditions" | "Recruitment" | "Guildhall" | "WarLedger"
type SubDef = { Id: string, Label: string, IsDrawer: boolean? }

local SUB_NAV: { [PrimaryTab]: { SubDef } } = {
	Portal = {
		{ Id = "Portal", Label = "Guild Dashboard" },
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
local isClockRunning = false
local isLiveModalOpen = false
local isSettingsOpen = false
local isStyleGalleryOpen = false
local isChronicleExpanded = false
local seals: { TomeDrawer.SealEntry } = {}

local externalNavigate: ((tab: string, subTab: string?, extraId: string?) -> ())? = nil
local externalOpenGallery: (() -> ())? = nil

function AppShell.Navigate(tab: string, subTab: string?, extraId: string?)
	if externalNavigate then
		externalNavigate(tab, subTab, extraId)
	end
end

function AppShell.OpenStyleGallery()
	if externalOpenGallery then
		externalOpenGallery()
	end
end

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

	-- Candlelit obsidian-walnut desk backdrop with warm muted hearth vignette
	local backdrop = Theme.MakeFrame(gui, UDim2.new(1, 0, 1, 0), nil, Color3.fromRGB(255, 255, 255), 0)
	backdrop.Name = "Backdrop"
	backdrop.ZIndex = 0
	backdrop.Active = true
	Theme.ApplyGradient(backdrop, Theme.DeskWalnut, Theme.DeskObsidian, 90)

	local candleGlow = Theme.MakeFrame(backdrop, UDim2.new(1, 0, 0, 180), nil, Color3.fromRGB(255, 255, 255), 0)
	candleGlow.ZIndex = 1
	local eGrad = Instance.new("UIGradient")
	eGrad.Color = ColorSequence.new(Color3.fromRGB(168, 122, 62), Color3.fromRGB(110, 88, 61))
	eGrad.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.88),
		NumberSequenceKeypoint.new(0.55, 0.96),
		NumberSequenceKeypoint.new(1, 1),
	})
	eGrad.Rotation = 90
	eGrad.Parent = candleGlow

	-- Safe Zone Root
	local safeRoot = Theme.MakeFrame(gui, UDim2.new(1, 0, 1, 0), nil, Theme.DeskObsidian, 1)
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
		table.insert(seals, { Id = "adv_" .. topHero.Id, Label = string.split(topHero.Name, " ")[1], Kind = "Adventurer", TargetId = topHero.Id })
	end

	-- Main Chrome Container
	local chrome = Theme.MakeFrame(safeRoot, UDim2.new(1, 0, 1, 0), UDim2.new(0.5, 0, 0.5, 0), Theme.DeskObsidian, 1)
	chrome.AnchorPoint = Vector2.new(0.5, 0.5)
	chrome.ZIndex = 2
	local maxSize = Instance.new("UISizeConstraint")
	maxSize.MaxSize = Vector2.new(1660, 990)
	maxSize.Parent = chrome

	-- ========================================================================
	-- TOP CHROME (98px: 58px Primary Iron Bar + 39px Sub-Nav / Deadlines / Seals)
	-- ========================================================================
	-- Top Chrome (aligned 4px inset on left/right so every frame lines up pixel-for-pixel)
	local topChrome = Theme.MakeFrame(chrome, UDim2.new(1, -8, 0, 98), UDim2.new(0, 4, 0, 0), Theme.ChromeIron, 0.01)
	topChrome.ZIndex = 15
	Theme.Corner(topChrome, Theme.RadiusFrame)
	Theme.Stroke(topChrome, Theme.BorderGold, 1.2)
	Theme.ApplyGradient(topChrome, Color3.fromRGB(255, 255, 255), Color3.fromRGB(214, 204, 192), 90)

	local topGlint = Theme.MakeFrame(topChrome, UDim2.new(1, -12, 0, 1), UDim2.new(0, 6, 0, 1), Theme.BorderLight, 0.55)
	topGlint.ZIndex = 17

	local primaryBar = Theme.MakeFrame(topChrome, UDim2.new(1, 0, 0, 58), nil, Theme.ChromeIron, 1)
	primaryBar.ZIndex = 16
	Theme.Padding(primaryBar, 10, 6)

	-- Brand + Glanceable Economy / Roster Cluster (left, 256px)
	AssetRegistry.RenderSlot(primaryBar, "Emblem:Guild", UDim2.new(0, 34, 0, 38), UDim2.new(0, 0, 0.5, -19))
	local guildLabel = Theme.MakeLabel(primaryBar, "", UDim2.new(0, 212, 0, 20), UDim2.new(0, 42, 0, 1), 14, Theme.GoldBright, true, Enum.TextXAlignment.Left, Theme.FontDisplay)
	guildLabel.TextTruncate = Enum.TextTruncate.AtEnd
	local econRow = Theme.MakeFrame(primaryBar, UDim2.new(0, 218, 0, 20), UDim2.new(0, 42, 0, 23), Theme.ChromeIron, 1)
	local econLayout = Instance.new("UIListLayout")
	econLayout.SortOrder = Enum.SortOrder.LayoutOrder
	econLayout.FillDirection = Enum.FillDirection.Horizontal
	econLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	econLayout.Padding = UDim.new(0, 5)
	econLayout.Parent = econRow

	local econCoin = MedievalKit.GoldIcon(econRow, 15)
	econCoin.Name = "TopGoldCoin"
	econCoin.LayoutOrder = 1

	local goldValLabel = Theme.MakeLabel(econRow, "", UDim2.new(0, 0, 0, 20), nil, 14, Theme.GoldBright, true, Enum.TextXAlignment.Left, Theme.FontMono)
	goldValLabel.AutomaticSize = Enum.AutomaticSize.X
	goldValLabel.TextWrapped = false
	goldValLabel.LayoutOrder = 2

	local deltaLabel = Theme.MakeLabel(econRow, "", UDim2.new(0, 0, 0, 20), nil, 14, Theme.CrimsonText, true, Enum.TextXAlignment.Left, Theme.FontMono)
	deltaLabel.AutomaticSize = Enum.AutomaticSize.X
	deltaLabel.TextWrapped = false
	deltaLabel.LayoutOrder = 3

	local rosterMiniLabel = Theme.MakeLabel(econRow, "", UDim2.new(0, 0, 0, 20), nil, 14, Theme.TextMuted, false, Enum.TextXAlignment.Left, Theme.FontMono)
	rosterMiniLabel.AutomaticSize = Enum.AutomaticSize.X
	rosterMiniLabel.TextWrapped = false
	rosterMiniLabel.LayoutOrder = 4

	-- 6 Primary Ribbon Tabs inside recessed iron bar (558px)
	local tabBar = Theme.MakeFrame(primaryBar, UDim2.new(0, 558, 0, 38), UDim2.new(0, 260, 0.5, -19), Theme.BgInset, 0)
	Theme.Corner(tabBar, Theme.RadiusSharp)
	Theme.Stroke(tabBar, Theme.Border, 1)
	Theme.Padding(tabBar, 3, 3)
	local tabLayout = Instance.new("UIListLayout")
	tabLayout.SortOrder = Enum.SortOrder.LayoutOrder
	tabLayout.FillDirection = Enum.FillDirection.Horizontal
	tabLayout.Padding = UDim.new(0, 3)
	tabLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	tabLayout.Parent = tabBar

	local tabWidgets: { [PrimaryTab]: { Button: TextButton, Badge: Frame?, BadgeLbl: TextLabel? } } = {}

	-- Flex Command Search Box
	local searchWrap = Theme.MakeFrame(primaryBar, UDim2.new(1, -1140, 0, 34), UDim2.new(0, 824, 0.5, -17), Theme.BgInset, 0)
	searchWrap.ZIndex = 25
	Theme.Corner(searchWrap, Theme.RadiusSharp)
	Theme.Stroke(searchWrap, Theme.Border, 1)
	local searchConstraint = Instance.new("UISizeConstraint")
	searchConstraint.MinSize = Vector2.new(86, 0)
	searchConstraint.MaxSize = Vector2.new(220, math.huge)
	searchConstraint.Parent = searchWrap

	local searchBox = Instance.new("TextBox")
	searchBox.Size = UDim2.new(1, -26, 1, 0)
	searchBox.Position = UDim2.new(0, 8, 0, 0)
	searchBox.BackgroundTransparency = 1
	searchBox.Text = ""
	searchBox.PlaceholderText = "Search..."
	searchBox.PlaceholderColor3 = Theme.TextMuted
	searchBox.TextColor3 = Theme.TextPrimary
	searchBox.Font = Theme.FontBody
	searchBox.TextSize = 14
	searchBox.TextXAlignment = Enum.TextXAlignment.Left
	searchBox.ClearTextOnFocus = false
	searchBox.ZIndex = 26
	searchBox.Parent = searchWrap

	local slashHint = Theme.MakeLabel(searchWrap, "/", UDim2.new(0, 18, 0, 20), UDim2.new(1, -22, 0.5, -10), 14, Theme.TextMuted, true, Enum.TextXAlignment.Center, Theme.FontMono)
	slashHint.ZIndex = 26

	local searchDropdown = Theme.MakeFrame(topChrome, UDim2.new(0, 290, 0, 0), UDim2.new(0, 824, 0, 56), Theme.SlateVellum, 0)
	searchDropdown.AutomaticSize = Enum.AutomaticSize.Y
	searchDropdown.ZIndex = 55
	searchDropdown.Visible = false
	Theme.Corner(searchDropdown, Theme.RadiusCard)
	Theme.Stroke(searchDropdown, Theme.BorderGold, 1.2)
	local sdLayout = Instance.new("UIListLayout")
	sdLayout.SortOrder = Enum.SortOrder.LayoutOrder
	sdLayout.Parent = searchDropdown

	-- Right Cluster: Tabular Calendar + Smart Clock Button + Settings (306px, generous 12px gaps)
	local rightCluster = Theme.MakeFrame(primaryBar, UDim2.new(0, 306, 1, 0), UDim2.new(1, -306, 0, 0), Theme.ChromeIron, 1)
	local dateLabel = Theme.MakeLabel(rightCluster, "", UDim2.new(0, 98, 0, 20), UDim2.new(0, 0, 0, 2), 14, Theme.TextPrimary, true, Enum.TextXAlignment.Right, Theme.FontMono)
	local statusLabel = Theme.MakeLabel(rightCluster, "", UDim2.new(0, 98, 0, 20), UDim2.new(0, 0, 0, 23), 14, Theme.Gold, false, Enum.TextXAlignment.Right, Theme.FontUI)
	local continueBtn = MedievalKit.ForgedButton(rightCluster, "CONTINUE", UDim2.new(0, 138, 0, 38), UDim2.new(0, 110, 0.5, -19), { Variant = "Primary", TextSize = 14 })
	local cfgBtn = MedievalKit.ForgedButton(rightCluster, "CFG", UDim2.new(0, 46, 0, 38), UDim2.new(1, -46, 0.5, -19), { Variant = "Iron", TextSize = 14 })
	TooltipController.Bind(cfgBtn, "Display Settings", "Adjust UI scale, safe zones, colorblind palette, reduced motion, or open UI Style Gallery.", InputPromptService.GetPrompt("Settings"))

	-- Secondary Bar (Sub-Nav | Top 2-3 Pinned Deadlines | Quick Seals)
	local divider = Theme.MakeFrame(topChrome, UDim2.new(1, 0, 0, 1), UDim2.new(0, 0, 0, 58), Theme.Border, 0.25)
	divider.ZIndex = 16

	local secondaryBar = Theme.MakeFrame(topChrome, UDim2.new(1, 0, 0, 39), UDim2.new(0, 0, 0, 59), Theme.BgInset, 0.35)
	secondaryBar.ZIndex = 16
	Theme.Padding(secondaryBar, 10, 4)

	local subLinksRow = Theme.MakeFrame(secondaryBar, UDim2.new(0.35, 0, 1, 0), nil, Theme.BgInset, 1)
	local slLayout = Instance.new("UIListLayout")
	slLayout.SortOrder = Enum.SortOrder.LayoutOrder
	slLayout.FillDirection = Enum.FillDirection.Horizontal
	slLayout.Padding = UDim.new(0, 6)
	slLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	slLayout.Parent = subLinksRow

	local deadlinesRow = Theme.MakeFrame(secondaryBar, UDim2.new(0.35, 0, 1, 0), UDim2.new(0.35, 0, 0, 0), Theme.BgInset, 1)
	local dlLayout = Instance.new("UIListLayout")
	dlLayout.SortOrder = Enum.SortOrder.LayoutOrder
	dlLayout.FillDirection = Enum.FillDirection.Horizontal
	dlLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	dlLayout.Padding = UDim.new(0, 6)
	dlLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	dlLayout.Parent = deadlinesRow

	local sealsRow = Theme.MakeFrame(secondaryBar, UDim2.new(0.30, 0, 1, 0), UDim2.new(0.70, 0, 0, 0), Theme.BgInset, 1)
	sealsRow.ClipsDescendants = true
	local srLayout = Instance.new("UIListLayout")
	srLayout.SortOrder = Enum.SortOrder.LayoutOrder
	srLayout.FillDirection = Enum.FillDirection.Horizontal
	srLayout.HorizontalAlignment = Enum.HorizontalAlignment.Right
	srLayout.Padding = UDim.new(0, 6)
	srLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	srLayout.Parent = sealsRow

	-- Main Content Canvas (exact same 4px left/right inset as topChrome & chronicleBar)
	local contentBasePos = UDim2.new(0, 4, 0, 105)
	local content = Theme.MakeFrame(chrome, UDim2.new(1, -8, 1, -145), contentBasePos, Theme.DeskObsidian, 1)
	content.ZIndex = 2

	-- ========================================================================
	-- SLIM COLLAPSIBLE CHRONICLE / WORLD FEED FOOTER (Non-Blocking)
	-- ========================================================================
	local chronicleBar = Theme.MakeFrame(chrome, UDim2.new(1, -8, 0, 34), UDim2.new(0, 4, 1, -34), Theme.ChromeIron, 0.02)
	chronicleBar.ZIndex = 24
	Theme.Corner(chronicleBar, Theme.RadiusSharp)
	Theme.Stroke(chronicleBar, Theme.Border, 1)
	Theme.Padding(chronicleBar, 10, 4)

	MedievalKit.RiskChip(chronicleBar, "CHRONICLE", "Slate", UDim2.new(0, 114, 0, 22), UDim2.new(0, 0, 0.5, -11), false)
	local chronicleLatest = Theme.MakeLabel(
		chronicleBar,
		"The guild chronicle awaits your first day's events.",
		UDim2.new(1, -264, 1, 0),
		UDim2.new(0, 124, 0, 0),
		14,
		Theme.TextSecondary,
		false,
		Enum.TextXAlignment.Left,
		Theme.FontBody
	)
	chronicleLatest.TextTruncate = Enum.TextTruncate.AtEnd

	local chronicleToggle = MedievalKit.ForgedButton(chronicleBar, "Feed ▲", UDim2.new(0, 124, 0, 24), UDim2.new(1, -124, 0.5, -12), {
		Variant = "Iron",
		TextSize = 14,
	})

	local chronicleDrawer = Theme.MakeFrame(chrome, UDim2.new(1, -8, 0, 176), UDim2.new(0, 4, 1, -212), Theme.SlateVellum, 0.01)
	chronicleDrawer.ZIndex = 24
	chronicleDrawer.Visible = false
	Theme.Corner(chronicleDrawer, Theme.RadiusFrame)
	Theme.Stroke(chronicleDrawer, Theme.BorderGold, 1.2)
	Theme.Padding(chronicleDrawer, 12, 8)
	Theme.MakeLabel(chronicleDrawer, "WORLD CHRONICLE (NON-BLOCKING FEED)", UDim2.new(1, -140, 0, 22), nil, 14, Theme.GoldBright, true, Enum.TextXAlignment.Left, Theme.FontDisplay)
	local chronicleList = Theme.MakeScrollList(chronicleDrawer, UDim2.new(1, 0, 1, -26), UDim2.new(0, 0, 0, 26), 6)

	local function renderChronicle(state: Types.ClientStateSnapshot)
		local entries = state.Chronicle or {}
		if #entries > 0 then
			local top = entries[1]
			chronicleLatest.Text = string.format("[D%d] %s", top.Day, top.Text)
		else
			chronicleLatest.Text = "No world rumors logged yet. Advance time to fill the Chronicle."
		end
		chronicleToggle.Text = if isChronicleExpanded then string.format("Feed (%d) ▼", #entries) else string.format("Feed (%d) ▲", #entries)
		chronicleDrawer.Visible = isChronicleExpanded

		if isChronicleExpanded then
			Theme.ClearChildren(chronicleList)
			if #entries == 0 then
				Theme.MakeLabel(chronicleList, "No Chronicle entries yet.", UDim2.new(1, 0, 0, 28), nil, 14, Theme.TextMuted, false)
			else
				for i = 1, math.min(20, #entries) do
					local entry = entries[i]
					local row = Theme.MakeFrame(chronicleList, UDim2.new(1, 0, 0, 28), nil, Theme.BgInset, 0.25)
					row.LayoutOrder = i
					Theme.Corner(row, Theme.RadiusSharp)
					local tone: MedievalKit.ChipTone = if entry.Tag == "Calamity" then "Crimson" elseif entry.Tag == "Rival" then "Gold" else "Slate"
					MedievalKit.RiskChip(row, entry.Tag:upper(), tone, UDim2.new(0, 102, 0, 20), UDim2.new(0, 4, 0.5, -10), false)
					Theme.MakeLabel(row, "D" .. tostring(entry.Day), UDim2.new(0, 48, 1, 0), UDim2.new(0, 112, 0, 0), 14, Theme.TextMuted, true, Enum.TextXAlignment.Left, Theme.FontMono)
					local txt = Theme.MakeLabel(row, entry.Text, UDim2.new(1, -170, 1, 0), UDim2.new(0, 162, 0, 0), 14, Theme.TextPrimary, false)
					txt.TextTruncate = Enum.TextTruncate.AtEnd
				end
			end
		end
	end

	chronicleToggle.MouseButton1Click:Connect(function()
		isChronicleExpanded = not isChronicleExpanded
		renderChronicle(StateStore.Get())
	end)

	-- Mount Global Overlays
	NotificationQueue.Mount(safeRoot)
	TooltipController.Mount(gui)
	StateStore.SubscribeToast(function(ok: boolean, msg: string)
		NotificationQueue.Push(ok, msg)
	end)

	local renderCurrent: (state: Types.ClientStateSnapshot, animate: boolean?) -> ()
	local navigate: (tab: string, subTab: string?, extraId: string?) -> ()

	local function openStyleGallery()
		isStyleGalleryOpen = true
		TooltipController.Hide()
		renderCurrent(StateStore.Get(), true)
	end

	local toggleSettings, getSettingsOpen = SettingsModal.Mount(safeRoot, function(open: boolean)
		isSettingsOpen = open
	end, openStyleGallery)
	cfgBtn.MouseButton1Click:Connect(toggleSettings)

	local function isSealPinned(sealId: string): boolean
		for _, s in ipairs(seals) do
			if s.Id == sealId then return true end
		end
		return false
	end

	local function renderSeals()
		Theme.ClearChildren(sealsRow)
		local lbl = Theme.MakeLabel(sealsRow, "SEALS", UDim2.new(0, 48, 0, 22), nil, 14, Theme.TextMuted, true, Enum.TextXAlignment.Right, Theme.FontUI)
		lbl.LayoutOrder = 0
		for idx, seal in ipairs(seals) do
			if idx > 2 then break end
			local chip = MedievalKit.ForgedButton(sealsRow, seal.Label, UDim2.new(0, 0, 0, 26), nil, { Variant = "Iron", TextSize = 14 })
			chip.AutomaticSize = Enum.AutomaticSize.X
			chip.TextTruncate = Enum.TextTruncate.AtEnd
			chip.LayoutOrder = idx
			local sc = Instance.new("UISizeConstraint")
			sc.MaxSize = Vector2.new(118, 26)
			sc.Parent = chip
			local cPad = Instance.new("UIPadding")
			cPad.PaddingLeft = UDim.new(0, 8)
			cPad.PaddingRight = UDim.new(0, 8)
			cPad.Parent = chip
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
		if #seals >= 2 then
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
			continueBtn.Text = "CONTINUE"
			continueBtn.BackgroundColor3 = Theme.BtnGold
			continueBtn.TextColor3 = Theme.InkOnGold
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
		continueBtn.Text = "PAUSE"
		continueBtn.BackgroundColor3 = Theme.BtnNeutral
		continueBtn.TextColor3 = Theme.TextPrimary

		task.spawn(function()
			local steps = 0
			while isClockRunning and steps < 30 and not isLiveModalOpen and not isSettingsOpen do
				local res = StateStore.Dispatch("AdvanceDay", {})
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
			local active = (not isStyleGalleryOpen) and (not def.IsDrawer) and (currentSubTab == def.Id)
			local btn = MedievalKit.RibbonTab(
				subLinksRow,
				def.Label,
				active,
				UDim2.new(0, math.clamp(#def.Label * 7 + 26, 108, 166), 0, 28),
				nil,
				{ TextSize = 14 }
			)
			btn.LayoutOrder = idx
			btn.MouseButton1Click:Connect(function()
				isStyleGalleryOpen = false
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
		local netWk = state.WeeklyPassiveIncome - (state.WeeklyWages + state.WeeklyUpkeep)
		guildLabel.Text = state.GuildName:upper()
		goldValLabel.Text = StatCalculator.FormatNumber(state.Gold)
		deltaLabel.Text = string.format("(%s%s)", if netWk >= 0 then "+" else "", StatCalculator.FormatNumber(netWk))
		deltaLabel.TextColor3 = if netWk >= 0 then sem.Positive else sem.Danger
		rosterMiniLabel.Text = string.format("• %d/%d", #state.Roster, state.Modifiers.RosterCap)

		dateLabel.Text = string.format("Y%d • D%d", state.Year, state.DayOfYear)
		if state.Calamity and state.Calamity.InOffSeason then
			statusLabel.Text = "Off-Season"
			statusLabel.TextColor3 = Theme.GoldBright
		elseif state.HasUrgentInbox then
			statusLabel.Text = "Urgent Writ"
			statusLabel.TextColor3 = sem.Danger
		elseif #state.ActiveExpeditions > 0 then
			statusLabel.Text = tostring(#state.ActiveExpeditions) .. " Delving"
			statusLabel.TextColor3 = sem.Info
		else
			statusLabel.Text = "Ready"
			statusLabel.TextColor3 = sem.Positive
		end

		if isClockRunning then
			continueBtn.Text = "PAUSE"
			continueBtn.BackgroundColor3 = Theme.BtnNeutral
			continueBtn.TextColor3 = Theme.TextPrimary
		elseif state.Calamity and state.Calamity.InOffSeason then
			continueBtn.Text = "OFF-SEASON"
			continueBtn.BackgroundColor3 = Theme.BtnGold
			continueBtn.TextColor3 = Theme.InkOnGold
		elseif state.HasUrgentInbox then
			continueBtn.Text = "URGENT WRIT"
			continueBtn.BackgroundColor3 = Theme.WaxCrimson
			continueBtn.TextColor3 = Theme.TextPrimary
		else
			continueBtn.Text = "CONTINUE"
			continueBtn.BackgroundColor3 = Theme.BtnGold
			continueBtn.TextColor3 = Theme.InkOnGold
		end

		for _, id in ipairs(TAB_ORDER) do
			local w = tabWidgets[id]
			if w then
				local active = (not isStyleGalleryOpen) and (currentTab == id)
				w.Button.BackgroundColor3 = if active then Theme.SlateVellum else Theme.BgInset
				w.Button.TextColor3 = if active then Theme.GoldBright else Theme.TextSecondary
				local stroke = w.Button:FindFirstChildOfClass("UIStroke")
				if stroke then
					stroke.Color = if active then Theme.BorderGold else Color3.fromRGB(0, 0, 0)
					stroke.Transparency = if active then 0 else 1
				end
				local bar = w.Button:FindFirstChild("ActiveBar")
				if bar and bar:IsA("Frame") then
					bar.BackgroundTransparency = if active then 0 else 1
				end
				if id == "Portal" and w.Badge and w.BadgeLbl then
					local count = state.UnreadInboxCount
					w.Badge.Visible = count > 0
					w.BadgeLbl.Text = tostring(count)
				end
			end
		end

		renderSubNav()

		-- Pinned Horizon Deadlines (strictly top 2-3 nearest)
		Theme.ClearChildren(deadlinesRow)
		local pList = state.PinnedDeadlines or {}
		for idx = 1, math.min(3, #pList) do
			local dl = pList[idx]
			local tone: MedievalKit.ChipTone = if dl.Kind == "Calamity" or dl.Kind == "Wage" then "Crimson"
				elseif dl.Kind == "Vanguard" then "Gold"
				else "Slate"
			local short = string.format("%s %dd", dl.Kind, dl.DaysLeft)
			local chip = MedievalKit.RiskChip(deadlinesRow, short, tone, UDim2.new(0, math.clamp(#short * 7 + 28, 92, 134), 0, 26), nil, false)
			chip.LayoutOrder = idx
			local hit = Instance.new("TextButton")
			hit.Size = UDim2.new(1, 0, 1, 0)
			hit.BackgroundTransparency = 1
			hit.Text = ""
			hit.Parent = chip
			hit.MouseButton1Click:Connect(function()
				isStyleGalleryOpen = false
				navigate("WarLedger", "Calendar", nil)
			end)
		end

		renderSeals()
		renderChronicle(state)

		if isStyleGalleryOpen then
			StyleGalleryView.Render(content, function()
				isStyleGalleryOpen = false
				renderCurrent(StateStore.Get(), true)
			end)
			if animate then
				content.Position = contentBasePos
				Theme.AnimateEnter(content)
			end
			return
		end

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
		isStyleGalleryOpen = false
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

	externalNavigate = navigate
	externalOpenGallery = openStyleGallery

	-- Create 6 Primary Ribbon Tabs
	for idx, id in ipairs(TAB_ORDER) do
		local w = if id == "Portal" then 88 elseif id == "Party" then 66 elseif id == "Expeditions" then 98 elseif id == "Recruitment" then 104 elseif id == "Guildhall" then 84 else 98
		local btn = MedievalKit.RibbonTab(tabBar, TAB_LABELS[id] or id, currentTab == id, UDim2.new(0, w, 0, 30), nil, {
			TextSize = 14,
			UseWaxCount = id == "Portal",
			Count = if id == "Portal" then initialState.UnreadInboxCount else nil,
		})
		btn.LayoutOrder = idx
		local badge: Frame? = nil
		local badgeLbl: TextLabel? = nil
		if id == "Portal" then
			local found = btn:FindFirstChild("TabCountBadge")
			if found and found:IsA("Frame") then
				badge = found
				badgeLbl = found:FindFirstChildOfClass("TextLabel")
			end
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
		if string.find("ui style gallery showcase kit", q, 1, true) then
			table.insert(results, { Label = "UI Style Gallery", Kind = "Test", Run = function() openStyleGallery() end })
		end

		if #results == 0 then
			Theme.MakeLabel(searchDropdown, "No matching entries.", UDim2.new(1, -16, 0, 30), UDim2.new(0, 8, 0, 0), 14, Theme.TextMuted, false)
		else
			for i = 1, math.min(6, #results) do
				local item = results[i]
				local row = MedievalKit.ForgedButton(searchDropdown, "", UDim2.new(1, 0, 0, 34), nil, { Variant = "Iron" })
				row.LayoutOrder = i
				Theme.MakeLabel(row, item.Label, UDim2.new(1, -92, 1, 0), UDim2.new(0, 10, 0, 0), 14, Theme.TextPrimary, false)
				Theme.MakeLabel(row, item.Kind:upper(), UDim2.new(0, 78, 1, 0), UDim2.new(1, -84, 0, 0), 14, Theme.Gold, true, Enum.TextXAlignment.Right, Theme.FontMono)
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
			if isStyleGalleryOpen then
				isStyleGalleryOpen = false
				renderCurrent(StateStore.Get(), true)
			elseif TomeDrawer.IsOpen() then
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

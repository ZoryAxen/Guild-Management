--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Types = require(ReplicatedStorage.Shared.Types)
local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local ClassesConfig = require(ReplicatedStorage.Shared.Config.ClassesConfig)
local DungeonsConfig = require(ReplicatedStorage.Shared.Config.DungeonsConfig)
local FacilitiesConfig = require(ReplicatedStorage.Shared.Config.FacilitiesConfig)
local StatCalculator = require(ReplicatedStorage.Shared.Util.StatCalculator)

local StateStore = require(script.Parent.Parent.Parent.Controllers.StateStore)
local Theme = require(script.Parent.Parent.Theme)

export type PortalHooks = {
	OnNavigate: (tab: string, subTab: string?, extraId: string?) -> (),
	OpenAdventurer: (advId: string) -> (),
	OpenMissive: (eventId: string) -> (),
	OpenDungeon: (dungeonId: string) -> (),
	OpenCodex: () -> (),
	AdvanceDay: () -> (),
}

type TileAMode = "readiness" | "medical" | "scouting"
type TileBMode = "standings" | "treasury" | "estate"

local PortalView = {}

local tileAMode: TileAMode = "readiness"
local tileBMode: TileBMode = "standings"

local function condColor(c: number, sem: any): Color3
	if c >= 85 then return sem.Positive end
	if c >= 60 then return Theme.Gold end
	return sem.Danger
end

local function pickHeroDungeon(state: Types.ClientStateSnapshot): (any, number, number)
	local readyOvrs: { number } = {}
	local condSum = 0
	local readyCount = 0
	for _, adv in ipairs(state.Roster) do
		if not adv.IsDead and not adv.Injury and not adv.AssignedExpeditionId then
			table.insert(readyOvrs, adv.ExactOverall or 50)
			condSum += adv.Condition
			readyCount += 1
		end
	end
	table.sort(readyOvrs, function(a, b) return a > b end)
	local topN = math.min(4, #readyOvrs)
	local avgOvr = 45
	if topN > 0 then
		local sum = 0
		for i = 1, topN do sum += readyOvrs[i] end
		avgOvr = math.floor(sum / topN + 0.5)
	end
	local avgCond = if readyCount > 0 then math.floor(condSum / readyCount + 0.5) else 0

	-- Prefer active expedition's dungeon if any
	if #state.ActiveExpeditions > 0 then
		local dId = state.ActiveExpeditions[1].DungeonId
		for _, d in ipairs(DungeonsConfig.List) do
			if d.Id == dId then
				return d, avgOvr, avgCond
			end
		end
	end

	-- Otherwise pick the closest appropriate dungeon to guild's top-4 avg OVR
	local best = DungeonsConfig.List[1]
	local bestDiff = math.huge
	for _, d in ipairs(DungeonsConfig.List) do
		local diff = math.abs(d.RecommendedOvr - avgOvr)
		if d.Tier <= state.GuildTier + 1 and diff < bestDiff then
			best = d
			bestDiff = diff
		end
	end
	return best, avgOvr, avgCond
end

function PortalView.Render(container: Frame, state: Types.ClientStateSnapshot, hooks: PortalHooks)
	Theme.ClearChildren(container)
	local sem = Theme.GetSemantic()

	local scroll = Theme.MakeScrollList(container, UDim2.new(1, 0, 1, 0), nil, 12)

	local heroDungeon, avgOvr, avgCond = pickHeroDungeon(state)
	local clearOdds = math.clamp(math.floor(58 + (avgOvr - heroDungeon.RecommendedOvr) * 2.4 + 0.5), 24, 95)

	-- ========================================================================
	-- 0. COUNCIL WRITS STRIP (Situation Alert Bar)
	-- ========================================================================
	local strip = Theme.MakeFrame(scroll, UDim2.new(1, 0, 0, 48), nil, Theme.BgCard, 0.04)
	strip.LayoutOrder = 1
	Theme.Corner(strip, 6)
	Theme.Stroke(strip, Theme.Border, 1)
	Theme.Padding(strip, 12, 8)

	Theme.MakeLabel(strip, "COUNCIL WRITS:", UDim2.new(0, 126, 1, 0), nil, 14, Theme.Gold, true, Enum.TextXAlignment.Left, Theme.FontDisplay)

	local chipX = 132
	local urgentCount = 0
	local firstUrgentId: string? = nil
	for _, ev in ipairs(state.Inbox) do
		if ev.RequiresResponse and not ev.Resolved then
			urgentCount += 1
			if not firstUrgentId then firstUrgentId = ev.Id end
		end
	end
	if urgentCount > 0 and firstUrgentId then
		local uBtn = Theme.MakeButton(strip, string.format("%d Urgent Writ(s)", urgentCount), UDim2.new(0, 152, 0, 30), UDim2.new(0, chipX, 0.5, -15), Theme.BtnGold, 13)
		uBtn.MouseButton1Click:Connect(function() hooks.OpenMissive(firstUrgentId :: string) end)
		chipX += 160
	end

	local woundedAdv: Types.ScoutedAdventurerView? = nil
	for _, adv in ipairs(state.Roster) do
		if adv.Injury and not adv.IsDead then
			woundedAdv = adv
			break
		end
	end
	if woundedAdv then
		local wBtn = Theme.MakeButton(strip, string.format("Wounded: %s (%dd)", string.split(woundedAdv.Name, " ")[1], woundedAdv.Injury.DaysRemaining), UDim2.new(0, 196, 0, 30), UDim2.new(0, chipX, 0.5, -15), sem.BtnDanger, 13)
		wBtn.MouseButton1Click:Connect(function() hooks.OpenAdventurer(woundedAdv.Id) end)
		chipX += 204
	end

	local rBtn = Theme.MakeButton(strip, string.format("Delve Readiness: %d%%", clearOdds), UDim2.new(0, 184, 0, 30), UDim2.new(0, chipX, 0.5, -15), sem.BtnBlue, 13)
	rBtn.MouseButton1Click:Connect(function() hooks.OnNavigate("Expeditions", "Prep", heroDungeon.Id) end)

	local codexBtn = Theme.MakeButton(strip, "GuildPedia Tome", UDim2.new(0, 146, 0, 30), UDim2.new(1, -146, 0.5, -15), Theme.BtnNeutral, 13)
	codexBtn.MouseButton1Click:Connect(function() hooks.OpenCodex() end)

	-- ========================================================================
	-- 1. ROW 1: HERO EXPEDITION MANDATE (58%) + GUILDHALL MISSIVES (42%)
	-- ========================================================================
	local row1 = Theme.MakeFrame(scroll, UDim2.new(1, 0, 0, 238), nil, Theme.BgVoid, 1)
	row1.LayoutOrder = 2

	local _, heroHead, heroBody = Theme.MakeStoneTile(row1, "UPCOMING EXPEDITION MANDATE", UDim2.new(0.58, -6, 1, 0), UDim2.new(0, 0, 0, 0), true)
	local formBtn = Theme.MakeButton(heroHead, "Formation", UDim2.new(0, 88, 1, 0), UDim2.new(1, -206, 0, 0), Theme.BtnNeutral, 13)
	formBtn.MouseButton1Click:Connect(function() hooks.OnNavigate("Expeditions", "Prep", heroDungeon.Id) end)
	local dosBtn = Theme.MakeButton(heroHead, "Scout Dossier", UDim2.new(0, 112, 1, 0), UDim2.new(1, -112, 0, 0), sem.BtnGold, 13)
	dosBtn.MouseButton1Click:Connect(function() hooks.OpenDungeon(heroDungeon.Id) end)

	-- Rune Tags
	Theme.MakeRuneTag(heroBody, "Tier " .. tostring(heroDungeon.Tier), Theme.Ember, UDim2.new(0, 68, 0, 22), UDim2.new(0, 0, 0, 0))
	local dmgType = (heroDungeon.Scouting and heroDungeon.Scouting.PrimaryDamage) or "Mixed"
	Theme.MakeRuneTag(heroBody, dmgType, Theme.Frost, UDim2.new(0, 96, 0, 22), UDim2.new(0, 74, 0, 0))
	Theme.MakeRuneTag(heroBody, "Bounty: " .. StatCalculator.FormatGold(heroDungeon.BaseGoldReward), Theme.GoldBright, UDim2.new(0, 132, 0, 22), UDim2.new(0, 176, 0, 0))

	Theme.MakeLabel(heroBody, heroDungeon.Name, UDim2.new(1, -112, 0, 28), UDim2.new(0, 0, 0, 30), 20, Theme.TextPrimary, true, Enum.TextXAlignment.Left, Theme.FontDisplay)
	local heroSummary = (heroDungeon.Scouting and heroDungeon.Scouting.Summary) or heroDungeon.Description
	local sumLbl = Theme.MakeLabel(heroBody, heroSummary, UDim2.new(1, -116, 0, 56), UDim2.new(0, 0, 0, 60), 14, Theme.TextSecondary, false)
	sumLbl.TextWrapped = true
	sumLbl.TextTruncate = Enum.TextTruncate.AtEnd

	-- Procedural Astrolabe Readiness Ring
	Theme.MakeAstrolabeRing(heroBody, clearOdds, "Clear Odds", 92, UDim2.new(1, -96, 0, 12))

	-- KPI Strip at bottom of hero card
	local kpiRow = Theme.MakeFrame(heroBody, UDim2.new(1, 0, 0, 52), UDim2.new(0, 0, 1, -52), Theme.BgVoid, 1)
	local kpis = {
		{ "Vanguard Vitality", tostring(avgCond) .. "% Avg", condColor(avgCond, sem) },
		{ "Squads Deployed", string.format("%d / %d", #state.ActiveExpeditions, state.Modifiers.MaxConcurrentSquads), Theme.TextPrimary },
		{ "Rec. vs Party OVR", string.format("%d vs %d", heroDungeon.RecommendedOvr, avgOvr), if avgOvr >= heroDungeon.RecommendedOvr then Theme.GoldBright else Theme.AccentRed },
	}
	for i, kp in ipairs(kpis) do
		local box = Theme.MakeFrame(kpiRow, UDim2.new(0.325, -4, 1, 0), UDim2.new((i - 1) * 0.3375, 0, 0, 0), Theme.BgInset, 0)
		Theme.Corner(box, 5)
		Theme.Stroke(box, Theme.Border, 1)
		Theme.Padding(box, 8, 5)
		Theme.MakeLabel(box, kp[1], UDim2.new(1, 0, 0, 16), nil, 12, Theme.TextMuted, false)
		Theme.MakeLabel(box, kp[2], UDim2.new(1, 0, 0, 22), UDim2.new(0, 0, 0, 18), 15, kp[3], true, Enum.TextXAlignment.Left, Theme.FontMono)
	end

	-- Right: Guildhall Missives Feed
	local _, misHead, misBody = Theme.MakeStoneTile(row1, "GUILDHALL MISSIVES", UDim2.new(0.42, -6, 1, 0), UDim2.new(0.58, 6, 0, 0), false)
	local fullInboxBtn = Theme.MakeButton(misHead, "Full Inbox", UDim2.new(0, 92, 1, 0), UDim2.new(1, -92, 0, 0), Theme.BtnNeutral, 13)
	fullInboxBtn.MouseButton1Click:Connect(function() hooks.OnNavigate("Portal", "Inbox", nil) end)

	local misList = Theme.MakeScrollList(misBody, UDim2.new(1, 0, 1, 0), nil, 8)
	local shown = 0
	for _, ev in ipairs(state.Inbox) do
		if shown >= 4 then break end
		shown += 1
		local card = Theme.MakeFrame(misList, UDim2.new(1, 0, 0, if ev.RequiresResponse and not ev.Resolved then 86 else 64), nil, Theme.BgInset, 0)
		card.LayoutOrder = shown
		Theme.Corner(card, 5)
		Theme.Stroke(card, if ev.RequiresResponse and not ev.Resolved then Theme.BorderGold else Theme.Border, 1)
		if not ev.Read or (ev.RequiresResponse and not ev.Resolved) then
			local bar = Theme.MakeFrame(card, UDim2.new(0, 3, 1, -8), UDim2.new(0, 0, 0, 4), if ev.RequiresResponse and not ev.Resolved then Theme.Ember else Theme.Gold, 0)
			Theme.Corner(bar, 2)
		end

		local clickArea = Instance.new("TextButton")
		clickArea.Size = UDim2.new(1, 0, 1, 0)
		clickArea.BackgroundTransparency = 1
		clickArea.Text = ""
		clickArea.Parent = card
		clickArea.MouseButton1Click:Connect(function() hooks.OpenMissive(ev.Id) end)

		Theme.MakeLabel(card, string.format("%s  •  %s", ev.Category:upper(), StatCalculator.FormatDate(ev.Day)), UDim2.new(1, -20, 0, 16), UDim2.new(0, 10, 0, 5), 11, Theme.Gold, true)
		Theme.MakeLabel(card, ev.Title, UDim2.new(1, -20, 0, 20), UDim2.new(0, 10, 0, 22), 14, Theme.TextPrimary, true)
		if ev.RequiresResponse and not ev.Resolved and ev.Choices and #ev.Choices > 0 then
			for ci = 1, math.min(2, #ev.Choices) do
				local ch = ev.Choices[ci]
				local cb = Theme.MakeButton(card, ch.Label, UDim2.new(0.47, -6, 0, 28), UDim2.new((ci - 1) * 0.49, 10, 1, -34), if ci == 1 then sem.BtnGold else Theme.BtnNeutral, 12)
				cb.ZIndex = card.ZIndex + 3
				cb.MouseButton1Click:Connect(function()
					StateStore.Dispatch("ResolveInbox", { EventId = ev.Id, ChoiceId = ch.Id })
				end)
			end
		else
			local preview = string.gsub(ev.Body, "\n", " ")
			local pLbl = Theme.MakeLabel(card, preview, UDim2.new(1, -20, 0, 18), UDim2.new(0, 10, 0, 42), 12, Theme.TextMuted, false)
			pLbl.TextTruncate = Enum.TextTruncate.AtEnd
		end
	end

	-- ========================================================================
	-- 2. ROW 2: SWAPPABLE TILES A & B
	-- ========================================================================
	local row2 = Theme.MakeFrame(scroll, UDim2.new(1, 0, 0, 278), nil, Theme.BgVoid, 1)
	row2.LayoutOrder = 3

	-- Tile A
	local tileATitle = if tileAMode == "readiness" then "PARTY READINESS"
		elseif tileAMode == "medical" then "INFIRMARY & CONDITION"
		else "ACTIVE SCOUT TARGETS"
	local _, tAHead, tABody = Theme.MakeStoneTile(row2, tileATitle, UDim2.new(0.50, -6, 1, 0), UDim2.new(0, 0, 0, 0), false)
	local swapA = Theme.MakeButton(tAHead, "Swap View ›", UDim2.new(0, 108, 1, 0), UDim2.new(1, -108, 0, 0), Theme.BtnNeutral, 13)
	swapA.MouseButton1Click:Connect(function()
		tileAMode = if tileAMode == "readiness" then "medical" elseif tileAMode == "medical" then "scouting" else "readiness"
		PortalView.Render(container, StateStore.Get(), hooks)
	end)

	local tAList = Theme.MakeScrollList(tABody, UDim2.new(1, 0, 1, 0), nil, 6)
	if tileAMode == "readiness" or tileAMode == "medical" then
		local rows = {}
		for _, a in ipairs(state.Roster) do
			if not a.IsDead then table.insert(rows, a) end
		end
		if tileAMode == "medical" then
			table.sort(rows, function(a, b) return a.Condition < b.Condition end)
		end
		for i = 1, math.min(5, #rows) do
			local adv = rows[i]
			local r = Theme.MakeButton(tAList, "", UDim2.new(1, 0, 0, 40), nil, Theme.BgInset, 14)
			r.LayoutOrder = i
			local cDef = ClassesConfig[adv.ClassId]
			Theme.MakeClassCrest(r, adv.ClassId, cDef and cDef.AccentColor or Theme.Gold, 28, UDim2.new(0, 8, 0.5, -14))
			Theme.MakeLabel(r, adv.Name, UDim2.new(0.42, -38, 1, 0), UDim2.new(0, 44, 0, 0), 14, Theme.TextPrimary, true)
			Theme.MakeLabel(r, adv.ClassId, UDim2.new(0.18, 0, 1, 0), UDim2.new(0.44, 0, 0, 0), 13, Theme.TextMuted, false)
			Theme.MakeLabel(r, tostring(adv.Condition) .. "%", UDim2.new(0.14, 0, 1, 0), UDim2.new(0.62, 0, 0, 0), 13, condColor(adv.Condition, sem), true, Enum.TextXAlignment.Right, Theme.FontMono)
			local stText = if adv.Injury then ("INJ " .. tostring(adv.Injury.DaysRemaining) .. "d") elseif adv.AssignedExpeditionId then "DELVE" else "READY"
			local stCol = if adv.Injury then sem.Danger elseif adv.AssignedExpeditionId then sem.Info else sem.Positive
			Theme.MakeRuneTag(r, stText, stCol, UDim2.new(0, 68, 0, 22), UDim2.new(1, -76, 0.5, -11))
			r.MouseButton1Click:Connect(function() hooks.OpenAdventurer(adv.Id) end)
		end
	else
		for i = 1, math.min(4, #state.MarketListings) do
			local m = state.MarketListings[i]
			local r = Theme.MakeFrame(tAList, UDim2.new(1, 0, 0, 46), nil, Theme.BgInset, 0)
			r.LayoutOrder = i
			Theme.Corner(r, 5)
			Theme.Stroke(r, Theme.Border, 1)
			Theme.Padding(r, 8, 4)
			local ovrStr = if m.View.ExactOverall then tostring(m.View.ExactOverall)
				elseif m.View.OverallRange then string.format("%d–%d", m.View.OverallRange.Min, m.View.OverallRange.Max)
				else "?"
			Theme.MakeLabel(r, string.format("%s (%s) • OVR %s", m.View.Name, m.View.ClassId, ovrStr), UDim2.new(1, -158, 1, 0), nil, 14, Theme.TextPrimary, true)
			Theme.MakeLabel(r, string.format("%d%%", math.floor(m.View.Clarity * 100 + 0.5)), UDim2.new(0, 46, 1, 0), UDim2.new(1, -144, 0, 0), 14, Theme.ArcaneBright, true, Enum.TextXAlignment.Right, Theme.FontMono)
			local sBtn = Theme.MakeButton(
				r,
				if m.IsScouting then "Scouting" elseif m.ScoutProgress >= 1 then "Done" else "Scout",
				UDim2.new(0, 86, 0, 30),
				UDim2.new(1, -86, 0.5, -15),
				if m.ScoutProgress >= 1 or m.IsScouting then Theme.BtnNeutral else sem.BtnBlue,
				13,
				m.IsScouting or m.ScoutProgress >= 1
			)
			if not m.IsScouting and m.ScoutProgress < 1 then
				sBtn.MouseButton1Click:Connect(function()
					StateStore.Dispatch("ScoutTarget", { ListingId = m.Id })
				end)
			end
		end
	end

	-- Tile B
	local tileBTitle = if tileBMode == "standings" then "GUILD STANDINGS"
		elseif tileBMode == "treasury" then "VAULT & STIPENDS"
		else "GUILD ESTATE"
	local _, tBHead, tBBody = Theme.MakeStoneTile(row2, tileBTitle, UDim2.new(0.50, -6, 1, 0), UDim2.new(0.50, 6, 0, 0), false)
	local swapB = Theme.MakeButton(tBHead, "Swap View ›", UDim2.new(0, 108, 1, 0), UDim2.new(1, -108, 0, 0), Theme.BtnNeutral, 13)
	swapB.MouseButton1Click:Connect(function()
		tileBMode = if tileBMode == "standings" then "treasury" elseif tileBMode == "treasury" then "estate" else "standings"
		PortalView.Render(container, StateStore.Get(), hooks)
	end)

	local tBList = Theme.MakeScrollList(tBBody, UDim2.new(1, 0, 1, 0), nil, 6)
	if tileBMode == "standings" then
		local rivals = state.RivalGuilds or {}
		local playerRow = {
			GuildName = state.GuildName,
			GuildTier = state.GuildTier,
			Prestige = state.Prestige,
			IsPlayer = true,
		}
		local board: { any } = { playerRow }
		for i = 1, math.min(4, #rivals) do
			table.insert(board, {
				GuildName = rivals[i].Name,
				GuildTier = rivals[i].Tier,
				Prestige = rivals[i].Prestige,
				IsPlayer = false,
			})
		end
		table.sort(board, function(a, b) return a.Prestige > b.Prestige end)
		for rank, row in ipairs(board) do
			local f = Theme.MakeFrame(tBList, UDim2.new(1, 0, 0, 38), nil, if row.IsPlayer then Theme.BgParchment else Theme.BgInset, 0)
			f.LayoutOrder = rank
			Theme.Corner(f, 5)
			Theme.Stroke(f, if row.IsPlayer then Theme.BorderGold else Theme.Border, 1)
			Theme.Padding(f, 10, 4)
			Theme.MakeLabel(f, "#" .. tostring(rank), UDim2.new(0, 32, 1, 0), nil, 14, Theme.Gold, true, Enum.TextXAlignment.Left, Theme.FontMono)
			Theme.MakeLabel(f, row.GuildName, UDim2.new(1, -160, 1, 0), UDim2.new(0, 36, 0, 0), 14, if row.IsPlayer then Theme.GoldBright else Theme.TextPrimary, row.IsPlayer)
			Theme.MakeLabel(f, "T" .. tostring(row.GuildTier), UDim2.new(0, 42, 1, 0), UDim2.new(1, -118, 0, 0), 13, Theme.TextMuted, false, Enum.TextXAlignment.Center, Theme.FontMono)
			Theme.MakeLabel(f, tostring(row.Prestige) .. " P", UDim2.new(0, 74, 1, 0), UDim2.new(1, -74, 0, 0), 14, Theme.ArcaneBright, true, Enum.TextXAlignment.Right, Theme.FontMono)
		end
	elseif tileBMode == "treasury" then
		local grid = Theme.MakeFrame(tBList, UDim2.new(1, 0, 0, 196), nil, Theme.BgVoid, 1)
		local netWk = state.WeeklyPassiveIncome - (state.WeeklyWages + state.WeeklyUpkeep)
		local boxes = {
			{ "Vault Gold", StatCalculator.FormatGold(state.Gold), Theme.GoldBright },
			{ "Weekly Net", (if netWk >= 0 then "+" else "") .. StatCalculator.FormatGold(netWk), if netWk >= 0 then sem.Positive else sem.Danger },
			{ "Weekly Wages", "-" .. StatCalculator.FormatGold(state.WeeklyWages), Theme.AccentRed },
			{ "Facility Upkeep", "-" .. StatCalculator.FormatGold(state.WeeklyUpkeep), Theme.AccentRed },
			{ "Passive Income", "+" .. StatCalculator.FormatGold(state.WeeklyPassiveIncome), sem.Positive },
			{ "Last Week Net", StatCalculator.FormatGold(state.WeeklyLastIncome - state.WeeklyLastExpense), Theme.TextPrimary },
		}
		for i, bx in ipairs(boxes) do
			local col = (i - 1) % 2
			local row = math.floor((i - 1) / 2)
			local cell = Theme.MakeFrame(grid, UDim2.new(0.49, -2, 0, 58), UDim2.new(col * 0.51, 0, 0, row * 66), Theme.BgInset, 0)
			Theme.Corner(cell, 5)
			Theme.Stroke(cell, Theme.Border, 1)
			Theme.Padding(cell, 10, 6)
			Theme.MakeLabel(cell, bx[1], UDim2.new(1, 0, 0, 18), nil, 13, Theme.TextMuted, false)
			Theme.MakeLabel(cell, bx[2], UDim2.new(1, 0, 0, 24), UDim2.new(0, 0, 0, 20), 16, bx[3], true, Enum.TextXAlignment.Left, Theme.FontMono)
		end
	else
		for i, fid in ipairs(FacilitiesConfig.Order) do
			local def = FacilitiesConfig.Defs[fid]
			local fac = state.Facilities[fid]
			local btn = Theme.MakeButton(tBList, "", UDim2.new(1, 0, 0, 38), nil, Theme.BgInset, 14)
			btn.LayoutOrder = i
			Theme.MakeLabel(btn, def.Name, UDim2.new(0.55, 0, 1, 0), UDim2.new(0, 10, 0, 0), 14, Theme.TextPrimary, true)
			Theme.MakeSegmentedPips(btn, fac.Level, def.MaxLevel, Theme.Gold, UDim2.new(0.55, 0, 0.5, -7), 12)
			Theme.MakeLabel(btn, if fac.Staff then "Staffed" else "Open", UDim2.new(0, 64, 1, 0), UDim2.new(1, -72, 0, 0), 12, if fac.Staff then sem.Positive else Theme.TextMuted, false, Enum.TextXAlignment.Right)
			btn.MouseButton1Click:Connect(function() hooks.OnNavigate("Guildhall", "Estate", nil) end)
		end
	end

	-- ========================================================================
	-- 3. ROW 3: SEVEN-DAY GUILD SCHEDULE (Real Years & Days data)
	-- ========================================================================
	local calTile, calHead, calBody = Theme.MakeStoneTile(scroll, "SEVEN-DAY GUILD SCHEDULE", UDim2.new(1, 0, 0, 124), nil, false)
	calTile.LayoutOrder = 4
	local advBtn = Theme.MakeButton(calHead, "Continue ›", UDim2.new(0, 124, 1, 0), UDim2.new(1, -124, 0, 0), Theme.BtnEmber, 13)
	advBtn.MouseButton1Click:Connect(function() hooks.AdvanceDay() end)

	for offset = 0, 6 do
		local dayNum = state.CurrentDay + offset
		local year, dayOfYear = StatCalculator.GetYearAndDay(dayNum)
		local isToday = (offset == 0)
		local isLedgerDay = ((dayNum % GameConfig.DAYS_PER_WEEK) == 0)
		local evText = "Training & Scouting"
		local borderCol = Theme.Border

		for _, exp in ipairs(state.ActiveExpeditions) do
			if exp.Tactics.Mode == "Auto" and (exp.StartedDay + exp.TotalDays) == dayNum then
				evText = "Return: " .. exp.DungeonName
				borderCol = Theme.ArcaneBright
			end
		end
		for _, adv in ipairs(state.Roster) do
			if adv.Injury and (state.CurrentDay + adv.Injury.DaysRemaining) == dayNum then
				evText = "Healed: " .. string.split(adv.Name, " ")[1]
				borderCol = sem.Positive
			end
		end
		if isLedgerDay then
			evText = "Weekly Ledger & Wages"
			borderCol = Theme.BorderGold
		end
		if isToday then
			borderCol = Theme.Ember
		end

		local cardW = 1 / 7
		local dayCard = Theme.MakeFrame(calBody, UDim2.new(cardW, -6, 1, 0), UDim2.new(offset * cardW, 0, 0, 0), Theme.BgInset, 0)
		Theme.Corner(dayCard, 5)
		Theme.Stroke(dayCard, borderCol, if isToday or isLedgerDay then 1.5 else 1)
		Theme.Padding(dayCard, 8, 6)
		Theme.MakeLabel(
			dayCard,
			string.format("Y%d D%d%s", year, dayOfYear, if isToday then " (Now)" else ""),
			UDim2.new(1, 0, 0, 16),
			nil,
			12,
			if isToday then Theme.Ember elseif isLedgerDay then Theme.Gold else Theme.TextMuted,
			true,
			Enum.TextXAlignment.Left,
			Theme.FontMono
		)
		local evLbl = Theme.MakeLabel(dayCard, evText, UDim2.new(1, 0, 1, -20), UDim2.new(0, 0, 0, 18), 12, Theme.TextPrimary, false)
		evLbl.TextWrapped = true
	end
end

return PortalView

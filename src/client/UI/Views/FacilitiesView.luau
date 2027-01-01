--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Types = require(ReplicatedStorage.Shared.Types)
local FacilitiesConfig = require(ReplicatedStorage.Shared.Config.FacilitiesConfig)
local StatCalculator = require(ReplicatedStorage.Shared.Util.StatCalculator)

local StateStore = require(script.Parent.Parent.Parent.Controllers.StateStore)
local Theme = require(script.Parent.Parent.Theme)
local TooltipController = require(script.Parent.Parent.Components.TooltipController)

local FacilitiesView = {}

function FacilitiesView.Render(container: Frame, state: Types.ClientStateSnapshot, subTab: string?)
	Theme.ClearChildren(container)
	local sem = Theme.GetSemantic()

	if subTab == "Ledger" then
		local _, headRight, body = Theme.MakeStoneTile(container, "TREASURY & WEEKLY LEDGER", UDim2.new(1, 0, 1, 0), nil, true)
		Theme.MakeLabel(headRight, "Balance: " .. StatCalculator.FormatGold(state.Gold), UDim2.new(1, 0, 1, 0), nil, 14, Theme.GoldBright, true, Enum.TextXAlignment.Right, Theme.FontMono)
		local netWk = state.WeeklyPassiveIncome - (state.WeeklyWages + state.WeeklyUpkeep)
		local kpiStrip = Theme.MakeFrame(body, UDim2.new(1, 0, 0, 68), nil, Theme.BgVoid, 1)
		local items = {
			{ "Vault Gold", StatCalculator.FormatGold(state.Gold), Theme.GoldBright },
			{ "Weekly Wages", "-" .. StatCalculator.FormatGold(state.WeeklyWages), Theme.AccentRed },
			{ "Facility Upkeep", "-" .. StatCalculator.FormatGold(state.WeeklyUpkeep), Theme.AccentRed },
			{ "Passive Income", "+" .. StatCalculator.FormatGold(state.WeeklyPassiveIncome), sem.Positive },
			{ "Projected Net/wk", (if netWk >= 0 then "+" else "") .. StatCalculator.FormatGold(netWk), if netWk >= 0 then sem.Positive else sem.Danger },
		}
		for i, kp in ipairs(items) do
			local cell = Theme.MakeFrame(kpiStrip, UDim2.new(0.194, -2, 1, 0), UDim2.new((i - 1) * 0.2015, 0, 0, 0), Theme.BgInset, 0)
			Theme.Corner(cell, 5)
			Theme.Stroke(cell, Theme.Border, 1)
			Theme.Padding(cell, 10, 8)
			Theme.MakeLabel(cell, kp[1], UDim2.new(1, 0, 0, 18), nil, 12, Theme.TextMuted, false)
			Theme.MakeLabel(cell, kp[2], UDim2.new(1, 0, 0, 26), UDim2.new(0, 0, 0, 22), 16, kp[3], true, Enum.TextXAlignment.Left, Theme.FontMono)
		end

		-- Emergency Guild Loan / Bailout Card (Anti-Softlock)
		local loanCard = Theme.MakeFrame(body, UDim2.new(1, 0, 0, 62), UDim2.new(0, 0, 0, 76), Color3.fromRGB(32, 24, 18), 0)
		Theme.Corner(loanCard, 6)
		Theme.Stroke(loanCard, if state.GuildLoan or state.CanTakeLoan then sem.Warning else Theme.Border, 1)
		Theme.Padding(loanCard, 12, 8)
		if state.GuildLoan then
			Theme.MakeLabel(loanCard, string.format("ACTIVE CHARTER BAILOUT: %s remaining (20%% interest, 25%% auto-repaid from income)", StatCalculator.FormatGold(state.GuildLoan.RemainingOwed)), UDim2.new(0.72, 0, 1, 0), nil, 14, sem.Warning, true)
			local payAmt = math.min(state.Gold, state.GuildLoan.RemainingOwed)
			local repBtn = Theme.MakeButton(loanCard, "Repay " .. StatCalculator.FormatGold(payAmt), UDim2.new(0, 190, 0, 36), UDim2.new(1, -192, 0.5, -18), sem.BtnPositive, 14, payAmt <= 0)
			if payAmt > 0 then
				repBtn.MouseButton1Click:Connect(function()
					StateStore.Dispatch("RepayLoan", { Amount = payAmt })
				end)
			end
		elseif state.CanTakeLoan then
			Theme.MakeLabel(loanCard, string.format("TREASURY LOW — Emergency Bailout available up to %s (20%% interest, -15 Prestige)", StatCalculator.FormatGold(state.LoanMaxAvailable)), UDim2.new(0.72, 0, 1, 0), nil, 14, sem.Danger, true)
			local takeBtn = Theme.MakeButton(loanCard, "Take Bailout (" .. StatCalculator.FormatGold(state.LoanMaxAvailable) .. ")", UDim2.new(0, 220, 0, 36), UDim2.new(1, -222, 0.5, -18), sem.BtnGold, 14)
			takeBtn.MouseButton1Click:Connect(function()
				StateStore.Dispatch("TakeLoan", { Amount = state.LoanMaxAvailable })
			end)
		else
			Theme.MakeLabel(loanCard, "Charter Credit Healthy — Emergency Bailout unlocks automatically if Gold falls below weekly wages + upkeep.", UDim2.new(1, 0, 1, 0), nil, 13, Theme.TextMuted, false)
		end

		Theme.MakeLabel(body, "ROSTER PAYROLL", UDim2.new(1, 0, 0, 22), UDim2.new(0, 0, 0, 146), 14, Theme.Gold, true, Enum.TextXAlignment.Left, Theme.FontDisplay)
		local scroll = Theme.MakeScrollList(body, UDim2.new(1, 0, 1, -174), UDim2.new(0, 0, 0, 174), 6)
		for i, adv in ipairs(state.Roster) do
			if adv.IsDead then continue end
			local row = Theme.MakeFrame(scroll, UDim2.new(1, 0, 0, 38), nil, Theme.BgCard, 0)
			row.LayoutOrder = i
			Theme.Corner(row, 4)
			Theme.Stroke(row, Theme.Border, 1)
			Theme.Padding(row, 10, 4)
			Theme.MakeLabel(row, adv.Name .. " (" .. adv.ClassId .. ")", UDim2.new(0.45, 0, 1, 0), nil, 14, Theme.TextPrimary, true)
			Theme.MakeLabel(row, if adv.IsMercenary then "Mercenary (no weekly wage)" else string.format("%d yr left • %s", adv.Contract.YearsRemaining, adv.Contract.RolePromise), UDim2.new(0.35, 0, 1, 0), UDim2.new(0.45, 0, 0, 0), 13, Theme.TextMuted, false)
			Theme.MakeLabel(row, if adv.IsMercenary then "0g/wk" else StatCalculator.FormatGold(adv.Contract.WeeklyWage) .. "/wk", UDim2.new(0.20, 0, 1, 0), UDim2.new(0.80, 0, 0, 0), 14, Theme.GoldBright, true, Enum.TextXAlignment.Right, Theme.FontMono)
		end
		return
	end

	local panel = Theme.MakeOrnatePanel(container, UDim2.new(1, 0, 1, 0), nil, Theme.BgPanel, 0.04, true)
	Theme.Padding(panel, 16)

	Theme.MakeHeaderBanner(
		panel,
		"Guild Estate & Staff",
		string.format("Cap %d • %d Squads • Scouting %.2fx", state.Modifiers.RosterCap, state.Modifiers.MaxConcurrentSquads, state.Modifiers.ScoutingSpeed),
		string.format("-%s  |  +%s/wk", StatCalculator.FormatGold(state.WeeklyUpkeep), StatCalculator.FormatGold(state.WeeklyPassiveIncome))
	)

	local list = Theme.MakeScrollList(panel, UDim2.new(1, 0, 1, -54), UDim2.new(0, 0, 0, 54), 10)

	for idx, fid in ipairs(FacilitiesConfig.Order) do
		local def = FacilitiesConfig.Defs[fid]
		local fac = state.Facilities[fid]
		local card = Theme.MakeOrnatePanel(list, UDim2.new(1, 0, 0, 128), nil, Theme.BgCard, 0.02, fac.Level >= 4)
		card.LayoutOrder = idx
		Theme.Padding(card, 14)

		-- Left Content Region strictly separated from right 196px action column
		local leftInfo = Theme.MakeFrame(card, UDim2.new(1, -210, 1, 0), nil, Theme.BgCard, 1)
		Theme.MakeLabel(leftInfo, def.Name, UDim2.new(1, -110, 0, 26), nil, 18, sem.Gold, true, Enum.TextXAlignment.Left, Theme.FontDisplay)
		Theme.MakeSegmentedPips(leftInfo, fac.Level, def.MaxLevel, sem.Gold, UDim2.new(1, -98, 0, 6), 15)

		Theme.MakeLabel(leftInfo, def.ShortDesc, UDim2.new(1, 0, 0, 20), UDim2.new(0, 0, 0, 26), 14, Theme.TextSecondary, false)

		local isMax = (fac.Level >= def.MaxLevel)
		local nextStr = if isMax then "MAXED" else (def.BonusByLevel[fac.Level + 1] or "")
		Theme.MakeLabel(
			leftInfo,
			string.format("Now: %s  →  Next: %s", def.BonusByLevel[fac.Level] or "", nextStr),
			UDim2.new(1, 0, 0, 20),
			UDim2.new(0, 0, 0, 50),
			14,
			sem.Positive,
			true,
			Enum.TextXAlignment.Left,
			Theme.FontMono
		)

		local staffColor = if fac.Staff and fac.Staff.IsRetiredVeteran then sem.Gold elseif fac.Staff then sem.Info else Theme.TextMuted
		local staffText = if fac.Staff
			then string.format("%s (Rating %d%s)", fac.Staff.Name, fac.Staff.Rating, if fac.Staff.IsRetiredVeteran then ", Veteran" else "")
			else def.StaffBonusLabel
		local badge = Theme.MakeHeraldicBadge(
			leftInfo,
			if fac.Staff then "STAFFED" else "VACANT",
			staffColor,
			UDim2.new(0, 0, 0, 74),
			UDim2.new(0, 96, 0, 24),
			if fac.Staff then "Circle" else "Square"
		)
		TooltipController.Bind(badge, def.Name .. " Staff Slot", def.StaffBonusLabel, if fac.Staff then "Currently Occupied" else "Vacant Role")
		Theme.MakeLabel(leftInfo, staffText, UDim2.new(1, -104, 0, 24), UDim2.new(0, 104, 0, 74), 14, staffColor, false)

		local upCost = if isMax then 0 else def.UpgradeCosts[fac.Level + 1]
		local canUpgrade = (not isMax) and (state.Gold >= upCost)
		local upBtn = Theme.MakeButton(
			card,
			if isMax then "MAX LEVEL" else "Upgrade " .. StatCalculator.FormatGold(upCost),
			UDim2.new(0, 192, 0, 44),
			UDim2.new(1, -192, 0, 2),
			if isMax then Theme.BtnNeutral else sem.BtnPositive,
			14,
			not canUpgrade
		)
		if canUpgrade then
			upBtn.MouseButton1Click:Connect(function()
				StateStore.Dispatch("UpgradeFacility", { FacilityId = fid })
			end)
		end

		local canHire = state.Gold >= def.StaffHireCost
		local stBtn = Theme.MakeButton(
			card,
			if fac.Staff then "Replace " .. StatCalculator.FormatGold(def.StaffHireCost) else "Hire " .. StatCalculator.FormatGold(def.StaffHireCost),
			UDim2.new(0, 192, 0, 44),
			UDim2.new(1, -192, 0, 54),
			sem.BtnInfo,
			14,
			not canHire
		)
		if canHire then
			stBtn.MouseButton1Click:Connect(function()
				StateStore.Dispatch("HireStaff", { FacilityId = fid })
			end)
		end
	end

	-- Parallel Training Grounds Cycle Assignment Card
	local trCard = Theme.MakeOrnatePanel(list, UDim2.new(1, 0, 0, 104), nil, Color3.fromRGB(22, 30, 38), 0.02, false)
	trCard.LayoutOrder = 99
	Theme.Padding(trCard, 14, 10)
	local activeTr = state.ActiveTraining or {}
	Theme.MakeLabel(trCard, string.format("ACTIVE TRAINING CYCLES (%d active — Sparring reveals hidden Mental Stats safely!)", #activeTr), UDim2.new(1, 0, 0, 22), nil, 14, sem.Info, true, Enum.TextXAlignment.Left, Theme.FontDisplay)
	if #activeTr > 0 then
		local parts: { string } = {}
		for _, tr in ipairs(activeTr) do
			table.insert(parts, string.format("%s (%dd left)", tostring(tr.FocusStat), tr.DaysRemaining))
		end
		Theme.MakeLabel(trCard, "In Progress: " .. table.concat(parts, "  •  "), UDim2.new(1, -120, 0, 20), UDim2.new(0, 0, 0, 26), 13, Theme.TextPrimary, false)
		local firstTr = activeTr[1]
		local cancelBtn = Theme.MakeButton(trCard, "Cancel First", UDim2.new(0, 112, 0, 24), UDim2.new(1, -114, 0, 22), sem.BtnDanger, 12)
		cancelBtn.MouseButton1Click:Connect(function()
			StateStore.Dispatch("CancelTraining", { AdvId = firstTr.AdvId })
		end)
	end
	local idleHero: Types.ScoutedAdventurerView? = nil
	for _, adv in ipairs(state.Roster) do
		if not adv.IsDead and not adv.IsMercenary and not adv.Injury and not adv.AssignedExpeditionId and not adv.TrainingTaskId then
			idleHero = adv
			break
		end
	end
	if idleHero then
		local h = idleHero
		local sparBtn = Theme.MakeButton(trCard, "Sparring: " .. h.Name, UDim2.new(0, 230, 0, 34), UDim2.new(0, 0, 1, -36), sem.BtnInfo, 13)
		sparBtn.MouseButton1Click:Connect(function()
			StateStore.Dispatch("AssignTraining", { AdvId = h.Id, FocusStat = "Sparring" })
		end)
		local strBtn = Theme.MakeButton(trCard, "Drill STR: " .. h.Name, UDim2.new(0, 210, 0, 34), UDim2.new(0, 240, 1, -36), sem.BtnGold, 13)
		strBtn.MouseButton1Click:Connect(function()
			StateStore.Dispatch("AssignTraining", { AdvId = h.Id, FocusStat = "STR" })
		end)
	else
		Theme.MakeLabel(trCard, "No idle healthy heroes available to assign right now.", UDim2.new(1, 0, 0, 22), UDim2.new(0, 0, 1, -28), 13, Theme.TextMuted, false)
	end
end

return FacilitiesView

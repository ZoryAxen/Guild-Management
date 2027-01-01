--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Types = require(ReplicatedStorage.Shared.Types)
local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local StatCalculator = require(ReplicatedStorage.Shared.Util.StatCalculator)

local FacilityService = require(script.Parent.FacilityService)
local RivalGuildService = require(script.Parent.RivalGuildService)

local EventService = {}

local function getActiveRosterList(state: Types.GuildState): { Types.AdventurerData }
	local out: { Types.AdventurerData } = {}
	for _, adv in pairs(state.Roster) do
		if not adv.IsDead and not adv.IsMercenary then
			table.insert(out, adv)
		end
	end
	return out
end

local function trimInbox(state: Types.GuildState)
	while #state.Inbox > GameConfig.MAX_INBOX_ITEMS do
		table.remove(state.Inbox)
	end
end

function EventService.PushChronicle(state: Types.GuildState, tag: "Rival" | "Calamity" | "Guild" | "World", text: string)
	if not state.Chronicle then
		state.Chronicle = {}
	end
	table.insert(state.Chronicle, 1, {
		Id = string.format("chr_%d_%d", state.CurrentDay, math.random(1000, 9999)),
		Day = state.CurrentDay,
		Tag = tag,
		Text = text,
	})
	while #state.Chronicle > GameConfig.MAX_CHRONICLE_ITEMS do
		table.remove(state.Chronicle)
	end
end

function EventService.ExpireOverdueInbox(state: Types.GuildState)
	for _, ev in ipairs(state.Inbox) do
		if ev.RequiresResponse and not ev.Resolved and ev.ExpiresOnDay and state.CurrentDay > ev.ExpiresOnDay then
			ev.Resolved = true
			ev.RequiresResponse = false
			ev.Read = true
			local advId = ev.Meta and ev.Meta.AdvId
			local adv = if advId then state.Roster[advId] else nil
			if adv then
				local comp = adv.MentalStats.Composure or 10
				local drop = if comp >= 14 then 3 elseif comp <= 8 then 10 else 6
				adv.Morale = math.max(10, adv.Morale - drop)
			end
			EventService.PushChronicle(state, "Guild", string.format("Urgent writ expired unanswered: %s.", ev.Title))
		end
	end
end

function EventService.EvaluateDailyEvents(state: Types.GuildState): (boolean, string?)
	local roster = getActiveRosterList(state)
	if #roster == 0 then
		return false, nil
	end

	-- 1. Veteran Retirement / Hall of Legends Prompt (Age >= 34)
	for _, adv in ipairs(roster) do
		if adv.Age >= GameConfig.AGE_RETIRE_PROMPT and not adv.RetirementPrompted and not adv.AssignedExpeditionId then
			adv.RetirementPrompted = true
			table.insert(state.Inbox, 1, {
				Id = string.format("evt_ret_%s_%d", adv.Id, state.CurrentDay),
				Day = state.CurrentDay,
				Category = "Retirement",
				Title = "Veteran Decision: " .. adv.Name,
				Body = string.format(
					"%s (Age %d, OVR %d, %s) feels the toll of years inside the dungeons. Decide how to honor their career.",
					adv.Name,
					adv.Age,
					adv.Overall,
					adv.ClassId
				),
				Read = false,
				RequiresResponse = true,
				Resolved = false,
				ExpiresOnDay = state.CurrentDay + 6,
				Choices = {
					{ Id = "graduate_hol", Label = "Induct to Hall of Legends", Style = "Primary", Hint = "Preserves career record (+90 Prestige)" },
					{ Id = "convert_staff", Label = "Appoint as Guild Staff", Style = "Success", Hint = "Becomes veteran Drillmaster in Training Grounds" },
					{ Id = "keep_active", Label = "Ask for One More Year", Style = "Secondary", Hint = "Stays on roster (-5 Morale)" },
				},
				Meta = { AdvId = adv.Id },
				Report = nil,
			})
			trimInbox(state)
			return true, "Priority Writ: Veteran retirement decision for " .. adv.Name
		end
	end

	-- 2. Contract Expiry Warning (non-blocking Chronicle notice unless <= 10d)
	for _, adv in ipairs(roster) do
		local daysLeft = adv.Contract.ExpiryDay - state.CurrentDay
		if daysLeft > 0 and daysLeft <= 25 and math.random() < 0.08 then
			EventService.PushChronicle(
				state,
				"Guild",
				string.format("Contract reminder: %s's seal expires in %d days (%s/wk).", adv.Name, daysLeft, StatCalculator.FormatGold(adv.Contract.WeeklyWage))
			)
			break
		end
	end

	-- 3. Offline Rival Guild Poach or Transfer Bid (~10% per day)
	if state.CurrentDay >= 4 and math.random() < 0.10 then
		local candidate = roster[math.random(1, #roster)]
		if not candidate.AssignedExpeditionId then
			local rival = RivalGuildService.PickRivalForPoach(state)
			local comp = candidate.MentalStats.Composure or 10
			local offer = math.floor(candidate.Valuation * (0.95 + math.random() * 0.35) / 10 + 0.5) * 10
			local isPoach = candidate.Morale < 60 or comp <= 8 or table.find(candidate.HiddenTraits, "Greedy") ~= nil
			local compNote = if comp >= 14
				then " (High Composure steadies their resolve against poaching rumors.)"
				elseif comp <= 8
				then " (Low Composure makes them rattled and tempted by the offer!)"
				else ""
			table.insert(state.Inbox, 1, {
				Id = string.format("evt_bid_%s_%d", candidate.Id, state.CurrentDay),
				Day = state.CurrentDay,
				Category = if isPoach then "Poach" else "Transfer",
				Title = string.format("%s from %s: %s", if isPoach then "Poach Attempt" else "Transfer Bid", rival.Name, candidate.Name),
				Body = string.format(
					"%s has tabled a bid of %s for %s (%s, OVR %d, %s).%s",
					rival.Name,
					StatCalculator.FormatGold(offer),
					candidate.Name,
					candidate.ClassId,
					candidate.Overall,
					candidate.Potential,
					compNote
				),
				Read = false,
				RequiresResponse = true,
				Resolved = false,
				ExpiresOnDay = state.CurrentDay + 4,
				Choices = {
					{ Id = "accept", Label = "Accept (" .. StatCalculator.FormatGold(offer) .. ")", Style = "Success", Hint = "Sell adventurer immediately" },
					{ Id = "counter", Label = "Counter +25%", Style = "Primary", Hint = "62% chance they accept higher fee" },
					{ Id = "raise_wage", Label = "Raise Wage +15%", Style = "Secondary", Hint = "Keep adventurer happy (+12 Morale)" },
					{ Id = "reject", Label = "Reject Bid", Style = "Danger", Hint = "Keep adventurer (Composure governs morale hit)" },
				},
				Meta = { AdvId = candidate.Id, Offer = offer, RivalName = rival.Name },
				Report = nil,
			})
			trimInbox(state)
			return true, string.format("Priority Writ: %s bid from %s for %s", if isPoach then "Poaching" else "Transfer", rival.Name, candidate.Name)
		end
	end

	-- 4. Morale / Wage Dispute governed by Composure
	if state.CurrentDay >= 5 and math.random() < 0.08 then
		local unhappy: Types.AdventurerData? = nil
		for _, adv in ipairs(roster) do
			local comp = adv.MentalStats.Composure or 10
			local triggerChance = if comp >= 14 then 0.45 elseif comp <= 8 then 1.0 else 0.75
			if (adv.Morale < 68 or (state.CurrentDay - adv.LastDeployedDay > 10) or comp <= 7) and math.random() < triggerChance then
				unhappy = adv
				break
			end
		end
		if unhappy then
			local comp = unhappy.MentalStats.Composure or 10
			local bonus = math.max(120, unhappy.Contract.WeeklyWage * (if comp <= 8 then 3 else 2))
			table.insert(state.Inbox, 1, {
				Id = string.format("evt_mor_%s_%d", unhappy.Id, state.CurrentDay),
				Day = state.CurrentDay,
				Category = "Morale",
				Title = (if comp <= 8 then "Locker-Room Dispute: " else "Condition Complaint: ") .. unhappy.Name,
				Body = string.format(
					"%s approached your war table regarding quarters, pay, and deployment cadence (Composure %d/20). %s",
					unhappy.Name,
					comp,
					if comp <= 8 then "Their low Composure amplified the frustration — demands are steep." else "Addressing this protects morale and lowers poaching risk."
				),
				Read = false,
				RequiresResponse = true,
				Resolved = false,
				ExpiresOnDay = state.CurrentDay + 4,
				Choices = {
					{ Id = "pay_bonus", Label = "Pay Bonus (" .. StatCalculator.FormatGold(bonus) .. ")", Style = "Success", Hint = "+16 Morale" },
					{ Id = "promise", Label = "Promise Next Delve", Style = "Primary", Hint = "+8 Morale now" },
					{ Id = "ignore", Label = "Brush Off", Style = "Danger", Hint = "Morale loss scaled by Composure" },
				},
				Meta = { AdvId = unhappy.Id, Bonus = bonus },
				Report = nil,
			})
			trimInbox(state)
			return true, "Priority Writ: Morale dispute involving " .. unhappy.Name
		end
	end

	trimInbox(state)
	return false, nil
end

function EventService.ResolveInboxChoice(
	state: Types.GuildState,
	eventId: string,
	choiceId: string
): (boolean, string)
	local target: Types.InboxEvent? = nil
	for _, ev in ipairs(state.Inbox) do
		if ev.Id == eventId then
			target = ev
			break
		end
	end
	if not target then
		return false, "Inbox event not found."
	end
	if target.Resolved then
		return false, "Already resolved."
	end

	local meta = target.Meta or {}
	local advId: string? = meta.AdvId
	local adv: Types.AdventurerData? = if advId then state.Roster[advId] else nil

	local msg = "Decision recorded."

	if target.Category == "Transfer" or target.Category == "Poach" then
		local offer = tonumber(meta.Offer) or 500
		if not adv then
			msg = "Adventurer is no longer in the guild."
		elseif choiceId == "accept" then
			if adv.AssignedExpeditionId then
				return false, "Cannot sell while adventurer is deployed."
			end
			for _, s in ipairs({ "Weapon", "Armor", "Artifact" }) do
				(adv.Equipment :: any)[s] = nil
			end
			state.Roster[adv.Id] = nil
			state.Gold += offer
			msg = string.format("Sold %s for %s.", adv.Name, StatCalculator.FormatGold(offer))
		elseif choiceId == "counter" then
			if adv.AssignedExpeditionId then
				return false, "Cannot sell while adventurer is deployed."
			end
			if math.random() < 0.62 then
				local raised = math.floor(offer * 1.25 / 10 + 0.5) * 10
				for _, s in ipairs({ "Weapon", "Armor", "Artifact" }) do
					(adv.Equipment :: any)[s] = nil
				end
				state.Roster[adv.Id] = nil
				state.Gold += raised
				msg = string.format("Counter accepted! Sold %s for %s.", adv.Name, StatCalculator.FormatGold(raised))
			else
				local comp = adv.MentalStats.Composure or 10
				adv.Morale = math.max(10, adv.Morale - (if comp >= 14 then 3 else 7))
				msg = "Rival withdrew after your counter-offer."
			end
		elseif choiceId == "raise_wage" then
			adv.Contract.WeeklyWage = math.floor(adv.Contract.WeeklyWage * 1.15 / 5 + 0.5) * 5
			adv.Morale = math.min(100, adv.Morale + 12)
			msg = string.format("Raised %s's wage to %s/wk.", adv.Name, StatCalculator.FormatGold(adv.Contract.WeeklyWage))
		else
			local comp = adv.MentalStats.Composure or 10
			local drop = if table.find(adv.HiddenTraits, "Loyal") then 4 elseif comp >= 14 then 5 elseif comp <= 8 then 14 else 10
			adv.Morale = math.max(10, adv.Morale - drop)
			msg = string.format("Rejected bid for %s (-%d Morale, Composure %d/20).", adv.Name, drop, comp)
		end
	elseif target.Category == "Morale" then
		local bonus = tonumber(meta.Bonus) or 150
		if adv then
			if choiceId == "pay_bonus" then
				if state.Gold < bonus then
					return false, "Not enough gold for bonus."
				end
				state.Gold -= bonus
				adv.Morale = math.min(100, adv.Morale + 16)
				msg = string.format("Paid bonus to %s (+16 Morale).", adv.Name)
			elseif choiceId == "promise" then
				adv.Morale = math.min(100, adv.Morale + 8)
				msg = "Promised upcoming expedition time to " .. adv.Name .. "."
			else
				local comp = adv.MentalStats.Composure or 10
				local drop = if comp >= 14 then 5 elseif comp <= 8 then 15 else 10
				adv.Morale = math.max(10, adv.Morale - drop)
				msg = string.format("Dismissed %s's concerns (-%d Morale, Composure %d/20).", adv.Name, drop, comp)
			end
		end
	elseif target.Category == "Retirement" then
		if adv then
			if (choiceId == "graduate_hol" or choiceId == "convert_staff") and adv.AssignedExpeditionId then
				return false, "Cannot retire while adventurer is deployed."
			end
			if choiceId == "graduate_hol" then
				RivalGuildService.GraduateVeteranToHallOfLegends(state, adv)
				for _, s in ipairs({ "Weapon", "Armor", "Artifact" }) do
					(adv.Equipment :: any)[s] = nil
				end
				state.Roster[adv.Id] = nil
				msg = adv.Name .. " inducted into the Hall of Legends!"
			elseif choiceId == "convert_staff" then
				FacilityService.AssignRetiredVeteranAsStaff(state, adv, "TrainingGrounds")
				for _, s in ipairs({ "Weapon", "Armor", "Artifact" }) do
					(adv.Equipment :: any)[s] = nil
				end
				state.Roster[adv.Id] = nil
				msg = adv.Name .. " now leads the Training Grounds!"
			else
				adv.Morale = math.max(15, adv.Morale - 5)
				msg = adv.Name .. " agreed to stay one more year."
			end
		end
	end

	target.Resolved = true
	target.RequiresResponse = false
	target.Read = true
	return true, msg
end

return EventService

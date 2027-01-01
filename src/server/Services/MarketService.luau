--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Types = require(ReplicatedStorage.Shared.Types)
local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local ItemsConfig = require(ReplicatedStorage.Shared.Config.ItemsConfig)
local StatCalculator = require(ReplicatedStorage.Shared.Util.StatCalculator)

local AdventurerGenerator = require(script.Parent.AdventurerGenerator)
local FacilityService = require(script.Parent.FacilityService)

local MarketService = {}

local SOURCE_GUILDS = {
	"Free Agent", "Silver Lance Guild", "Dawnbreaker Company", "Red Banner Order",
	"Oakshield Freeholders", "Warden's Oath", "Gilded Compass",
}

local function pushChronicle(state: Types.GuildState, tag: "Rival" | "Calamity" | "Guild" | "World", text: string)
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

local function countRoster(state: Types.GuildState): number
	local count = 0
	for _, adv in pairs(state.Roster) do
		if not adv.IsDead then
			count += 1
		end
	end
	return count
end

function MarketService.RefreshMarket(state: Types.GuildState, free: boolean?): (boolean, string)
	if not free then
		if state.Gold < GameConfig.MARKET_REFRESH_COST then
			return false, "Need " .. StatCalculator.FormatGold(GameConfig.MARKET_REFRESH_COST) .. " to refresh market."
		end
		state.Gold -= GameConfig.MARKET_REFRESH_COST
	end

	local tier = state.GuildTier
	local scarMult = if state.Calamity and state.Calamity.CampaignScarDaysLeft > 0 then 1.15 else 1.0
	state.MarketListings = {}

	local totalCount = GameConfig.MARKET_LISTING_COUNT
	for i = 1, totalCount do
		local isBudget = (i > totalCount - 2) -- Last 2 slots ALWAYS affordable anti-softlock recruits
		local isYouth = (not isBudget and i <= 2)
		local adv = AdventurerGenerator.GenerateAdventurer(if isBudget then 1 else tier, {
			YouthProspect = isYouth,
			CurrentDay = state.CurrentDay,
			ForcedPotential = if isBudget then (if math.random() < 0.65 then "D" else "C") else nil,
		})
		local asking = if isBudget
			then math.clamp(math.floor((120 + math.random(0, 90)) / 10 + 0.5) * 10, 110, GameConfig.CHEAP_RECRUIT_PRICE_CAP)
			else math.max(150, math.floor(adv.Valuation * (0.90 + math.random() * 0.30) * scarMult / 10 + 0.5) * 10)
		table.insert(state.MarketListings, {
			Id = "mkt_" .. adv.Id,
			Adventurer = adv,
			AskingPrice = asking,
			ScoutProgress = 0,
			IsScouting = false,
			SourceGuildName = if isBudget then "Guild Levy (Budget)" else SOURCE_GUILDS[math.random(1, #SOURCE_GUILDS)],
		})
	end

	state.MercenaryListings = {}
	for i = 1, GameConfig.MERCENARY_LISTING_COUNT do
		local isCheapMerc = (i == GameConfig.MERCENARY_LISTING_COUNT)
		local merc = AdventurerGenerator.GenerateAdventurer(if isCheapMerc then 1 else math.min(4, tier), {
			IsMercenary = true,
			CurrentDay = state.CurrentDay,
		})
		local fee = if isCheapMerc
			then math.clamp(math.floor((80 + math.random(0, 40)) / 10 + 0.5) * 10, 80, GameConfig.CHEAP_MERC_FEE_CAP)
			else math.floor((merc.MercenaryFee or 300) * scarMult / 10 + 0.5) * 10
		table.insert(state.MercenaryListings, {
			Id = "mcl_" .. merc.Id,
			Adventurer = merc,
			RentalFee = fee,
			LootCut = if isCheapMerc then 12 else (merc.MercenaryLootCut or 15),
		})
	end

	state.ArmoryOffers = {}
	local gearTemplates: { string } = {}
	for _, tpl in ipairs(ItemsConfig.Templates) do
		if tpl.Slot ~= "Artifact" then
			table.insert(gearTemplates, tpl.TemplateId)
		end
	end
	for i = 1, GameConfig.ARMORY_OFFER_COUNT do
		local tid = gearTemplates[math.random(1, #gearTemplates)]
		local item = AdventurerGenerator.CreateItem(tid)
		local price = math.floor(item.BaseValue * (1.05 + math.random() * 0.25) * scarMult / 10 + 0.5) * 10
		table.insert(state.ArmoryOffers, {
			OfferId = string.format("arm_%d_%d", state.CurrentDay, i),
			Item = item,
			Price = price,
			Purchased = false,
		})
	end

	state.LastMarketRefreshDay = state.CurrentDay
	return true, "Transfer Ledger & Tavern listings refreshed."
end

function MarketService.StartScouting(state: Types.GuildState, marketListingId: string): (boolean, string)
	for _, listing in ipairs(state.MarketListings) do
		if listing.Id == marketListingId then
			if listing.ScoutProgress >= 1.0 then
				return false, listing.Adventurer.Name .. " is already fully scouted."
			end
			listing.IsScouting = true
			return true, "Scouts dispatched to evaluate " .. listing.Adventurer.Name .. "."
		end
	end
	return false, "Market listing not found."
end

function MarketService.AdvanceScouting(state: Types.GuildState): { string }
	local completed: { string } = {}
	local mods = FacilityService.GetGuildModifiers(state)
	local dailyGain = 0.28 * mods.ScoutingSpeed
	for _, listing in ipairs(state.MarketListings) do
		if listing.IsScouting and listing.ScoutProgress < 1.0 then
			listing.ScoutProgress = math.min(1.0, listing.ScoutProgress + dailyGain)
			if listing.ScoutProgress >= 1.0 then
				listing.IsScouting = false
				table.insert(completed, listing.Adventurer.Name)
				table.insert(state.Inbox, 1, {
					Id = "evt_scout_" .. tostring(state.CurrentDay) .. "_" .. listing.Id,
					Day = state.CurrentDay,
					Category = "Transfer",
					Title = "Scout Report Complete: " .. listing.Adventurer.Name,
					Body = string.format(
						"Your scouts have fully evaluated %s (%s). Exact 1-20 stats, potential (%s), mental ratings, and traits are now revealed on the Transfer Ledger.",
						listing.Adventurer.Name,
						listing.Adventurer.ClassId,
						listing.Adventurer.Potential
					),
					Read = false,
					RequiresResponse = false,
					Resolved = true,
					ExpiresOnDay = nil,
					Choices = nil,
					Meta = nil,
					Report = nil,
				})
			end
		end
	end
	return completed
end

function MarketService.SignAdventurer(
	state: Types.GuildState,
	marketListingId: string,
	years: number?,
	rolePromise: Types.SquadRolePromise?
): (boolean, string)
	local mods = FacilityService.GetGuildModifiers(state)
	if countRoster(state) >= mods.RosterCap then
		return false, string.format("Roster full (%d/%d). Upgrade Quarters to expand.", countRoster(state), mods.RosterCap)
	end

	local idx: number? = nil
	local target: Types.MarketListing? = nil
	for i, listing in ipairs(state.MarketListings) do
		if listing.Id == marketListingId then
			idx = i
			target = listing
			break
		end
	end
	if not target or not idx then
		return false, "Listing is no longer available."
	end
	if state.Gold < target.AskingPrice then
		return false, "Not enough gold for transfer fee (" .. StatCalculator.FormatGold(target.AskingPrice) .. ")."
	end

	local adv = target.Adventurer
	local contractYears = math.clamp(years or 3, 1, 5)
	adv.Contract.YearsRemaining = contractYears
	adv.Contract.ExpiryDay = state.CurrentDay + contractYears * GameConfig.DAYS_PER_YEAR
	if rolePromise then
		adv.Contract.RolePromise = rolePromise
	end
	adv.Valuation = StatCalculator.CalculateValuation(adv, state.CurrentDay)
	adv.Morale = 76
	adv.JoinedDay = state.CurrentDay
	adv.LastDeployedDay = state.CurrentDay
	adv.DelvesObserved = if target.ScoutProgress >= 0.80 then 2 elseif target.ScoutProgress >= 0.45 then 1 else 0
	adv.MentalRevealStage = if target.ScoutProgress >= 0.80 then 2 elseif target.ScoutProgress >= 0.45 then 1 else 0

	state.Gold -= target.AskingPrice
	state.Roster[adv.Id] = adv
	table.remove(state.MarketListings, idx)
	return true, string.format("Signed %s (%s) on a %d-year contract!", adv.Name, adv.ClassId, contractYears)
end

function MarketService.RentMercenary(state: Types.GuildState, listingId: string): (boolean, string)
	local mods = FacilityService.GetGuildModifiers(state)
	if countRoster(state) >= mods.RosterCap then
		return false, "Roster full. Free a slot or upgrade Quarters."
	end

	local idx: number? = nil
	local target: Types.MercenaryListing? = nil
	for i, listing in ipairs(state.MercenaryListings) do
		if listing.Id == listingId then
			idx = i
			target = listing
			break
		end
	end
	if not target or not idx then
		return false, "Mercenary is no longer available."
	end
	if state.Gold < target.RentalFee then
		return false, "Not enough gold for mercenary fee (" .. StatCalculator.FormatGold(target.RentalFee) .. ")."
	end

	local merc = target.Adventurer
	merc.IsMercenary = true
	merc.MercenaryFee = target.RentalFee
	merc.MercenaryLootCut = target.LootCut
	merc.Morale = 80
	merc.JoinedDay = state.CurrentDay
	merc.LastDeployedDay = state.CurrentDay

	state.Gold -= target.RentalFee
	state.Roster[merc.Id] = merc
	table.remove(state.MercenaryListings, idx)
	return true, string.format("Hired mercenary %s (%d%% loot cut for 1 expedition).", merc.Name, target.LootCut)
end

function MarketService.EquipItem(state: Types.GuildState, advId: string, itemId: string): (boolean, string)
	local adv = state.Roster[advId]
	local item = state.Inventory[itemId]
	if not adv or adv.IsDead then
		return false, "Adventurer not found."
	end
	if not item then
		return false, "Item not found in vault."
	end
	if adv.AssignedExpeditionId then
		return false, "Cannot swap gear while adventurer is deployed."
	end

	for _, other in pairs(state.Roster) do
		if (other.Equipment :: any)[item.Slot] == itemId then
			(other.Equipment :: any)[item.Slot] = nil
		end
	end

	(adv.Equipment :: any)[item.Slot] = itemId
	adv.Valuation = StatCalculator.CalculateValuation(adv, state.CurrentDay)
	return true, string.format("Equipped %s on %s.", item.Name, adv.Name)
end

function MarketService.UnequipSlot(state: Types.GuildState, advId: string, slot: Types.EquipmentSlot): (boolean, string)
	local adv = state.Roster[advId]
	if not adv or adv.IsDead then
		return false, "Adventurer not found."
	end
	if adv.AssignedExpeditionId then
		return false, "Cannot unequip while deployed."
	end
	(adv.Equipment :: any)[slot] = nil
	return true, string.format("Unequipped %s slot on %s.", slot, adv.Name)
end

function MarketService.SellItem(state: Types.GuildState, itemId: string): (boolean, string)
	local item = state.Inventory[itemId]
	if not item then
		return false, "Item not found."
	end
	for _, adv in pairs(state.Roster) do
		for _, slotName in ipairs({ "Weapon", "Armor", "Artifact" }) do
			if (adv.Equipment :: any)[slotName] == itemId then
				if adv.AssignedExpeditionId then
					return false, "Cannot sell an item equipped on a deployed adventurer."
				end
				(adv.Equipment :: any)[slotName] = nil
			end
		end
	end

	local mods = FacilityService.GetGuildModifiers(state)
	local saleValue = math.floor(item.BaseValue * mods.AppraisalMult / 10 + 0.5) * 10
	state.Inventory[itemId] = nil
	state.Gold += saleValue
	return true, string.format("Sold %s for %s.", item.Name, StatCalculator.FormatGold(saleValue))
end

function MarketService.BuyArmoryItem(state: Types.GuildState, offerId: string): (boolean, string)
	for _, offer in ipairs(state.ArmoryOffers) do
		if offer.OfferId == offerId then
			if offer.Purchased then
				return false, "Item already purchased."
			end
			if state.Gold < offer.Price then
				return false, "Not enough gold."
			end
			offer.Purchased = true
			state.Gold -= offer.Price
			state.Inventory[offer.Item.Id] = offer.Item
			return true, string.format("Purchased %s for %s.", offer.Item.Name, StatCalculator.FormatGold(offer.Price))
		end
	end
	return false, "Armory offer not found."
end

-- Anti-softlock Emergency Guild Loan
function MarketService.CanTakeEmergencyLoan(state: Types.GuildState): (boolean, number)
	local mods = FacilityService.GetGuildModifiers(state)
	local wages = 0
	for _, adv in pairs(state.Roster) do
		if not adv.IsDead and not adv.IsMercenary then
			wages += math.floor(adv.Contract.WeeklyWage * mods.WageUpkeepMult + 0.5)
		end
	end
	local threshold = math.max(250, wages + mods.WeeklyFacilityUpkeep)
	local alreadyOwed = if state.GuildLoan then state.GuildLoan.RemainingOwed else 0
	local maxAdd = math.max(0, math.floor(GameConfig.LOAN_MAX_PRINCIPAL * (1 + GameConfig.LOAN_INTEREST_RATE)) - alreadyOwed)
	local allowed = (state.Gold < threshold) and (maxAdd >= 200) and (not state.GuildLoan or state.GuildLoan.Principal < GameConfig.LOAN_MAX_PRINCIPAL)
	local maxPrincipal = if allowed then math.min(GameConfig.LOAN_MAX_PRINCIPAL - (if state.GuildLoan then state.GuildLoan.Principal else 0), GameConfig.LOAN_MAX_PRINCIPAL) else 0
	return allowed, math.max(0, maxPrincipal)
end

function MarketService.TakeEmergencyLoan(state: Types.GuildState, requestedAmount: number): (boolean, string)
	local allowed, maxAvail = MarketService.CanTakeEmergencyLoan(state)
	if not allowed or maxAvail < 200 then
		return false, "Emergency Loan unavailable (funds are above insolvency threshold or loan cap reached)."
	end
	local principal = math.clamp(math.floor((requestedAmount or maxAvail) / 50 + 0.5) * 50, 200, maxAvail)
	local owed = math.floor(principal * (1 + GameConfig.LOAN_INTEREST_RATE) + 0.5)
	state.Gold += principal
	state.Prestige = math.max(0, state.Prestige - GameConfig.LOAN_PRESTIGE_PENALTY)
	if state.GuildLoan then
		state.GuildLoan.Principal += principal
		state.GuildLoan.RemainingOwed += owed
	else
		state.GuildLoan = {
			Principal = principal,
			RemainingOwed = owed,
			TakenDay = state.CurrentDay,
			InterestRate = GameConfig.LOAN_INTEREST_RATE,
		}
	end
	pushChronicle(state, "Guild", string.format("Charter Bailout issued: +%s (Owed: %s, -%d Prestige).", StatCalculator.FormatGold(principal), StatCalculator.FormatGold(owed), GameConfig.LOAN_PRESTIGE_PENALTY))
	return true, string.format("Emergency Loan approved: +%s (%d%% interest, -%d Prestige).", StatCalculator.FormatGold(principal), math.floor(GameConfig.LOAN_INTEREST_RATE * 100), GameConfig.LOAN_PRESTIGE_PENALTY)
end

function MarketService.ApplyLoanAutoRepayment(state: Types.GuildState, grossIncome: number): number
	if not state.GuildLoan or state.GuildLoan.RemainingOwed <= 0 or grossIncome <= 0 then
		return 0
	end
	local pay = math.min(state.GuildLoan.RemainingOwed, math.floor(grossIncome * GameConfig.LOAN_AUTO_REPAY_RATE))
	if pay > 0 then
		state.GuildLoan.RemainingOwed -= pay
		if state.GuildLoan.RemainingOwed <= 0 then
			state.GuildLoan = nil
			pushChronicle(state, "Guild", "Emergency Guild Loan fully repaid! Charter credit restored.")
		end
	end
	return pay
end

function MarketService.RepayEmergencyLoan(state: Types.GuildState, amount: number): (boolean, string)
	if not state.GuildLoan or state.GuildLoan.RemainingOwed <= 0 then
		return false, "No active loan to repay."
	end
	local pay = math.min(state.GuildLoan.RemainingOwed, math.max(0, math.floor(amount or state.GuildLoan.RemainingOwed)))
	if pay <= 0 or state.Gold < pay then
		return false, "Not enough gold to make that repayment."
	end
	state.Gold -= pay
	state.GuildLoan.RemainingOwed -= pay
	if state.GuildLoan.RemainingOwed <= 0 then
		state.GuildLoan = nil
		pushChronicle(state, "Guild", "Emergency Guild Loan paid off in full!")
		return true, "Loan repaid in full!"
	end
	return true, string.format("Repaid %s toward loan (%s remaining).", StatCalculator.FormatGold(pay), StatCalculator.FormatGold(state.GuildLoan.RemainingOwed))
end

return MarketService

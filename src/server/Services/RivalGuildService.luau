--!strict

-- Strictly offline NPC rival guild simulation & Chronicle/Legends ledger.
-- Designed with a clean boundary so optional online modules can be layered back in V3+.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Types = require(ReplicatedStorage.Shared.Types)
local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local StatCalculator = require(ReplicatedStorage.Shared.Util.StatCalculator)

local RivalGuildService = {}

local SEEDED_RIVALS: { Types.RivalGuildSummary } = {
	{ Id = "riv_silver_lance", Name = "Silver Lance Order", Tier = 1, Prestige = 120, Focus = "Heavy Frontliners", HotProspectNote = nil },
	{ Id = "riv_ashen_compass", Name = "Ashen Compass", Tier = 1, Prestige = 165, Focus = "Scouting & Relics", HotProspectNote = nil },
	{ Id = "riv_dawnbreaker", Name = "Dawnbreaker Pact", Tier = 2, Prestige = 310, Focus = "Clerics & Wards", HotProspectNote = nil },
	{ Id = "riv_crimson_banner", Name = "Crimson Banner", Tier = 2, Prestige = 390, Focus = "High-Wage Veterans", HotProspectNote = nil },
	{ Id = "riv_obsidian_wardens", Name = "Obsidian Wardens", Tier = 3, Prestige = 580, Focus = "Stronghold Raiders", HotProspectNote = nil },
	{ Id = "riv_gilded_compass", Name = "Gilded Compass", Tier = 3, Prestige = 640, Focus = "Merchant Transfers", HotProspectNote = nil },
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

function RivalGuildService.CreateInitialRivals(): { Types.RivalGuildSummary }
	return StatCalculator.DeepCopy(SEEDED_RIVALS)
end

function RivalGuildService.PickRivalForPoach(state: Types.GuildState): Types.RivalGuildSummary
	local rivals = state.RivalGuilds
	if not rivals or #rivals == 0 then
		rivals = RivalGuildService.CreateInitialRivals()
		state.RivalGuilds = rivals
	end
	local pool: { Types.RivalGuildSummary } = {}
	for _, r in ipairs(rivals) do
		if math.abs(r.Tier - state.GuildTier) <= 1 then
			table.insert(pool, r)
		end
	end
	if #pool == 0 then
		return rivals[math.random(1, #rivals)]
	end
	return pool[math.random(1, #pool)]
end

function RivalGuildService.TickDailyRivalActivity(state: Types.GuildState)
	local rivals = state.RivalGuilds
	if not rivals or #rivals == 0 then
		return
	end
	-- Light simulated rival transfer market pulse (~14% per day, strictly non-blocking Chronicle feed)
	local roll = math.random()
	if roll < 0.08 and #state.MarketListings > 2 then
		-- Pick a non-budget listing (preserve last 2 cheap recruits for anti-softlock!)
		local maxIdx = math.max(1, #state.MarketListings - 2)
		local targetIdx = math.random(1, maxIdx)
		local listing = state.MarketListings[targetIdx]
		if listing and not listing.IsScouting then
			local rival = rivals[math.random(1, #rivals)]
			local bump = 1.08 + math.random() * 0.10
			listing.AskingPrice = math.floor(listing.AskingPrice * bump / 10 + 0.5) * 10
			rival.HotProspectNote = "Bidding on " .. listing.Adventurer.Name
			pushChronicle(
				state,
				"Rival",
				string.format("%s inquired about %s (%s), pushing asking price to %s.", rival.Name, listing.Adventurer.Name, listing.Adventurer.ClassId, StatCalculator.FormatGold(listing.AskingPrice))
			)
		end
	elseif roll < 0.14 then
		local rival = rivals[math.random(1, #rivals)]
		rival.Prestige += math.random(2, 6)
		local lines = {
			string.format("%s cleared a border skirmish and returned with modest salvage.", rival.Name),
			string.format("%s increased scouting patrols along the frontier.", rival.Name),
			string.format("Rumors say %s is preparing bids for promising young prospects.", rival.Name),
		}
		pushChronicle(state, "Rival", lines[math.random(1, #lines)])
	end
end

function RivalGuildService.GraduateVeteranToHallOfLegends(state: Types.GuildState, adv: Types.AdventurerData): Types.HallOfLegendsEntry
	local entry: Types.HallOfLegendsEntry = {
		Id = "hol_" .. adv.Id,
		Name = adv.Name,
		ClassId = adv.ClassId,
		PeakOverall = adv.Overall,
		Potential = adv.Potential,
		RetiredAge = adv.Age,
		RetiredDay = state.CurrentDay,
		LegendarySkill = adv.LegendarySkill,
		ExpeditionsCompleted = adv.ExpeditionsCompleted,
		Fame = adv.Fame,
	}
	if not state.HallOfLegends then
		state.HallOfLegends = {}
	end
	table.insert(state.HallOfLegends, 1, entry)
	state.Prestige += 90
	pushChronicle(state, "Guild", string.format("%s (%s, OVR %d) retired into the Hall of Legends.", adv.Name, adv.ClassId, adv.Overall))
	return entry
end

function RivalGuildService.RecordFallenHero(
	state: Types.GuildState,
	adv: Types.AdventurerData,
	dungeonName: string,
	causeOfDeath: string
): Types.FallenHeroEntry
	local entry: Types.FallenHeroEntry = {
		Id = "fln_" .. adv.Id,
		Name = adv.Name,
		ClassId = adv.ClassId,
		Overall = adv.Overall,
		DungeonName = dungeonName,
		CauseOfDeath = causeOfDeath,
		FallenDay = state.CurrentDay,
		TenureDays = math.max(1, state.CurrentDay - (adv.JoinedDay or 1)),
		KillCount = adv.KillCount or 0,
	}
	if not state.FallenMemorial then
		state.FallenMemorial = {}
	end
	table.insert(state.FallenMemorial, 1, entry)
	pushChronicle(state, "Guild", string.format("In Memoriam: %s (%s) fell in %s.", adv.Name, adv.ClassId, dungeonName))
	return entry
end

return RivalGuildService

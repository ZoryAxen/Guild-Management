--!strict

local DataStoreService = game:GetService("DataStoreService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Types = require(ReplicatedStorage.Shared.Types)
local StatCalculator = require(ReplicatedStorage.Shared.Util.StatCalculator)

local CalamityService = require(script.Parent.CalamityService)
local RivalGuildService = require(script.Parent.RivalGuildService)

local DATASTORE_NAME = "GuildmasterChronicles_Save_v1"

local SaveService = {}

local memoryStore: { [number]: Types.GuildState } = {}
local dataStore: DataStore? = nil
local dataStoreChecked = false

local function getStore(): DataStore?
	if dataStoreChecked then
		return dataStore
	end
	dataStoreChecked = true
	local ok, result = pcall(function()
		return DataStoreService:GetDataStore(DATASTORE_NAME)
	end)
	if ok and result then
		dataStore = result
	else
		warn("[SaveService] DataStore unavailable (Studio/offline mode). Using in-memory fallback.")
		dataStore = nil
	end
	return dataStore
end

local function sanitize(value: any): any
	local t = type(value)
	if t == "string" or t == "number" or t == "boolean" then
		return value
	elseif t == "table" then
		local out: any = {}
		for k, v in pairs(value) do
			if type(k) == "string" or type(k) == "number" then
				local sv = sanitize(v)
				if sv ~= nil then
					out[k] = sv
				end
			end
		end
		return out
	end
	return nil
end

-- Non-destructive migration from SchemaVersion 1 -> 2 (exact 1-20 stats, offline Calamity & Chronicle)
function SaveService.MigrateState(raw: any): Types.GuildState
	local s: any = raw
	local isLegacy = (s.SchemaVersion == nil or s.SchemaVersion < 2)

	-- Strip deprecated online-only fields safely
	s.OnlineMarks = nil
	s.Echoes = nil
	s.CurrentAllianceId = nil
	s.CupWins = nil
	s.CupLosses = nil

	if not s.GuildTier then s.GuildTier = 1 end
	if not s.Chronicle then s.Chronicle = {} end
	if not s.SideContracts then s.SideContracts = {} end
	if not s.SalvageContracts then s.SalvageContracts = {} end
	if not s.ActiveTraining then s.ActiveTraining = {} end
	if not s.HallOfLegends then s.HallOfLegends = {} end
	if not s.FallenMemorial then s.FallenMemorial = {} end
	if not s.InterruptPrefs then s.InterruptPrefs = { PauseOnInjuryRecovered = false } end
	if not s.RivalGuilds or #s.RivalGuilds == 0 then
		s.RivalGuilds = RivalGuildService.CreateInitialRivals()
	end
	if not s.Calamity then
		local year = select(1, StatCalculator.GetYearAndDay(s.CurrentDay or 1))
		s.Calamity = CalamityService.CreateInitialCalamity(year, nil, false)
	end

	-- Migrate hero stats from 1-99 -> exact 1-20 & backfill identity fields
	if s.Roster then
		for _, adv in pairs(s.Roster) do
			if adv.Stats then
				local keys = { "STR", "DEX", "INT", "VIT", "WIS", "LCK" }
				local needsScale = false
				for _, k in ipairs(keys) do
					if (adv.Stats[k] or 0) > 20 then
						needsScale = true
						break
					end
				end
				if needsScale or isLegacy then
					for _, k in ipairs(keys) do
						local v = adv.Stats[k] or 10
						adv.Stats[k] = if v > 20 then StatCalculator.ToDisplay(v) else math.clamp(v, 1, 20)
					end
					adv.Overall = StatCalculator.CalculateOverall(adv.Stats, adv.ClassId)
				end
			end
			if adv.MentalStats then
				local mKeys = { "Bravery", "Tactics", "Composure" }
				for _, mk in ipairs(mKeys) do
					local mv = adv.MentalStats[mk] or 10
					if mv > 20 then
						adv.MentalStats[mk] = StatCalculator.ToDisplay(mv)
					else
						adv.MentalStats[mk] = math.clamp(mv, 1, 20)
					end
				end
			end
			if adv.JoinedDay == nil then adv.JoinedDay = 1 end
			if adv.Scars == nil then adv.Scars = {} end
			if adv.KillCount == nil then adv.KillCount = 0 end
			if adv.ClutchSaves == nil then adv.ClutchSaves = 0 end
			if adv.Bonds == nil then adv.Bonds = {} end
			if adv.DelvesObserved == nil then adv.DelvesObserved = 2 end
			if adv.MentalRevealStage == nil then adv.MentalRevealStage = 2 end
		end
	end

	-- Migrate item stat bonuses from legacy 1-99 scale down if clearly oversized
	if s.Inventory then
		for _, item in pairs(s.Inventory) do
			if item.StatBonuses then
				for k, v in pairs(item.StatBonuses) do
					if v >= 4 then
						item.StatBonuses[k] = math.clamp(math.floor(v / 3 + 0.5), 1, 3)
					end
				end
			end
		end
	end

	s.SchemaVersion = 2
	CalamityService.RefreshSideContracts(s :: Types.GuildState, false)
	return s :: Types.GuildState
end

function SaveService.LoadGuild(userId: number): Types.GuildState?
	local store = getStore()
	if not store then
		local mem = memoryStore[userId]
		return if mem then SaveService.MigrateState(mem) else nil
	end
	local key = "guild_" .. tostring(userId)
	local ok, data = pcall(function()
		return store:GetAsync(key)
	end)
	if ok and type(data) == "table" then
		local migrated = SaveService.MigrateState(data)
		memoryStore[userId] = migrated
		return migrated
	elseif not ok then
		warn("[SaveService] GetAsync failed for " .. key .. ": " .. tostring(data))
		local mem = memoryStore[userId]
		return if mem then SaveService.MigrateState(mem) else nil
	end
	return nil
end

function SaveService.SaveGuild(userId: number, state: Types.GuildState): boolean
	local clean = sanitize(state)
	memoryStore[userId] = clean
	local store = getStore()
	if not store then
		return true
	end
	local key = "guild_" .. tostring(userId)
	for attempt = 1, 2 do
		local ok, err = pcall(function()
			store:SetAsync(key, clean)
		end)
		if ok then
			return true
		end
		warn(string.format("[SaveService] Save attempt %d failed for %s: %s", attempt, key, tostring(err)))
		task.wait(0.25)
	end
	return false
end

return SaveService

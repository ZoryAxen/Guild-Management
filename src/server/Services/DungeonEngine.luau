--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Types = require(ReplicatedStorage.Shared.Types)
local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local ClassesConfig = require(ReplicatedStorage.Shared.Config.ClassesConfig)
local DungeonsConfig = require(ReplicatedStorage.Shared.Config.DungeonsConfig)
local StatCalculator = require(ReplicatedStorage.Shared.Util.StatCalculator)
local TacticsConfig = require(ReplicatedStorage.Shared.Config.TacticsConfig)
local SkillsConfig = require(ReplicatedStorage.Shared.Config.SkillsConfig)

local AdventurerGenerator = require(script.Parent.AdventurerGenerator)
local FacilityService = require(script.Parent.FacilityService)
local CalamityService = require(script.Parent.CalamityService)
local MarketService = require(script.Parent.MarketService)
local RivalGuildService = require(script.Parent.RivalGuildService)

local DungeonEngine = {}

type LiveSession = {
	ExpeditionId: string,
	Player: Player,
	State: Types.GuildState,
	UserId: number,
	Active: boolean,
	PendingBranch: boolean,
	ChosenBranchId: string?,
	PendingRetreat: boolean,
	PendingConsumable: boolean,
	EnemyHp: number,
	EnemyMaxHp: number,
	EnemyName: string,
	EnemyIsBoss: boolean,
	PartyRuntime: { [string]: {
		Adv: Types.AdventurerData,
		Hp: number,
		MaxHp: number,
		Atk: number,
		Def: number,
		Heal: number,
		Crit: number,
		Passives: { string },
		Alive: boolean,
		Injured: boolean,
		DamageDone: number,
		HealingDone: number,
		TookHit: number,
	} },
}

local liveSessions: { [string]: LiveSession } = {}

local function hasTrait(adv: Types.AdventurerData, traitId: Types.HiddenTraitId): boolean
	return table.find(adv.HiddenTraits, traitId) ~= nil
end

local function hasPassive(passives: { string }, passiveId: string): boolean
	return table.find(passives, passiveId) ~= nil
end

local function appendLog(exp: Types.ExpeditionState, tag: any, text: string)
	table.insert(exp.Log, {
		Timestamp = os.clock(),
		Tag = tag,
		Text = text,
	})
	if #exp.Log > 320 then
		table.remove(exp.Log, 1)
	end
end

local dunefieldTopology: (dungeonDef: Types.DungeonDef) -> { Types.DungeonNode }

local function buildNodeGraph(dungeonDef: Types.DungeonDef): { Types.DungeonNode }
	local nodes: { Types.DungeonNode } = {}
	local topology = dunefieldTopology(dungeonDef)
	if #topology > 0 then
		for _, t in ipairs(topology) do
			table.insert(nodes, {
				Id = t.Id,
				Column = t.Column,
				Row = t.Row,
				Type = t.Type,
				Label = t.Label,
				NextIds = t.NextIds,
				Visited = (t.Type == "Entry"),
				Cleared = (t.Type == "Entry"),
			})
		end
		return nodes
	end
	-- Safe fallback if Topology is ever absent
	nodes = {
		{ Id = "n1", Column = 1, Row = 2, Type = "Entry", Label = "Gate", NextIds = { "n2" }, Visited = true, Cleared = true },
		{ Id = "n2", Column = 2, Row = 2, Type = "Skirmish", Label = "Scout", NextIds = { "n3a", "n3b" }, Visited = false, Cleared = false },
		{ Id = "n3a", Column = 3, Row = 1, Type = "Hazard", Label = "Traps", NextIds = { "n4a" }, Visited = false, Cleared = false },
		{ Id = "n3b", Column = 3, Row = 3, Type = "Treasure", Label = "Vault", NextIds = { "n4b" }, Visited = false, Cleared = false },
		{ Id = "n4a", Column = 4, Row = 1, Type = "Elite", Label = "Elite", NextIds = { "n5" }, Visited = false, Cleared = false },
		{ Id = "n4b", Column = 4, Row = 3, Type = "Skirmish", Label = "Guard", NextIds = { "n5" }, Visited = false, Cleared = false },
		{ Id = "n5", Column = 5, Row = 2, Type = "Boss", Label = if dungeonDef.IsMilestone then "Milestone" else "Boss", NextIds = {}, Visited = false, Cleared = false },
	}
	return nodes
end

dunefieldTopology = function(dungeonDef: Types.DungeonDef): { Types.DungeonNode }
	local topo = (dungeonDef :: any).Topology
	if typeof(topo) ~= "table" or #topo == 0 then
		return {}
	end
	local out: { Types.DungeonNode } = {}
	for _, t in ipairs(topo) do
		table.insert(out, {
			Id = t.Id,
			Column = t.Column,
			Row = t.Row,
			Type = t.Type,
			Label = t.Label,
			NextIds = t.NextIds,
		})
	end
	return out
end

local function findNode(exp: Types.ExpeditionState, nodeId: string): Types.DungeonNode?
	for _, n in ipairs(exp.Nodes) do
		if n.Id == nodeId then
			return n
		end
	end
	return nil
end

local function findBossNode(exp: Types.ExpeditionState): Types.DungeonNode?
	for _, n in ipairs(exp.Nodes) do
		if n.Type == "Boss" then
			return n
		end
	end
	return nil
end

local function pickBranch(nodes: { Types.DungeonNode }, current: Types.DungeonNode, stance: Types.ExpeditionStance): string?
	local nextIds = current.NextIds
	if #nextIds == 0 then
		return nil
	end
	if #nextIds == 1 then
		return nextIds[1]
	end
	local nodeById: { [string]: Types.DungeonNode } = {}
	for _, n in ipairs(nodes) do
		nodeById[n.Id] = n
	end
	local candidates: { string } = {}
	for _, nid in ipairs(nextIds) do
		local n = nodeById[nid]
		if n then table.insert(candidates, nid) end
	end
	if #candidates == 0 then
		return nil
	end
	if stance == "LootFocused" then
		for _, nid in ipairs(candidates) do
			if nodeById[nid].Type == "Treasure" then
				return nid
			end
		end
	elseif stance == "Cautious" then
		for _, nid in ipairs(candidates) do
			local nt = nodeById[nid].Type
			if nt ~= "Hazard" and nt ~= "Elite" then
				return nid
			end
		end
		return candidates[1]
	elseif stance == "Aggressive" then
		for _, nid in ipairs(candidates) do
			local nt = nodeById[nid].Type
			if nt == "Elite" or nt == "Skirmish" then
				return nid
			end
		end
		return candidates[1]
	end
	-- Balanced: varied, prefer non-repeating; just pick first viable non-hazard if possible, else first
	for _, nid in ipairs(candidates) do
		if nodeById[nid].Type ~= "Hazard" then
			return nid
		end
	end
	return candidates[1]
end

local function traverseToBoss(exp: Types.ExpeditionState, stance: Types.ExpeditionStance): { Types.DungeonNode }
	local path: { Types.DungeonNode } = {}
	local currentId = exp.CurrentNodeId or "n1"
	local visited: { [string]: boolean } = {}
	local steps = 0
	while steps < 50 do
		local node = findNode(exp, currentId)
		if not node then
			break
		end
		if visited[node.Id] then
			break
		end
		visited[node.Id] = true
		table.insert(path, node)
		if node.Type == "Boss" then
			break
		end
		local nextId = pickBranch(exp.Nodes, node, stance)
		if not nextId then
			break
		end
		currentId = nextId
		steps += 1
	end
	return path
end

local function countLivingParty(rt: { [string]: any }): number
	local c = 0
	for _, u in pairs(rt) do
		if u.Alive then
			c += 1
		end
	end
	return c
end

local function computeStanceMods(stance: Types.ExpeditionStance): (number, number, number)
	if stance == "Aggressive" then
		return 1.22, 0.86, 1.0
	elseif stance == "Cautious" then
		return 0.86, 1.24, 0.90
	elseif stance == "LootFocused" then
		return 0.92, 0.94, 1.28
	end
	return 1.0, 1.0, 1.0
end

-- ============================================================================
-- Party runtime construction (Point 2 & 3)
-- ============================================================================

local function isFrontlineClass(classId: Types.AdventurerClass): boolean
	return classId == "Tank" or classId == "Warrior"
end

local function sanitizeFormation(
	state: Types.GuildState,
	partyIds: { string },
	rawFormation: { [string]: Types.FormationRow }?
): { [string]: Types.FormationRow }
	local out: { [string]: Types.FormationRow } = {}
	local frontCount = 0
	local backCount = 0
	local maxFront = GameConfig.MAX_FRONTLINE
	local maxBack = GameConfig.MAX_BACKLINE
	-- First honor explicit valid requests respecting 2 Front / 2 Back
	if rawFormation then
		for _, id in ipairs(partyIds) do
			local req = rawFormation[id]
			if req == "Front" and frontCount < maxFront then
				out[id] = "Front"
				frontCount += 1
			elseif req == "Back" and backCount < maxBack then
				out[id] = "Back"
				backCount += 1
			end
		end
	end
	-- Auto-fill remaining heroes by class affinity
	for _, id in ipairs(partyIds) do
		if not out[id] then
			local adv = state.Roster[id]
			local preferFront = adv and isFrontlineClass(adv.ClassId)
			if preferFront and frontCount < maxFront then
				out[id] = "Front"
				frontCount += 1
			elseif backCount < maxBack then
				out[id] = "Back"
				backCount += 1
			elseif frontCount < maxFront then
				out[id] = "Front"
				frontCount += 1
			else
				out[id] = "Back"
				backCount += 1
			end
		end
	end
	return out
end

local function createPartyRuntime(state: Types.GuildState, partyIds: { string }, exp: Types.ExpeditionState): { [string]: any }
	local rt: { [string]: any } = {}
	local mods = FacilityService.GetGuildModifiers(state)
	local unitPlans = (exp.Tactics :: any).UnitPlans
	local formation = sanitizeFormation(state, partyIds, exp.Tactics.Formation)
	local relayHpMap = if exp.ContextKind == "CalamityStage2" and state.Calamity and state.Calamity.Relay then state.Calamity.Relay.Stage1HpMap else nil
	for _, id in ipairs(partyIds) do
		local adv = state.Roster[id]
		if adv and not adv.IsDead then
			local combat = StatCalculator.CalculateUnitCombatPower(adv, state.Inventory)
			local effStats, passives = StatCalculator.CalculateEffectiveStats(adv, state.Inventory)
			local rawPlan = (unitPlans and unitPlans[id]) or nil
			local plan = TacticsConfig.SanitizeUnitPlan(adv.ClassId, rawPlan)
			local roleDef = TacticsConfig.GetRoleDef(plan.RoleId)
			if not roleDef then
				roleDef = TacticsConfig.GetDefaultRoleForClass(adv.ClassId)
			end
			local availSkills: { string } = {}
			for _, s in ipairs(adv.ActiveSkills) do
				table.insert(availSkills, s)
			end
			if adv.LegendarySkill then
				table.insert(availSkills, adv.LegendarySkill)
			end
			local row: Types.FormationRow = formation[id] or "Back"
			local resRegen = 10 + math.floor((adv.Stats.WIS + adv.Stats.INT) * 0.40) + (roleDef.ResourceRegenBonus or 0)
			local startHp = combat.MaxHp
			if relayHpMap and relayHpMap[id] then
				startHp = math.clamp(relayHpMap[id], math.max(1, math.floor(combat.MaxHp * 0.25)), combat.MaxHp)
			end
			rt[id] = {
				Id = id,
				Adv = adv,
				Formation = row,
				Bravery = adv.MentalStats.Bravery,
				TacticsStat = adv.MentalStats.Tactics,
				Composure = adv.MentalStats.Composure,
				Wisdom = effStats.WIS,
				DeathSaveBonus = mods.DeathSaveBonus,
				LastStandUsed = false,
				ClutchSaved = false,
				Incapacitated = false,
				Dead = false,
				Hp = startHp,
				MaxHp = combat.MaxHp,
				Atk = combat.Atk,
				Def = combat.Def,
				Crit = combat.CritChance,
				HealPower = combat.Heal,
				Passives = passives,
				Alive = true,
				Injured = false,
				Died = false,
				Revived = false,
				Ward = 0,
				DamageDone = 0,
				HealingDone = 0,
				TookHit = 0,
				DamageTaken = 0,
				DamageMitigated = 0,
				EffectiveHealing = 0,
				Overhealing = 0,
				SkillsCast = 0,
				Kills = 0,
				Interrupts = 0,
				TotalRounds = 0,
				CauseOfDown = nil,
				HazardDamageTaken = 0,
				Plan = plan,
				RoleDef = roleDef,
				Resource = 100,
				MaxResource = 100,
				ResourceRegen = resRegen,
				Shield = 0,
				Cooldowns = {},
				Buffs = {},
				AvailableSkills = availSkills,
			}
		end
	end
	return rt
end

-- ============================================================================
-- Enemy construction (Point 4)
-- ============================================================================

local function makeEnemy(tpl: any, tierScale: number, isBoss: boolean, bossMechanic: any?): any
	local hpMult = isBoss and 2.6 or (tpl.HpMult or 1.0)
	local atkMult = isBoss and 2.0 or (tpl.AtkMult or 1.0)
	local hp = math.floor(85 * hpMult * tierScale)
	local atk = math.floor(12 * atkMult * tierScale)
	local def = math.floor(8 * (tpl.DefMult or 1.0) * tierScale)
	return {
		Id = string.format("enemy_%d", math.random(10000, 99999)),
		Name = tpl.Name,
		Archetype = tpl.Archetype,
		Hp = hp,
		MaxHp = hp,
		Atk = atk,
		Def = def,
		IsBoss = isBoss,
		Alive = true,
		Debuffs = {},
		ChargeCounter = 0,
		Charging = false,
		ChargeName = tpl.ChargeName or nil,
		ChargeMult = isBoss and (bossMechanic and bossMechanic.DamageMult or 1.6) or 1.0,
		ChargeAoE = isBoss and (bossMechanic and bossMechanic.IsAoE or false) or false,
		ChargeInterruptible = isBoss and (bossMechanic and bossMechanic.Interruptible ~= false) or (tpl.CanCharge == true),
		ChargeCadence = isBoss and (bossMechanic and bossMechanic.ChargeEveryRounds or 4) or 0,
	}
end

local function buildRoomEnemies(dungeonDef: Types.DungeonDef, nodeType: string, tierScale: number): { any }
	local enemies: { any } = {}
	local scouting = dungeonDef.Scouting
	local templates = scouting and scouting.Enemies or {}
	local bossMechanic = scouting and scouting.BossMechanic or nil

	if nodeType == "Skirmish" then
		local count = math.random(2, 3)
		for _ = 1, count do
			local tpl = templates[math.random(1, #templates)]
			table.insert(enemies, makeEnemy(tpl, tierScale, false, nil))
		end
	elseif nodeType == "Elite" then
		local leader = templates[math.random(1, #templates)]
		table.insert(enemies, makeEnemy(leader, tierScale, true, nil))
		for _ = 1, math.random(1, 2) do
			local tpl = templates[math.random(1, #templates)]
			table.insert(enemies, makeEnemy(tpl, tierScale, false, nil))
		end
	elseif nodeType == "Boss" then
		table.insert(enemies, makeEnemy({ Name = dungeonDef.BossName, Archetype = "Boss", HpMult = 1.0, AtkMult = 1.0, DefMult = 1.0, CanCharge = true, ChargeName = bossMechanic and bossMechanic.TelegraphName or "Unknown Strike" }, tierScale, true, bossMechanic))
		if dungeonDef.Tier >= 3 or dungeonDef.IsMilestone then
			local tpl = templates[math.random(1, #templates)]
			table.insert(enemies, makeEnemy(tpl, tierScale, false, nil))
		end
	end
	return enemies
end

-- ============================================================================
-- Combat helpers
-- ============================================================================

local function lowestHpAlly(unit: any, rt: { [string]: any }): any?
	local best: any = nil
	for _, ally in pairs(rt) do
		if ally.Alive and ally.Id ~= unit.Id and (not best or ally.Hp < best.Hp) then
			best = ally
		end
	end
	return best
end

local function findChargingInterruptible(enemies: { any }): any?
	for _, e in ipairs(enemies) do
		if e.Alive and e.Charging and e.ChargeInterruptible then
			return e
		end
	end
	return nil
end

local function findReadySkill(unit: any, skillName: string): any?
	local def = SkillsConfig.GetSkillDef(skillName)
	if not def then
		return nil
	end
	if (unit.Cooldowns :: any)[skillName] and (unit.Cooldowns :: any)[skillName] > 0 then
		return nil
	end
	if unit.Resource < def.ResourceCost then
		return nil
	end
	return def
end

local function findReadyHealShieldSkill(unit: any): any?
	for _, name in ipairs(unit.AvailableSkills) do
		local def = SkillsConfig.GetSkillDef(name)
		if def and (def.Category == "Heal" or def.Category == "Shield") then
			local ready = findReadySkill(unit, name)
			if ready then
				return ready
			end
		end
	end
	return nil
end

local function findReadyGuardShieldSkill(unit: any): any?
	for _, name in ipairs(unit.AvailableSkills) do
		local def = SkillsConfig.GetSkillDef(name)
		if def and (def.Category == "Guard" or def.Category == "Shield") then
			local ready = findReadySkill(unit, name)
			if ready then
				return ready
			end
		end
	end
	return nil
end

local function findReadyInterruptSkill(unit: any): any?
	for _, name in ipairs(unit.AvailableSkills) do
		local def = SkillsConfig.GetSkillDef(name)
		if def and def.Category == "Interrupt" then
			local ready = findReadySkill(unit, name)
			if ready then
				return ready
			end
		end
	end
	return nil
end

local function selectTarget(unit: any, enemies: { any }, isBossRoom: boolean, executeGambit: boolean): any?
	local alive: { any } = {}
	for _, e in ipairs(enemies) do
		if e.Alive then
			table.insert(alive, e)
		end
	end
	if #alive == 0 then
		return nil
	end
	-- ExecuteLowHp gambit: prioritize enemies < 40% HP
	if executeGambit then
		for _, e in ipairs(alive) do
			if e.Hp <= e.MaxHp * 0.40 then
				return e
			end
		end
	end
	local priority = unit.Plan.TargetPriority
	if priority == "Boss" then
		for _, e in ipairs(alive) do
			if e.IsBoss then
				return e
			end
		end
		return alive[1]
	elseif priority == "Backline" then
		for _, e in ipairs(alive) do
			if e.Archetype ~= "Brute" and e.Archetype ~= "Boss" then
				return e
			end
		end
		return alive[1]
	elseif priority == "Frontline" then
		for _, e in ipairs(alive) do
			if e.Archetype == "Brute" or e.Archetype == "Boss" then
				return e
			end
		end
		return alive[1]
	elseif priority == "LowestHp" then
		local best = alive[1]
		for _, e in ipairs(alive) do
			if e.Hp < best.Hp then
				best = e
			end
		end
		return best
	end
	-- RoleDefault
	local defPriority = unit.RoleDef.DefaultPriority or "RoleDefault"
	if defPriority ~= "RoleDefault" then
		local t = { _priority = defPriority }
		local dummyUnit = { Plan = { TargetPriority = defPriority }, RoleDef = unit.RoleDef }
		local r = selectTarget(dummyUnit, alive, isBossRoom, false)
		if r then return r end
	end
	return alive[1]
end

local function applyMitigation(unit: any, rawDmg: number): number
	local dmg = rawDmg
	-- Shield absorbs first
	if unit.Shield and unit.Shield > 0 then
		local absorb = math.min(unit.Shield, dmg)
		unit.Shield -= absorb
		dmg -= absorb
		unit.DamageMitigated += absorb
	end
	-- DefUp / Guard mitigation
	local mit = 0
	if unit.Buffs.DefUp then
		mit += 0.25
	end
	if unit.Buffs.Guard then
		mit += 0.20
	end
	mit += (unit.RoleDef.MitigationBonus or 0)
	if unit.Formation == "Front" and unit.Adv and isFrontlineClass(unit.Adv.ClassId) then
		mit += 0.12
	end
	if mit > 0 then
		local reduced = math.floor(dmg * mit)
		dmg = math.max(1, dmg - reduced)
		unit.DamageMitigated += reduced
	end
	-- Flat Def reduction
	dmg = math.max(1, dmg - math.floor(unit.Def * 0.45))
	return dmg
end

local function dealDamageToEnemy(enemy: any, dmg: number): (boolean, number)
	-- enemy debuffs reduce
	local d = dmg
	if enemy.Debuffs.ArmorBreak then
		d = math.floor(d * 1.25)
		enemy.Debuffs.ArmorBreak -= 1
		if enemy.Debuffs.ArmorBreak <= 0 then enemy.Debuffs.ArmorBreak = nil end
	end
	local prevHp = enemy.Hp
	enemy.Hp = math.max(0, enemy.Hp - d)
	local actualDealt = math.max(0, prevHp - enemy.Hp)
	if enemy.Hp <= 0 then
		enemy.Hp = 0
		enemy.Alive = false
		return true, actualDealt
	end
	return false, actualDealt
end

local function dealDamageToUnit(unit: any, rawDmg: number, sourceName: string, logFn: any?): boolean
	local dmg = applyMitigation(unit, rawDmg)
	unit.Hp = math.max(0, unit.Hp - dmg)
	unit.DamageTaken += dmg
	unit.TookHit += dmg
	if unit.Hp <= 0 then
		-- High Bravery Last Stand (exact 1-20 scale: >= 15 triggers once per delve)
		local bravery = unit.Bravery or (unit.Adv and unit.Adv.MentalStats.Bravery) or 10
		if bravery >= 15 and not unit.LastStandUsed then
			local lastStandChance = 0.35 + (bravery - 15) * 0.075
			if math.random() < lastStandChance then
				unit.Hp = 1
				unit.LastStandUsed = true
				unit.ClutchSaved = true
				if logFn then
					logFn("BRAVERY", string.format("[BRAVERY] %s (Bravery %d/20) defied death through sheer will — clinging to 1 HP!", unit.Adv.Name, bravery))
				end
				return false
			end
		end
		-- ReviveOnce artifact passive (e.g. Phoenix Feather)
		if hasPassive(unit.Passives or {}, "ReviveOnce") and not unit.Revived then
			unit.Revived = true
			unit.ClutchSaved = true
			unit.Hp = math.max(1, math.floor(unit.MaxHp * 0.45))
			if logFn then
				logFn("HEAL", string.format("%s's Phoenix Feather ignited, restoring them to %d HP!", unit.Adv.Name, unit.Hp))
			end
			return false
		end

		-- Incapacitated at 0 HP -> Roll Deathblow Save (Bravery 1-20 + Infirmary/Physician + Frontline Tank/Warrior bonus)
		unit.Hp = 0
		unit.Alive = false
		unit.CauseOfDown = "Felled by " .. sourceName
		local deathSaveBonus = unit.DeathSaveBonus or 0
		local frontBonus = if unit.Formation == "Front" and unit.Adv and isFrontlineClass(unit.Adv.ClassId) then 0.08 else 0
		local saveChance = math.clamp(0.42 + (bravery / 20) * 0.40 + deathSaveBonus + frontBonus, 0.25, 0.92)
		if unit.Adv and unit.Adv.IsMercenary then
			saveChance = 1.0
		end
		if math.random() < saveChance then
			unit.Incapacitated = true
			unit.Injured = true
			unit.ClutchSaved = true
			if logFn then
				logFn("DEATHBLOW", string.format("[DEATHBLOW] %s dropped to 0 HP — PASSED save (Bravery %d/20)! Incapacitated for rest of run.", unit.Adv.Name, bravery))
			end
		else
			unit.Died = true
			unit.Dead = true
			if logFn then
				logFn("DEATH", string.format("[PERMADEATH] %s FAILED Deathblow Save (Bravery %d/20) and perished against %s!", unit.Adv.Name, bravery, sourceName))
			end
		end
		return true
	end
	return false
end

local function healUnit(unit: any, target: any, healAmount: number, logFn: any, tag: string)
	local missing = target.MaxHp - target.Hp
	local actual = math.min(healAmount, missing)
	local over = math.max(0, healAmount - missing)
	target.Hp = math.min(target.MaxHp, target.Hp + actual)
	target.HealingDone += actual
	unit.EffectiveHealing += actual
	unit.Overhealing += over
	logFn(tag, string.format("%s heals %s for %d%s.", unit.Adv.Name, target.Adv.Name, actual, over > 0 and (" (+" .. over .. " overheal)") or ""))
end

local function grantShield(unit: any, target: any, shieldPct: number, logFn: any, tag: string)
	local shieldAmt = math.floor(target.MaxHp * shieldPct)
	target.Shield += shieldAmt
	logFn(tag, string.format("%s shields %s (+%d).", unit.Adv.Name, target.Adv.Name, shieldAmt))
end

local function applyBuff(unit: any, target: any, buffType: string, duration: number, logFn: any, tag: string)
	target.Buffs[buffType] = duration
	logFn(tag, string.format("%s applies %s to %s for %d round(s).", unit.Adv.Name, buffType, target.Adv.Name, duration))
end

local function applyEnemyDebuff(enemy: any, debuffType: string, duration: number, logFn: any, tag: string, sourceName: string)
	enemy.Debuffs[debuffType] = duration
	logFn(tag, string.format("%s applies %s to %s (%d round(s)).", sourceName, debuffType, enemy.Name, duration))
end

local function getUnitDmgMultiplier(unit: any, ctx: any): number
	local mult = (unit.RoleDef and unit.RoleDef.AtkMult) or 1.0
	if unit.Buffs and unit.Buffs.AtkUp then
		mult *= 1.18
	end
	if ctx and ctx.isBossRoom then
		if hasTrait(unit.Adv, "BigGame") then
			mult *= 1.12
		end
		if hasTrait(unit.Adv, "Choker") then
			mult *= 0.90
		end
		if hasPassive(unit.Passives, "ApexPower") then
			mult *= 1.12
		end
	end
	return mult
end

local function pickLivingEnemy(enemies: { any }): any?
	for _, e in ipairs(enemies) do
		if e.Alive then
			return e
		end
	end
	return nil
end

local function pickLowestHpLivingAlly(unit: any, rt: { [string]: any }): any
	local best: any = nil
	for _, ally in pairs(rt) do
		if ally.Alive and (not best or (ally.Hp / ally.MaxHp) < (best.Hp / best.MaxHp)) then
			best = ally
		end
	end
	return best or unit
end

local function castSkill(unit: any, skillDef: any, target: any, enemies: { any }, ctx: any, logFn: any): boolean
	local tempoMult = 1.0
	local extraCost = 0
	if (unit.Plan :: any).SkillTempo == "Unleash" then
		tempoMult = 1.08
		extraCost = 5
	end
	local totalCost = skillDef.ResourceCost + extraCost
	-- Backline non-frontline class role bonus: +10% mana/resource efficiency
	if unit.Formation == "Back" and unit.Adv and not isFrontlineClass(unit.Adv.ClassId) then
		totalCost = math.max(0, math.floor(totalCost * 0.90))
	end
	-- Core WIS stat-triggered combat events (exact 1-20 scale)
	local wis = unit.Wisdom or (unit.Adv and unit.Adv.Stats.WIS) or 10
	if wis >= 14 and totalCost > 0 and math.random() < 0.22 then
		totalCost = 0
		logFn("WISDOM", string.format("[WISDOM] %s (WIS %d/20) channeled Arcane Clarity — 0 resource spent!", unit.Adv.Name, wis))
	elseif wis <= 8 and totalCost > 0 and math.random() < 0.18 then
		totalCost += 10
		logFn("WISDOM", string.format("[WISDOM] %s (WIS %d/20) overextended focus — +10 extra resource burned!", unit.Adv.Name, wis))
	end
	if unit.Resource < totalCost then
		return false
	end
	unit.Resource -= totalCost
	unit.Cooldowns[skillDef.Name] = skillDef.Cooldown
	unit.SkillsCast += 1
	local isBurst = skillDef.IsBurst or false
	local isLegendary = skillDef.IsLegendary or false
	local logTag = if isLegendary then "LEGENDARY" elseif isBurst then "BURST" else "SKILL"
	local hits = math.max(1, skillDef.Hits or 1)
	local critChance = (unit.Crit or 0) + ((unit.RoleDef and unit.RoleDef.CritBonus) or 0)
	local rt = (ctx and ctx.rt) or { [unit.Id or "self"] = unit }

	local function enemyDiedCallback(e: any)
		unit.Kills += 1
		if hasPassive(unit.Passives, "Soulburn") then
			unit.Resource = math.min(unit.MaxResource, unit.Resource + 10)
		end
	end

	local function applySkillHit(e: any): (number, boolean)
		local isCrit = math.random() < critChance
		local dmgMult = getUnitDmgMultiplier(unit, ctx) * tempoMult
		local rawDmg = math.max(5, math.floor(unit.Atk * dmgMult * (skillDef.PowerMult or 1.0) * (if isCrit then 1.5 else 1.0)))
		local killed, dealt = dealDamageToEnemy(e, rawDmg)
		unit.DamageDone += dealt
		if killed then
			enemyDiedCallback(e)
		end
		return dealt, isCrit
	end

	local function resolveAllyTarget(): any
		if target and target.Adv and target.Alive then
			return target
		end
		return pickLowestHpLivingAlly(unit, rt)
	end

	local function resolveEnemyTarget(): any?
		if target and target.Debuffs and target.Alive then
			return target
		end
		return pickLivingEnemy(enemies)
	end

	if skillDef.Category == "Attack" then
		local enemyTarget = resolveEnemyTarget()
		if not enemyTarget then return false end
		local totalDealt = 0
		local anyCrit = false
		for _ = 1, hits do
			if not enemyTarget.Alive then break end
			local dealt, isCrit = applySkillHit(enemyTarget)
			totalDealt += dealt
			if isCrit then anyCrit = true end
		end
		logFn(logTag, string.format("%s casts %s on %s for %d%s.", unit.Adv.Name, skillDef.Name, enemyTarget.Name, totalDealt, if anyCrit then "!" else ""))
		if skillDef.DebuffType and enemyTarget.Alive then
			applyEnemyDebuff(enemyTarget, skillDef.DebuffType, skillDef.Duration or 2, logFn, logTag, unit.Adv.Name)
		end
	elseif skillDef.Category == "AoE" then
		local total = 0
		for _, e in ipairs(enemies) do
			if e.Alive then
				for _ = 1, hits do
					if not e.Alive then break end
					local dealt = applySkillHit(e)
					total += dealt
				end
				if skillDef.DebuffType and e.Alive then
					applyEnemyDebuff(e, skillDef.DebuffType, skillDef.Duration or 2, logFn, logTag, unit.Adv.Name)
				end
			end
		end
		logFn(logTag, string.format("%s casts %s (AoE) for %d total damage.", unit.Adv.Name, skillDef.Name, total))
	elseif skillDef.Category == "Heal" then
		local healPct = skillDef.HealPct or 0.20
		local baseHeal = math.max(unit.HealPower or 0, math.floor(unit.MaxHp * 0.12))
		local healAmount = math.max(10, math.floor((baseHeal * 0.8 + unit.MaxHp * healPct * 0.65) * ((unit.RoleDef and unit.RoleDef.HealMult) or 1.0) * tempoMult))
		if skillDef.IsAoE then
			for _, ally in pairs(rt) do
				if ally.Alive then
					healUnit(unit, ally, healAmount, logFn, logTag)
				end
			end
		else
			healUnit(unit, resolveAllyTarget(), healAmount, logFn, logTag)
		end
	elseif skillDef.Category == "Shield" then
		local shieldPct = skillDef.ShieldPct or 0.18
		if skillDef.IsAoE then
			for _, ally in pairs(rt) do
				if ally.Alive then
					grantShield(unit, ally, shieldPct, logFn, logTag)
				end
			end
		else
			grantShield(unit, resolveAllyTarget(), shieldPct, logFn, logTag)
		end
	elseif skillDef.Category == "Buff" then
		local targets: { any } = {}
		if skillDef.IsAoE then
			for _, ally in pairs(rt) do
				if ally.Alive then table.insert(targets, ally) end
			end
		else
			table.insert(targets, resolveAllyTarget())
		end
		for _, ally in ipairs(targets) do
			if skillDef.BuffType then
				applyBuff(unit, ally, skillDef.BuffType, skillDef.Duration or 3, logFn, logTag)
			end
			if skillDef.HealPct and skillDef.HealPct > 0 then
				local healAmount = math.max(8, math.floor(math.max(unit.HealPower or 0, unit.MaxHp * 0.12) * (0.5 + skillDef.HealPct) * tempoMult))
				healUnit(unit, ally, healAmount, logFn, logTag)
			end
		end
	elseif skillDef.Category == "Debuff" then
		local enemyTarget = resolveEnemyTarget()
		if not enemyTarget then return false end
		if skillDef.DebuffType then
			applyEnemyDebuff(enemyTarget, skillDef.DebuffType, skillDef.Duration or 2, logFn, logTag, unit.Adv.Name)
		end
		local totalDealt = 0
		for _ = 1, hits do
			if not enemyTarget.Alive then break end
			local dealt = applySkillHit(enemyTarget)
			totalDealt += dealt
		end
		logFn(logTag, string.format("%s casts %s on %s for %d.", unit.Adv.Name, skillDef.Name, enemyTarget.Name, totalDealt))
	elseif skillDef.Category == "Interrupt" then
		local targets: { any } = {}
		if skillDef.IsAoE then
			for _, e in ipairs(enemies) do
				if e.Alive then table.insert(targets, e) end
			end
		else
			local enemyTarget = resolveEnemyTarget()
			if not enemyTarget then return false end
			table.insert(targets, enemyTarget)
		end
		local totalDealt = 0
		for _, e in ipairs(targets) do
			if e.Charging and e.ChargeInterruptible then
				e.Charging = false
				e.ChargeCounter = 0
				unit.Interrupts += 1
				logFn("INTERRUPT", string.format("[INTERRUPT] %s disrupted %s's %s!", unit.Adv.Name, e.Name, e.ChargeName or "charge"))
			end
			local dealt = applySkillHit(e)
			totalDealt += dealt
		end
		logFn(logTag, string.format("%s casts %s%s for %d.", unit.Adv.Name, skillDef.Name, if skillDef.IsAoE then " (AoE)" else "", totalDealt))
	elseif skillDef.Category == "Guard" then
		local allyTarget = resolveAllyTarget()
		applyBuff(unit, unit, "Taunt", skillDef.Duration or 2, logFn, logTag)
		if skillDef.BuffType then
			applyBuff(unit, allyTarget, skillDef.BuffType, skillDef.Duration or 3, logFn, logTag)
		else
			applyBuff(unit, allyTarget, "Guard", skillDef.Duration or 2, logFn, logTag)
		end
		if skillDef.ShieldPct and skillDef.ShieldPct > 0 then
			grantShield(unit, allyTarget, skillDef.ShieldPct, logFn, logTag)
		end
		if (skillDef.PowerMult or 0) > 0 then
			local enemyTarget = pickLivingEnemy(enemies)
			if enemyTarget then
				local dealt = applySkillHit(enemyTarget)
				logFn(logTag, string.format("%s guards %s and counters %s for %d.", unit.Adv.Name, allyTarget.Adv.Name, enemyTarget.Name, dealt))
			end
		end
	end
	return true
end

local function basicAttack(unit: any, target: any, atkMod: number, ctx: any, logFn: any): boolean
	if not target or not target.Alive then return false end
	local dmgMult = getUnitDmgMultiplier(unit, ctx) * atkMod
	local critChance = (unit.Crit or 0) + ((unit.RoleDef and unit.RoleDef.CritBonus) or 0)
	local crit = math.random() < critChance
	local dmg = math.max(5, math.floor(unit.Atk * dmgMult * (if crit then 1.65 else 1.0)))
	local killed, dealt = dealDamageToEnemy(target, dmg)
	unit.DamageDone += dealt
	unit.Resource = math.min(unit.MaxResource, unit.Resource + 12)
	logFn(if crit then "CRIT" else "ATK", string.format("%s strikes %s for %d%s.", unit.Adv.Name, target.Name, dealt, if crit then "!" else ""))
	if killed then
		unit.Kills += 1
		if hasPassive(unit.Passives, "Soulburn") then
			unit.Resource = math.min(unit.MaxResource, unit.Resource + 10)
		end
	end
	return killed
end

-- ============================================================================
-- Unified tactical round stepper (Point 4, used by Auto and Live)
-- ============================================================================

type StepContext = {
	exp: Types.ExpeditionState,
	dungeonDef: Types.DungeonDef,
	rt: { [string]: any },
	enemies: { any },
	logFn: any,
	isBossOrElite: boolean,
	isBossRoom: boolean,
	stanceMods: { number },
	roundNum: number,
}

local function evaluateHeroStatTriggers(u: any, enemies: { any }, ctx: any, logFn: any): (boolean, boolean)
	-- returns (skipTurn, misreadTarget) — exact 1-20 scale
	local bravery = u.Bravery or (u.Adv and u.Adv.MentalStats.Bravery) or 10
	local tactics = u.TacticsStat or (u.Adv and u.Adv.MentalStats.Tactics) or 10
	local composure = u.Composure or (u.Adv and u.Adv.MentalStats.Composure) or 10

	-- Composure cascade check when an ally has fallen or is incapacitated
	local anyAllyDown = false
	if ctx and ctx.rt then
		for _, other in pairs(ctx.rt) do
			if other ~= u and (other.Died or other.Incapacitated) then
				anyAllyDown = true
				break
			end
		end
	end
	if anyAllyDown then
		if composure <= 8 and math.random() < 0.24 then
			logFn("COMPOSURE", string.format("[COMPOSURE] %s (Composure %d/20) was shaken by a fallen ally and hesitated!", u.Adv.Name, composure))
			return true, false
		elseif composure >= 15 and math.random() < 0.22 then
			u.Buffs.DefUp = math.max(u.Buffs.DefUp or 0, 2)
			logFn("COMPOSURE", string.format("[COMPOSURE] %s (Composure %d/20) steadied the line despite casualties (+Def)!", u.Adv.Name, composure))
		end
	end

	-- Bravery: Low in tough fights -> Falter (skip turn); High when low HP -> Battle Rally
	local isTough = ctx.isBossOrElite or (u.Hp < u.MaxHp * 0.60)
	if bravery <= 8 and isTough and math.random() < 0.22 then
		logFn("BRAVERY", string.format("[BRAVERY] %s (Bravery %d/20) faltered in fear and skipped their turn!", u.Adv.Name, bravery))
		return true, false
	elseif bravery >= 15 and u.Hp < u.MaxHp * 0.45 and math.random() < 0.25 then
		u.Buffs.AtkUp = math.max(u.Buffs.AtkUp or 0, 2)
		logFn("BRAVERY", string.format("[BRAVERY] %s (Bravery %d/20) rallied with fierce resolve (+18%% Atk)!", u.Adv.Name, bravery))
	end

	-- Tactics: High -> spot weakpoint (ArmorBreak / disrupt); Low -> misread enemy line
	local misread = false
	if tactics >= 15 and math.random() < 0.22 then
		local livingEnemy = pickLivingEnemy(enemies)
		if livingEnemy then
			livingEnemy.Debuffs.ArmorBreak = math.max(livingEnemy.Debuffs.ArmorBreak or 0, 2)
			logFn("TACTICS", string.format("[TACTICS] %s (Tactics %d/20) spotted a weakpoint on %s — ArmorBreak!", u.Adv.Name, tactics, livingEnemy.Name))
		end
	elseif tactics <= 8 and math.random() < 0.18 then
		misread = true
		logFn("TACTICS", string.format("[TACTICS] %s (Tactics %d/20) misread the enemy line — erratic targeting!", u.Adv.Name, tactics))
	end

	return false, misread
end

local function tickCombatRoundStart(rt: { [string]: any }, enemies: { any }): { any }
	local livingOrder: { any } = {}
	for _, u in pairs(rt) do
		if u.Alive then
			u.TotalRounds = (u.TotalRounds or 0) + 1
			u.Resource = math.min(u.MaxResource, u.Resource + u.ResourceRegen + (u.Buffs.ManaRegen and 5 or 0))
			for k, v in pairs((u.Cooldowns :: any)) do
				if v > 1 then
					(u.Cooldowns :: any)[k] = v - 1
				else
					(u.Cooldowns :: any)[k] = nil
				end
			end
			for k, v in pairs((u.Buffs :: any)) do
				if v > 1 then
					(u.Buffs :: any)[k] = v - 1
				else
					(u.Buffs :: any)[k] = nil
				end
			end
			table.insert(livingOrder, u)
		end
	end
	for _, e in ipairs(enemies) do
		if e.Alive then
			if not e.Debuffs.Chill then
				e.ChargeCounter += 1
			else
				e.Debuffs.Chill -= 1
				if e.Debuffs.Chill <= 0 then e.Debuffs.Chill = nil end
			end
			if e.Debuffs.Bleed then
				local bleedDmg = math.max(1, math.floor(e.MaxHp * 0.06))
				e.Hp = math.max(0, e.Hp - bleedDmg)
				if e.Hp <= 0 then
					e.Hp = 0
					e.Alive = false
				end
				e.Debuffs.Bleed -= 1
				if e.Debuffs.Bleed <= 0 then
					e.Debuffs.Bleed = nil
				end
			end
		end
	end
	return livingOrder
end

local function runEnemyTurnPhase(
	rt: { [string]: any },
	enemies: { any },
	defMod: number,
	logFn: any,
	onEnemyAct: ((anim: any) -> boolean)?
): boolean
	for _, e in ipairs(enemies) do
		if not e.Alive then continue end
		local living: { any } = {}
		for _, u in pairs(rt) do
			if u.Alive then table.insert(living, u) end
		end
		if #living == 0 then
			return true
		end

		local anim: any = nil

		if e.Charging then
			-- Unleash telegraphed strike
			local dmgMult = e.ChargeMult
			local isAoE = e.ChargeAoE
			if isAoE then
				for _, u in ipairs(living) do
					local rawDmg = math.floor(e.Atk * dmgMult * (0.9 + math.random() * 0.3))
					dealDamageToUnit(u, rawDmg, e.Name, logFn)
				end
				logFn("BOSS", string.format("[BOSS] %s unleashes %s (AoE) on the party!", e.Name, e.ChargeName or "charge"))
				anim = { ActorId = e.Id, Kind = "EnemyHit", Text = e.ChargeName or "AoE" }
			else
				-- Frontline screening for single-target charge
				local frontLiving: { any } = {}
				for _, u in ipairs(living) do
					if u.Formation == "Front" then table.insert(frontLiving, u) end
				end
				local pool = if #frontLiving > 0 then frontLiving else living
				table.sort(pool, function(a, b)
					local aW = (a.RoleDef.ThreatWeight or 1.0) * (if a.Formation == "Front" and isFrontlineClass(a.Adv.ClassId) then 1.5 else 1.0)
					local bW = (b.RoleDef.ThreatWeight or 1.0) * (if b.Formation == "Front" and isFrontlineClass(b.Adv.ClassId) then 1.5 else 1.0)
					return aW > bW
				end)
				local target = pool[1]
				local rawDmg = math.floor(e.Atk * dmgMult * (0.9 + math.random() * 0.3))
				dealDamageToUnit(target, rawDmg, e.Name, logFn)
				logFn("BOSS", string.format("[BOSS] %s unleashes %s on %s for heavy damage!", e.Name, e.ChargeName or "charge", target.Adv.Name))
				anim = { ActorId = e.Id, TargetId = target.Id, Kind = "EnemyHit", Text = e.ChargeName or "BLAST" }
			end
			e.Charging = false
			e.ChargeCounter = 0
		else
			-- Begin charge if cadence reached (Boss or CanCharge caster)
			local shouldCharge = false
			if e.IsBoss and e.ChargeCadence and e.ChargeCadence > 0 then
				if e.ChargeCounter >= e.ChargeCadence then
					shouldCharge = true
				end
			elseif e.ChargeInterruptible and e.ChargeCounter >= 3 then
				shouldCharge = true
			end
			if shouldCharge then
				e.Charging = true
				e.ChargeCounter = 0
				local interruptibleText = e.ChargeInterruptible and " (Interruptible)" or " (Uninterruptible — raise Shields!)"
				logFn("BOSS", string.format("[BOSS] %s begins charging %s!%s", e.Name, e.ChargeName or "devastating strike", interruptibleText))
				anim = { ActorId = e.Id, Kind = "StatEvent", Text = "CHARGING!" }
			else
				-- Archetype-targeted basic attack with 2-Frontline screening
				local archetype = e.Archetype
				local target: any = nil
				local frontLiving: { any } = {}
				for _, u in ipairs(living) do
					if u.Formation == "Front" then table.insert(frontLiving, u) end
				end
				local screenedPool = if #frontLiving > 0 then frontLiving else living

				if archetype == "Brute" or archetype == "Boss" then
					table.sort(screenedPool, function(a, b)
						local aW = (a.RoleDef.ThreatWeight or 1.0) * (if a.Formation == "Front" and isFrontlineClass(a.Adv.ClassId) then 1.5 else 1.0)
						local bW = (b.RoleDef.ThreatWeight or 1.0) * (if b.Formation == "Front" and isFrontlineClass(b.Adv.ClassId) then 1.5 else 1.0)
						return aW > bW
					end)
					target = screenedPool[1]
				elseif archetype == "Flanker" then
					-- target lowest-Def / backline unless a living ally has Taunt/Guard/Bulwark/Bodyguard role
					local guardian: any = nil
					for _, u in ipairs(living) do
						if u.Buffs.Taunt or u.Buffs.Guard or u.RoleDef.Id == "tank_bulwark" or u.RoleDef.Id == "war_bodyguard" or u.RoleDef.Id == "sum_packmaster" then
							guardian = u
							break
						end
					end
					if guardian then
						target = guardian
						local rawDmg = math.floor(e.Atk * (0.85 + math.random() * 0.35))
						dealDamageToUnit(guardian, rawDmg, e.Name, logFn)
						logFn("ATK", string.format("%s's strike is intercepted by %s's guard!", e.Name, guardian.Adv.Name))
						anim = { ActorId = e.Id, TargetId = guardian.Id, Kind = "EnemyHit", Text = "GUARDED" }
					else
						table.sort(living, function(a, b)
							return a.Def < b.Def
						end)
						target = living[1]
					end
				else
					-- Caster / Skirmisher: respects Frontline screening
					target = screenedPool[math.random(1, #screenedPool)]
				end

				if not anim then
					if not target then target = living[1] end
					local weakenMult = if e.Debuffs.Weaken then 0.78 else 1.0
					if e.Debuffs.Weaken then
						e.Debuffs.Weaken -= 1
						if e.Debuffs.Weaken <= 0 then e.Debuffs.Weaken = nil end
					end
					local rawDmg = math.floor(e.Atk * weakenMult * (0.85 + math.random() * 0.35) * (1 / defMod))
					rawDmg = math.max(1, rawDmg)
					dealDamageToUnit(target, rawDmg, e.Name, logFn)
					logFn("ATK", string.format("%s hits %s for %d.", e.Name, target.Adv.Name, rawDmg))
					anim = { ActorId = e.Id, TargetId = target.Id, Kind = "EnemyHit", Text = "-" .. tostring(rawDmg) }
				end
			end
		end

		if onEnemyAct then
			if not onEnemyAct(anim) then
				break
			end
		end
	end

	local partyWiped = true
	for _, u in pairs(rt) do
		if u.Alive then partyWiped = false end
	end
	return partyWiped
end

local function stepCombatRound(ctx: StepContext): (boolean, boolean)
	-- returns (enemiesDefeated, partyWiped)
	local rt = ctx.rt
	local enemies = ctx.enemies
	local logFn = ctx.logFn
	local isBossOrElite = ctx.isBossOrElite
	local isBossRoom = ctx.isBossRoom
	local atkMod = ctx.stanceMods[1]
	local defMod = ctx.stanceMods[2]
	local roundNum = ctx.roundNum + 1

	-- 1. Tick buffs/debuffs/cooldowns, resource regen, bleed on enemies
	local livingParty = tickCombatRoundStart(rt, enemies)
	if #livingParty == 0 then
		return false, true
	end

	-- 2. Each living adventurer acts
	-- Order by role: tanks/front first (aggro), but just iterate
	for _, u in ipairs(livingParty) do
		local enemiesAlive = false
		for _, e in ipairs(enemies) do
			if e.Alive then enemiesAlive = true break end
		end
		if not enemiesAlive then break end

		local skipTurn, misreadTarget = evaluateHeroStatTriggers(u, enemies, ctx, logFn)
		if skipTurn then
			continue
		end

		local target: any = nil
		if misreadTarget then
			local liveEnemies: { any } = {}
			for _, e in ipairs(enemies) do
				if e.Alive then table.insert(liveEnemies, e) end
			end
			target = if #liveEnemies > 0 then liveEnemies[math.random(1, #liveEnemies)] else nil
		else
			target = selectTarget(u, enemies, isBossRoom, u.Plan.Gambit == "ExecuteLowHp")
		end
		local acted = false

		-- Gambit evaluation
		if u.Plan.Gambit == "EmergencyHeal55" and not acted then
			local low = lowestHpAlly(u, rt)
			if low and low.Hp < low.MaxHp * 0.55 then
				local skill = findReadyHealShieldSkill(u)
				if skill then
					acted = castSkill(u, skill, low, enemies, ctx, logFn)
				end
			end
		end
		if u.Plan.Gambit == "InterruptCaster" and not acted then
			local charging = findChargingInterruptible(enemies)
			if charging then
				local skill = findReadyInterruptSkill(u)
				if skill then
					acted = castSkill(u, skill, charging, enemies, ctx, logFn)
				end
			end
		end
		if u.Plan.Gambit == "GuardLowestAlly" and not acted then
			local low = lowestHpAlly(u, rt)
			if low and low.Hp < low.MaxHp * 0.65 then
				local skill = findReadyGuardShieldSkill(u)
				if skill then
					acted = castSkill(u, skill, low, enemies, ctx, logFn)
				end
			end
		end

		-- Skill tempo: choose best fitting ready skill
		if not acted then
			local tempo = u.Plan.SkillTempo
			local isBurstSkip = false
			if (tempo == "Conserve" or tempo == "Balanced") and not isBossRoom and u.Plan.Gambit == "SaveBurstForBoss" then
				isBurstSkip = true
			end

			local bestSkill: any = nil
			local bestTarget: any = nil
			local bestScore = -1
			for _, name in ipairs(u.AvailableSkills) do
				local def = SkillsConfig.GetSkillDef(name)
				if not def then continue end
				if isBurstSkip and (def.IsBurst or def.IsLegendary) then continue end
				local ready = findReadySkill(u, name)
				if not ready then continue end
				local affordable = u.Resource >= ready.ResourceCost
				if not affordable then continue end
				local score = ready.PowerMult or 0.5
				local isSupport = (def.Category == "Heal" or def.Category == "Shield" or def.Category == "Buff" or def.Category == "Guard")
				local candidateTarget: any = if isSupport then pickLowestHpLivingAlly(u, rt) else target
				if def.Category == "Heal" or def.Category == "Shield" then score += 0.8 end
				if def.Category == "Interrupt" then score += 0.6 end
				if def.IsBurst or def.IsLegendary then score += 1.2 end
				if tempo == "Unleash" then score += 0.5 end
				if score > bestScore then
					bestScore = score
					bestSkill = ready
					bestTarget = candidateTarget
				end
			end

			if bestSkill and u.Resource >= bestSkill.ResourceCost then
				local minRes = if tempo == "Conserve" then 45 else 0
				if tempo ~= "Conserve" or u.Resource >= minRes or isBossRoom then
					acted = castSkill(u, bestSkill, bestTarget, enemies, ctx, logFn)
				end
			end
		end

		if not acted then
			-- Basic attack restores +12 resource
			if target then
				basicAttack(u, target, atkMod, ctx, logFn)
			end
		end
	end

	-- Check enemies defeated
	local enemiesAlive = false
	for _, e in ipairs(enemies) do
		if e.Alive then enemiesAlive = true break end
	end
	if not enemiesAlive then
		return true, false
	end

	-- 3. Each living enemy acts
	local partyWiped = runEnemyTurnPhase(rt, enemies, defMod, logFn, nil)
	return false, partyWiped
end

-- ============================================================================
-- finalizeExpedition with Analytics (Point 6)
-- ============================================================================

local function computeUnitRating(u: any, outcome: string, analytics: any): number
	local dmgScore = math.min(3.0, (u.DamageDealt or 0) / 200)
	local mitScore = math.min(3.0, (u.DamageMitigated or 0) / 150)
	local healScore = math.min(2.5, (u.EffectiveHealing or 0) / 120)
	local intScore = math.min(1.5, (u.Interrupts or 0) * 0.5)
	local base = if outcome == "Victory" then 5.0 elseif outcome == "Retreated" then 3.5 else 2.0
	local rating = base + dmgScore + mitScore + healScore + intScore + ((math.random() - 0.3) * 0.6)
	return math.clamp(math.floor(rating * 10 + 0.5) / 10, 1.0, 10.0)
end

local function finalizeExpedition(
	userId: number,
	state: Types.GuildState,
	exp: Types.ExpeditionState,
	dungeonDef: Types.DungeonDef,
	outcome: "Victory" | "Retreated" | "Defeat",
	rt: { [string]: any }
): Types.ExpeditionReport
	local mods = FacilityService.GetGuildModifiers(state)
	local _, _, stanceLoot = computeStanceMods(exp.Tactics.Stance)

	local hasLootSense = false
	local hasGoldFind = false
	local hasArtifactHunter = false
	local hasCleric = false
	local hasTank = false
	local hasBard = false
	local mercIds: { string } = {}
	local totalMercCutPct = 0

	for id, u in pairs(rt) do
		local adv: Types.AdventurerData = u.Adv
		if hasTrait(adv, "LootSense") then hasLootSense = true end
		if hasPassive(u.Passives, "GoldFind") then hasGoldFind = true end
		if hasPassive(u.Passives, "ArtifactHunter") then hasArtifactHunter = true end
		if adv.ClassId == "Cleric" and u.Alive then hasCleric = true end
		if adv.ClassId == "Tank" and u.Alive then hasTank = true end
		if adv.ClassId == "Bard" and u.Alive then hasBard = true end
		if adv.IsMercenary then
			table.insert(mercIds, id)
			totalMercCutPct += (adv.MercenaryLootCut or 15)
		end
	end

	local rewardFactor = if outcome == "Victory" then 1.0 elseif outcome == "Retreated" then 0.35 else 0.15
	local goldMult = stanceLoot
		* (if hasLootSense then 1.10 else 1.0)
		* (if hasGoldFind then 1.12 else 1.0)
		* (if hasArtifactHunter then 1.18 else 1.0)
		* (if hasBard then 1.08 else 1.0)

	local grossGold = math.floor(dungeonDef.BaseGoldReward * rewardFactor * goldMult * (0.9 + math.random() * 0.25) / 10 + 0.5) * 10
	local mercCut = math.floor(grossGold * math.min(0.60, totalMercCutPct / 100) / 10 + 0.5) * 10
	local netGold = math.max(0, grossGold - mercCut)
	local loanPaid = MarketService.ApplyLoanAutoRepayment(state, netGold)
	state.Gold += (netGold - loanPaid)
	if loanPaid > 0 then
		appendLog(exp, "SYSTEM", string.format("Charter Bailout auto-repayment: -%s from expedition spoils.", StatCalculator.FormatGold(loanPaid)))
	end

	local lootItems: { Types.ItemData } = {}
	if outcome == "Victory" then
		local artChance = dungeonDef.ArtifactDropChance + (if hasArtifactHunter then 0.18 else 0) + (if hasLootSense then 0.10 else 0)
		if math.random() < artChance then
			local item = AdventurerGenerator.RollRandomItem(dungeonDef.Tier, true)
			state.Inventory[item.Id] = item
			table.insert(lootItems, item)
			appendLog(exp, "LOOT", "Recovered Artifact: " .. item.Name .. " (" .. item.Rarity .. ")!")
		end
		if math.random() < 0.55 then
			local gear = AdventurerGenerator.RollRandomItem(dungeonDef.Tier, false)
			state.Inventory[gear.Id] = gear
			table.insert(lootItems, gear)
			appendLog(exp, "LOOT", "Recovered Equipment: " .. gear.Name .. ".")
		end
	end

	local partyRatings: { [string]: any } = {}
	local injuries: { { Name: string, InjuryName: string, Days: number } } = {}
	local deaths: { string } = {}
	local revivals: { string } = {}
	local baseXp = math.floor(dungeonDef.BaseXpReward * rewardFactor * mods.XpMultiplier)

	-- Analytics aggregation
	local analytics: Types.ExpeditionAnalytics = {
		TotalRounds = 0,
		RoomsCleared = 0,
		TotalRooms = 0,
		TotalDamageDealt = 0,
		TotalDamageTaken = 0,
		TotalDamageMitigated = 0,
		TotalEffectiveHealing = 0,
		TotalOverhealing = 0,
		TotalSkillsCast = 0,
		InterruptsLanded = 0,
		HazardDamageTaken = 0,
		TacticalVerdict = "",
		UnitAnalytics = {},
	}
	local roomsCleared = 0
	local totalRooms = 0
	for _, n in ipairs(exp.Nodes) do
		if n.Type == "Entry" then continue end
		totalRooms += 1
		if n.Cleared then roomsCleared += 1 end
	end
	analytics.TotalRooms = totalRooms
	analytics.RoomsCleared = roomsCleared

	local totalRounds = 0
	for _, u in pairs(rt) do
		if (u.TotalRounds or 0) > totalRounds then
			totalRounds = u.TotalRounds
		end
	end
	analytics.TotalRounds = totalRounds

	local totalDmgDealt = 0
	local totalDmgTaken = 0
	local totalDmgMitigated = 0
	local totalEffHeal = 0
	local totalOver = 0
	local totalSkills = 0
	local totalInterrupts = 0
	local totalHazard = 0

	for id, u in pairs(rt) do
		local adv: Types.AdventurerData = u.Adv
		adv.AssignedExpeditionId = nil
		adv.LastDeployedDay = state.CurrentDay
		adv.ExpeditionsCompleted += if outcome == "Victory" then 1 else 0
		adv.Condition = math.max(15, adv.Condition - math.random(14, 28))

		local rating = computeUnitRating({
			DamageDealt = u.DamageDone,
			DamageMitigated = u.DamageMitigated,
			EffectiveHealing = u.EffectiveHealing,
			Interrupts = u.Interrupts,
		}, outcome, analytics)
		adv.LastRating = rating

		if outcome == "Victory" then
			adv.Morale = math.min(100, adv.Morale + math.random(6, 12) + (if hasBard then 2 else 0))
			adv.Fame += math.floor(dungeonDef.Tier * 8 + (if dungeonDef.IsMilestone then 25 else 0))
		elseif outcome == "Retreated" then
			adv.Morale = math.max(10, adv.Morale - 5)
		else
			adv.Morale = math.max(5, adv.Morale - 14)
		end

		local xpMult = 1.0
		if hasTrait(adv, "Prodigy") then xpMult *= 1.25 end
		if hasPassive(u.Passives, "XpBoost") then xpMult *= 1.20 end
		local xpGain = math.floor(baseXp * xpMult)
		adv.Xp += xpGain

		local leveled = false
		local needed = 120 + adv.Level * 55
		while adv.Xp >= needed and adv.Level < 25 do
			adv.Xp -= needed
			adv.Level += 1
			leveled = true
			if adv.Overall < adv.PotentialCap then
				local def = ClassesConfig[adv.ClassId]
				local keys: { Types.CoreStatKey } = { "STR", "DEX", "INT", "VIT", "WIS", "LCK" }
				for _, k in ipairs(keys) do
					local w = (def :: any).Weights[k]
					if math.random() < (0.18 + w * 0.45) then
						(adv.Stats :: any)[k] = math.min(GameConfig.STAT_MAX, (adv.Stats :: any)[k] + 1)
					end
				end
				adv.Overall = StatCalculator.CalculateOverall(adv.Stats, adv.ClassId)
			end
			needed = 120 + adv.Level * 55
		end

		local breakthroughName: string? = nil
		if outcome == "Victory" and (adv.Potential == "A" or adv.Potential == "S") and not adv.LegendarySkill then
			local chance = (if adv.Potential == "S" then 0.24 else 0.14)
				+ (if dungeonDef.IsMilestone then 0.18 else 0)
				+ (if rating >= 8.5 then 0.12 else 0)
				+ ((adv.MentalStats.Bravery + adv.MentalStats.Composure) / 200)
				+ mods.BreakthroughBonus
				+ (if hasTrait(adv, "Prodigy") then 0.08 else 0)
			if math.random() < chance then
				local classDef = ClassesConfig[adv.ClassId]
				adv.LegendarySkill = classDef.LegendarySkill
				breakthroughName = classDef.LegendarySkill
				adv.Fame += 30
				appendLog(exp, "BREAKTHROUGH", adv.Name .. " awakened Legendary Skill: " .. classDef.LegendarySkill .. "!")
			end
		end

		-- Hero identity tracking & progressive mental reveal (1 delve -> warnings, 2 delves -> exact 1-20)
		adv.KillCount = (adv.KillCount or 0) + (u.Kills or 0)
		if u.ClutchSaved then
			adv.ClutchSaves = (adv.ClutchSaves or 0) + 1
			if not adv.Scars then adv.Scars = {} end
			if not table.find(adv.Scars, "Death's Door Survivor") then
				table.insert(adv.Scars, "Death's Door Survivor")
			end
		end
		adv.DelvesObserved = (adv.DelvesObserved or 0) + 1
		if (adv.MentalRevealStage or 0) < 1 and adv.DelvesObserved >= 1 then
			adv.MentalRevealStage = 1
			appendLog(exp, "INFO", string.format("%s's battlefield temperament is beginning to show (early warnings unlocked).", adv.Name))
		elseif (adv.MentalRevealStage or 0) < 2 and adv.DelvesObserved >= 2 then
			adv.MentalRevealStage = 2
			appendLog(exp, "INFO", string.format("%s's exact Mental Stats (1-20) are now fully known.", adv.Name))
		end

		-- Permadeath, Incapacitation & Corpse Salvage gear rules
		if u.Died and not adv.IsMercenary then
			adv.IsDead = true
			table.insert(deaths, adv.Name)
			RivalGuildService.RecordFallenHero(state, adv, dungeonDef.Name, u.CauseOfDown or "Slain in combat")
			appendLog(exp, "DEATH", adv.Name .. " perished permanently in " .. dungeonDef.Name .. ".")
		elseif u.Incapacitated or (not u.Alive) then
			if u.Revived then
				table.insert(revivals, adv.Name)
			end
			local injNames = { "Fractured Ribs", "Concussion", "Ruptured Tendon", "Shadowburn", "Deep Laceration" }
			local injName = injNames[math.random(1, #injNames)]
			local baseDays = math.random(8, 22)
			if hasTrait(adv, "IronBody") then baseDays = math.floor(baseDays * 0.7) end
			if hasCleric then baseDays = math.floor(baseDays * 0.85) end
			if hasPassive(u.Passives, "QuickRecovery") then baseDays = math.floor(baseDays * 0.5) end
			baseDays = math.max(3, baseDays)
			adv.Injury = {
				Name = injName,
				Severity = if baseDays >= 16 then "Severe" elseif baseDays >= 9 then "Moderate" else "Minor",
				DaysRemaining = baseDays,
				TotalDays = baseDays,
			}
			if baseDays >= 14 then
				if not adv.Scars then adv.Scars = {} end
				if #adv.Scars < 4 then
					table.insert(adv.Scars, injName .. " Scar")
				end
			end
			table.insert(injuries, { Name = adv.Name, InjuryName = injName, Days = baseDays })
		elseif u.Hp <= u.MaxHp * 0.18 then
			local injName = "Exhausted Strain"
			local baseDays = math.max(3, math.random(4, 9))
			adv.Injury = { Name = injName, Severity = "Minor", DaysRemaining = baseDays, TotalDays = baseDays }
			table.insert(injuries, { Name = adv.Name, InjuryName = injName, Days = baseDays })
		end

		adv.Valuation = StatCalculator.CalculateValuation(adv, state.CurrentDay)
		partyRatings[id] = {
			Name = adv.Name,
			ClassId = adv.ClassId,
			Rating = rating,
			XpGained = xpGain,
			LevelUp = leveled,
			Breakthrough = breakthroughName,
		}

		-- Unit analytics
		totalDmgDealt += u.DamageDone
		totalDmgTaken += u.DamageTaken
		totalDmgMitigated += u.DamageMitigated
		totalEffHeal += u.EffectiveHealing
		totalOver += u.Overhealing
		totalSkills += u.SkillsCast
		totalInterrupts += u.Interrupts
		totalHazard += (u.HazardDamageTaken or 0)

		local unitRating = rating
		analytics.UnitAnalytics[id] = {
			Name = adv.Name,
			ClassId = adv.ClassId,
			RoleName = (u.RoleDef and u.RoleDef.Name) or "Unknown",
			DamageDealt = u.DamageDone,
			DamageTaken = u.DamageTaken,
			DamageMitigated = u.DamageMitigated,
			EffectiveHealing = u.EffectiveHealing,
			Overhealing = u.Overhealing,
			SkillsCast = u.SkillsCast,
			Kills = u.Kills,
			Interrupts = u.Interrupts,
			Rating = unitRating,
			CauseOfDown = u.CauseOfDown,
		}
	end

	analytics.TotalDamageDealt = totalDmgDealt
	analytics.TotalDamageTaken = totalDmgTaken
	analytics.TotalDamageMitigated = totalDmgMitigated
	analytics.TotalEffectiveHealing = totalEffHeal
	analytics.TotalOverhealing = totalOver
	analytics.TotalSkillsCast = totalSkills
	analytics.InterruptsLanded = totalInterrupts
	analytics.HazardDamageTaken = totalHazard

	-- Tactical verdict
	local verdictParts: { string } = {}
	if totalInterrupts >= 2 then
		table.insert(verdictParts, string.format("landed %d interrupts to shut down enemy casters", totalInterrupts))
	elseif totalInterrupts == 1 then
		table.insert(verdictParts, "landed 1 key interrupt")
	end
	if totalDmgMitigated > totalDmgTaken * 0.3 then
		table.insert(verdictParts, "strong mitigation from tanks/guards kept the party standing")
	end
	if totalEffHeal > 0 and totalOver > totalEffHeal * 0.6 then
		table.insert(verdictParts, "high overhealing suggests switching to Conserve/Triage")
	end
	if totalHazard > 0 then
		table.insert(verdictParts, string.format("took %d unmitigated hazard damage; consider Trapper/Wardkeeper", totalHazard))
	end
	local anyDowned = false
	for _, u in pairs(rt) do
		if u.CauseOfDown then anyDowned = true break end
	end
	if anyDowned then
		table.insert(verdictParts, "a backline collapse hints at needing Bulwark/Bodyguard/Guard gambit")
	end
	if #verdictParts == 0 then
		table.insert(verdictParts, "clean tactical execution with balanced resource use")
	end
	analytics.TacticalVerdict = table.concat(verdictParts, "; ") .. "."

	-- Explicit Retreat & Corpse Salvage Gear Rules:
	-- Victory: dead heroes' gear returns to vault.
	-- Retreat: living heroes KEEP gear; dead heroes' gear spawns 10d Salvage Contract.
	-- Defeat: ALL party gear moves to a 10d Salvage Contract (or is destroyed if failing a Salvage run).
	local salvagedItems: { Types.ItemData } = {}
	local fallenForSalvage: { string } = {}
	for _, u in pairs(rt) do
		local adv: Types.AdventurerData = u.Adv
		if not adv.IsMercenary then
			if outcome == "Victory" and u.Died then
				for _, slot in ipairs({ "Weapon", "Armor", "Artifact" }) do
					(adv.Equipment :: any)[slot] = nil
				end
			elseif (outcome == "Retreated" and u.Died) or outcome == "Defeat" then
				local lostAny = false
				for _, slot in ipairs({ "Weapon", "Armor", "Artifact" }) do
					local eqId = (adv.Equipment :: any)[slot]
					if eqId then
						local itemObj = state.Inventory[eqId]
						local eqAny: any = adv.Equipment
						eqAny[slot] = nil
						state.Inventory[eqId] = nil
						if itemObj then
							table.insert(salvagedItems, itemObj)
							lostAny = true
						end
					end
				end
				if lostAny then
					table.insert(fallenForSalvage, adv.Name)
				end
			end
		end
	end

	if exp.ContextKind == "Salvage" and exp.ContextRefId then
		if not state.SalvageContracts then state.SalvageContracts = {} end
		for i, sal in ipairs(state.SalvageContracts) do
			if sal.Id == exp.ContextRefId then
				if outcome == "Victory" then
					for _, it in ipairs(sal.Items) do
						state.Inventory[it.Id] = it
						table.insert(lootItems, it)
					end
					appendLog(exp, "LOOT", string.format("CORPSE SALVAGE SUCCESS! Recovered %d fallen gear item(s)!", #sal.Items))
				else
					appendLog(exp, "DEATH", string.format("SALVAGE FAILED: %d item(s) lost permanently in %s.", #sal.Items, dungeonDef.Name))
				end
				table.remove(state.SalvageContracts, i)
				break
			end
		end
	elseif #salvagedItems > 0 then
		if not state.SalvageContracts then state.SalvageContracts = {} end
		table.insert(state.SalvageContracts, 1, {
			Id = string.format("sal_%d_%d", state.CurrentDay, math.random(100, 999)),
			DungeonId = dungeonDef.Id,
			DungeonName = dungeonDef.Name,
			Tier = dungeonDef.Tier,
			CreatedDay = state.CurrentDay,
			ExpiresOnDay = state.CurrentDay + GameConfig.SALVAGE_DURATION_DAYS,
			FallenNames = fallenForSalvage,
			Items = salvagedItems,
			Attempted = false,
		})
		appendLog(exp, "SYSTEM", string.format("Salvage Contract spawned (%dd left): %d equipped item(s) can be recovered in %s!", GameConfig.SALVAGE_DURATION_DAYS, #salvagedItems, dungeonDef.Name))
	end

	-- Lightweight Squad Bonds on Victory
	if outcome == "Victory" and #exp.PartyIds >= 2 then
		local pA = state.Roster[exp.PartyIds[1]]
		local pB = state.Roster[exp.PartyIds[2]]
		if pA and pB and not pA.IsDead and not pB.IsDead and not pA.IsMercenary and not pB.IsMercenary then
			if not pA.Bonds then pA.Bonds = {} end
			local found = false
			for _, b in ipairs(pA.Bonds) do
				if b.PartnerId == pB.Id then
					b.Level = math.min(5, b.Level + 1)
					found = true
					break
				end
			end
			if not found and #pA.Bonds < 3 then
				table.insert(pA.Bonds, { PartnerId = pB.Id, PartnerName = pB.Name, Kind = "Bond", Level = 1 })
			end
		end
	end

	local milestoneUnlocked: number? = nil
	if outcome == "Victory" and dungeonDef.IsMilestone and dungeonDef.MilestoneOrder then
		local order = dungeonDef.MilestoneOrder
		if order > state.HighestMilestone then
			state.HighestMilestone = order
			state.GuildTier = math.min(4, math.max(state.GuildTier, order + 1))
		end
		state.Prestige += 120 * order
		milestoneUnlocked = order
		appendLog(exp, "INFO", string.format("Stronghold %d cleared! Guild Charter advanced to Tier %d (+%d Prestige).", order, state.GuildTier, 120 * order))
	end

	-- Handle V2 Context outcomes: SideContract / Vanguard / Day 120 Calamity Relay
	if exp.ContextKind == "SideContract" and exp.ContextRefId then
		for _, sc in ipairs(state.SideContracts or {}) do
			if sc.Id == exp.ContextRefId then
				if outcome == "Victory" then
					sc.Completed = true
					state.Gold += sc.GoldReward
					if sc.Category == "Sabotage" and sc.TargetAspectId then
						local _, sabMsg = CalamityService.NeutralizeAspect(state, sc.TargetAspectId)
						appendLog(exp, "SYSTEM", sabMsg)
					else
						appendLog(exp, "LOOT", string.format("Contract complete: +%s bonus reward.", StatCalculator.FormatGold(sc.GoldReward)))
					end
				end
				break
			end
		end
	elseif exp.ContextKind == "Vanguard" and exp.ContextRefId then
		for _, sc in ipairs(state.SideContracts or {}) do
			if sc.Id == exp.ContextRefId and outcome == "Victory" then
				sc.Completed = true
				state.Gold += sc.GoldReward
				for _, vDay in ipairs(GameConfig.VANGUARD_DAYS) do
					if state.Calamity.VanguardStatus[vDay] == "Active" then
						state.Calamity.VanguardStatus[vDay] = "Cleared"
					end
				end
				for _, adv in pairs(state.Roster) do
					if not adv.IsDead then
						adv.Morale = math.min(100, adv.Morale + 6)
					end
				end
				appendLog(exp, "SYSTEM", "Vanguard Checkpoint cleared! Guild morale +6.")
				break
			end
		end
	elseif exp.ContextKind == "CalamityStage1" then
		if outcome == "Victory" then
			local hpMap: { [string]: number } = {}
			local exhausted: { string } = {}
			for id, u in pairs(rt) do
				if u.Alive and not u.Died and not u.Incapacitated then
					hpMap[id] = math.max(1, u.Hp)
					table.insert(exhausted, id)
				end
			end
			state.Calamity.Relay = {
				Active = true,
				Stage = "BenchSwap",
				Mode = exp.Tactics.Mode,
				Stage1PartyIds = exp.PartyIds,
				ExhaustedIds = exhausted,
				Stage1Summary = string.format("Outer Gate breached! %d hero(es) remain standing for Stage 2 or Bench Swap.", #exhausted),
				Stage1HpMap = hpMap,
			}
			appendLog(exp, "BOSS", "STAGE 1 CLEARED! Open the War Ledger Bench Swap Window to reinforce or push forward into Stage 2.")
		else
			local cMsg = CalamityService.ApplyCampaignOutcome(state, false)
			appendLog(exp, "SYSTEM", cMsg)
		end
	elseif exp.ContextKind == "CalamityStage2" then
		local cMsg = CalamityService.ApplyCampaignOutcome(state, outcome == "Victory")
		appendLog(exp, "SYSTEM", cMsg)
	end

	-- Dismiss single-run mercenaries after recording Echo snapshot
	for _, mid in ipairs(mercIds) do
		local merc = state.Roster[mid]
		if merc then
			for _, slot in ipairs({ "Weapon", "Armor", "Artifact" }) do
				(merc.Equipment :: any)[slot] = nil
			end
			state.Roster[mid] = nil
		end
	end

	local report: Types.ExpeditionReport = {
		ExpeditionId = exp.Id,
		DungeonId = dungeonDef.Id,
		DungeonName = dungeonDef.Name,
		Outcome = outcome,
		CompletedDay = state.CurrentDay,
		GoldEarned = netGold,
		MercenaryCutPaid = mercCut,
		XpEarned = baseXp,
		LootItems = lootItems,
		PartyRatings = partyRatings,
		Injuries = injuries,
		Deaths = deaths,
		Revivals = revivals,
		LogSummary = exp.Log,
		MilestoneUnlocked = milestoneUnlocked,
		Analytics = analytics,
	}

	exp.Status = "Completed"
	state.ActiveExpeditions[exp.Id] = nil

	local titlePrefix = if outcome == "Victory" then "Expedition Cleared" elseif outcome == "Retreated" then "Expedition Retreated" else "Expedition Failed"
	local bodyLines = {
		string.format("%s finished in %s.", dungeonDef.Name, outcome),
		string.format("Gold Secured: %s (Mercenary cut: %s) | Base XP: %d", StatCalculator.FormatGold(netGold), StatCalculator.FormatGold(mercCut), baseXp),
	}
	if #lootItems > 0 then
		local names: { string } = {}
		for _, it in ipairs(lootItems) do
			table.insert(names, it.Name)
		end
		table.insert(bodyLines, "Loot: " .. table.concat(names, ", "))
	end
	if #deaths > 0 then
		table.insert(bodyLines, "Fallen: " .. table.concat(deaths, ", "))
	end
	if milestoneUnlocked then
		table.insert(bodyLines, string.format("STRONGHOLD %d CLEARED! Guild Charter raised to Tier %d.", milestoneUnlocked, state.GuildTier))
	end

	table.insert(state.Inbox, 1, {
		Id = "evt_exp_" .. exp.Id,
		Day = state.CurrentDay,
		Category = if milestoneUnlocked then "Milestone" else "Expedition",
		Title = titlePrefix .. ": " .. dungeonDef.Name,
		Body = table.concat(bodyLines, "\n"),
		Read = false,
		RequiresResponse = false,
		Resolved = true,
		Choices = nil,
		Meta = nil,
		Report = report,
	})

	return report
end

-- ============================================================================
-- simulateRoomCombatInstant (Auto) using stepCombatRound
-- ============================================================================

local function simulateRoomCombatInstant(
	state: Types.GuildState,
	exp: Types.ExpeditionState,
	dungeonDef: Types.DungeonDef,
	node: Types.DungeonNode,
	rt: { [string]: any }
): (boolean, boolean)
	local atkMod, defMod, _ = computeStanceMods(exp.Tactics.Stance)
	local isBoss = (node.Type == "Boss")
	local isElite = (node.Type == "Elite")
	local isBossOrElite = isBoss or isElite
	local tierScale = 1.0 + (dungeonDef.Tier - 1) * 0.42

	if node.Type == "Treasure" then
		state.Gold += 120 * dungeonDef.Tier
		appendLog(exp, "LOOT", string.format("Secured relic cache inside the vault (+%dg).", 120 * dungeonDef.Tier))
		return true, false
	elseif node.Type == "Hazard" then
		local hazardSev = (dungeonDef.Scouting and dungeonDef.Scouting.Hazard and dungeonDef.Scouting.Hazard.Severity) or "Low"
		local baseDmg = if hazardSev == "Low" then 6 elseif hazardSev == "Moderate" then 11 elseif hazardSev == "High" then 17 else 24
		for _, u in pairs(rt) do
			if u.Alive then
				local resist = u.RoleDef.HazardResist or 0
				local dmg = math.max(1, math.floor(baseDmg * (1 - resist)))
				u.Hp = math.max(1, u.Hp - dmg)
				u.DamageTaken += dmg
				u.HazardDamageTaken = (u.HazardDamageTaken or 0) + dmg
				if resist > 0 then
					u.DamageMitigated += math.floor(baseDmg * resist)
					appendLog(exp, "INJURY", string.format("%s resisted hazard attrition (%d mitigated).", u.Adv.Name, math.floor(baseDmg * resist)))
				end
			end
		end
		appendLog(exp, "INJURY", "Party navigated dungeon traps with attrition.")
		return true, false
	end

	local enemies = buildRoomEnemies(dungeonDef, node.Type, tierScale)
	local enemyName = if isBoss then dungeonDef.BossName else (enemies[1] and enemies[1].Name or "foe")
	appendLog(exp, "INFO", string.format("Entered [%s] — Encountered %s (HP %d).", node.Label, enemyName, enemies[1] and enemies[1].MaxHp or 0))

	local logFn = function(tag: any, text: string)
		appendLog(exp, tag, text)
	end

	local ctx: StepContext = {
		exp = exp,
		dungeonDef = dungeonDef,
		rt = rt,
		enemies = enemies,
		logFn = logFn,
		isBossOrElite = isBossOrElite,
		isBossRoom = isBoss,
		stanceMods = { atkMod, defMod, 1 },
		roundNum = 0,
	}

	local roomsClearedThisNode = false
	for _round = 1, 18 do
		local enemiesDefeated, partyWiped = stepCombatRound(ctx)
		ctx.roundNum += 1
		if partyWiped then
			return false, false
		end
		if enemiesDefeated then
			roomsClearedThisNode = true
			break
		end
		if countLivingParty(rt) == 0 then
			return false, false
		end
	end

	if not roomsClearedThisNode then
		-- timeout: retreat if not boss
		if not isBoss then
			appendLog(exp, "SYSTEM", "Auto-retreat: room too dangerous.")
			return true, true
		end
		return false, false
	end

	local aliveCount = countLivingParty(rt)
	if aliveCount == 0 then
		return false, false
	end

	local avgHpPct = 0
	for _, u in pairs(rt) do
		if u.Alive then
			avgHpPct += (u.Hp / u.MaxHp) * 100
		end
	end
	avgHpPct = avgHpPct / aliveCount
	if avgHpPct < exp.Tactics.RetreatHpPct and not isBoss then
		appendLog(exp, "SYSTEM", string.format("Auto-retreat threshold (%d%%) triggered at %.0f%% HP.", exp.Tactics.RetreatHpPct, avgHpPct))
		return true, true
	end
	appendLog(exp, "ATK", "Defeated " .. enemyName .. ".")
	return true, false
end

-- ============================================================================
-- CreateExpedition
-- ============================================================================

function DungeonEngine.EstimateExpeditionRisk(
	state: Types.GuildState,
	dungeonId: string,
	partyIds: { string },
	tactics: Types.ExpeditionTactics?
): Types.ExpeditionRiskPreview
	local dungeonDef = DungeonsConfig.ById[dungeonId]
	local recOvr = if dungeonDef then dungeonDef.RecommendedOvr else 55
	local sumOvr = 0
	local count = 0
	local hasFront = false
	local hasCleric = false
	local warnings: { string } = {}
	local knownMentals = 0

	for _, id in ipairs(partyIds) do
		local adv = state.Roster[id]
		if adv and not adv.IsDead then
			local combat = StatCalculator.CalculateUnitCombatPower(adv, state.Inventory)
			sumOvr += combat.EffOvr
			count += 1
			if isFrontlineClass(adv.ClassId) then hasFront = true end
			if adv.ClassId == "Cleric" then hasCleric = true end
			if (adv.MentalRevealStage or 0) >= 1 then
				knownMentals += 1
				local wList = StatCalculator.GetMentalWarnings(adv.MentalStats)
				for _, w in ipairs(wList) do
					if w == "Shaken Under Pressure" or w == "Rattled by Chaos" or w == "Erratic Tactician" then
						table.insert(warnings, adv.Name .. ": " .. w)
					end
				end
			else
				table.insert(warnings, adv.Name .. ": Unblooded nerves")
			end
		end
	end

	local squadOvr = if count > 0 then math.floor(sumOvr / count + 0.5) else 0
	local partySizeBonus = (count - 2) * 6
	local roleBonus = (if hasFront then 6 else -8) + (if hasCleric then 5 else 0)
	local stanceBonus = if tactics and tactics.Stance == "Cautious" then 4 elseif tactics and tactics.Stance == "Aggressive" then -3 else 0
	local winPct = math.clamp(math.floor(60 + (squadOvr - recOvr) * 2.4 + partySizeBonus + roleBonus + stanceBonus + 0.5), 15, 96)

	local casRisk: "Low" | "Moderate" | "High" | "Extreme" = if winPct >= 82 then "Low"
		elseif winPct >= 66 then "Moderate"
		elseif winPct >= 48 then "High"
		else "Extreme"
	if not hasFront then table.insert(warnings, 1, "No Frontline Tank/Warrior selected") end
	local conf = if count == 0 then "None" elseif knownMentals == count then "High" elseif knownMentals >= count / 2 then "Partial" else "Low"

	return {
		WinChancePct = winPct,
		CasualtyRisk = casRisk,
		ConfidenceLabel = conf,
		Warnings = warnings,
		RecommendedOvr = recOvr,
		SquadOvr = squadOvr,
	}
end

function DungeonEngine.CreateExpedition(
	state: Types.GuildState,
	dungeonId: string,
	partyIds: { string },
	tactics: Types.ExpeditionTactics,
	context: { Kind: Types.ExpeditionContextKind?, RefId: string?, OverrideDays: number? }?
): (boolean, string, Types.ExpeditionState?)
	local dungeonDef = DungeonsConfig.ById[dungeonId]
	if not dungeonDef then
		return false, "Dungeon not found.", nil
	end
	local mods = FacilityService.GetGuildModifiers(state)
	local activeCount = 0
	for _ in pairs(state.ActiveExpeditions) do
		activeCount += 1
	end
	if activeCount >= mods.MaxConcurrentSquads then
		return false, string.format("Max concurrent squads reached (%d/%d). Upgrade Quarters.", activeCount, mods.MaxConcurrentSquads), nil
	end

	local uniqueIds: { string } = {}
	local seen: { [string]: boolean } = {}
	for _, id in ipairs(partyIds) do
		if not seen[id] then
			local adv = state.Roster[id]
			if not adv or adv.IsDead then
				return false, "Invalid adventurer selected.", nil
			end
			if adv.AssignedExpeditionId then
				return false, adv.Name .. " is already on an expedition.", nil
			end
			if adv.Injury ~= nil then
				return false, adv.Name .. " is injured (" .. adv.Injury.DaysRemaining .. "d left).", nil
			end
			seen[id] = true
			table.insert(uniqueIds, id)
		end
	end
	local maxParty = math.min(GameConfig.MAX_PARTY_SIZE, dungeonDef.MaxParty)
	if #uniqueIds < dungeonDef.MinParty or #uniqueIds > maxParty then
		return false, string.format("Select between %d and %d adventurers.", dungeonDef.MinParty, maxParty), nil
	end

	-- Sanitize UnitPlans per party member (Point 2)
	local sanitizedPlans: { [string]: Types.UnitTacticPlan } = {}
	if tactics.UnitPlans then
		for _, id in ipairs(uniqueIds) do
			local adv = state.Roster[id]
			sanitizedPlans[id] = TacticsConfig.SanitizeUnitPlan(adv.ClassId, tactics.UnitPlans[id])
		end
	end

	local sanitizedFormation = sanitizeFormation(state, uniqueIds, tactics.Formation)

	local expId = string.format("exp_%d_%d", state.CurrentDay, math.random(1000, 9999))
	local exp: Types.ExpeditionState = {
		Id = expId,
		DungeonId = dungeonDef.Id,
		DungeonName = dungeonDef.Name,
		PartyIds = uniqueIds,
		Tactics = {
			Stance = tactics.Stance or "Balanced",
			RetreatHpPct = math.clamp(tactics.RetreatHpPct or 25, 0, 75),
			Mode = tactics.Mode or "Auto",
			UnitPlans = sanitizedPlans,
			Formation = sanitizedFormation,
		},
		StartedDay = state.CurrentDay,
		TotalDays = if context and context.OverrideDays then context.OverrideDays else dungeonDef.DurationDays,
		DaysRemaining = if context and context.OverrideDays then context.OverrideDays else dungeonDef.DurationDays,
		Status = if tactics.Mode == "Live" then "AwaitingLive" else "Active",
		Nodes = buildNodeGraph(dungeonDef),
		CurrentNodeId = "n1",
		PendingBranchIds = nil,
		ConsumablesLeft = GameConfig.MAX_CONSUMABLES_PER_RUN,
		Log = {},
		Speed = 1,
		Paused = false,
		IsMilestone = dungeonDef.IsMilestone,
		ContextKind = (if context and context.Kind then context.Kind else "Standard"),
		ContextRefId = if context then context.RefId else nil,
	}

	for _, id in ipairs(uniqueIds) do
		state.Roster[id].AssignedExpeditionId = expId
	end
	state.ActiveExpeditions[expId] = exp
	appendLog(exp, "INFO", string.format("Dispatched %d adventurers into %s (%s mode).", #uniqueIds, dungeonDef.Name, exp.Tactics.Mode))
	return true, "Expedition launched into " .. dungeonDef.Name .. ".", exp
end

-- ============================================================================
-- AdvanceAutoExpeditions (Point 4: dynamic graph traversal)
-- ============================================================================

function DungeonEngine.AdvanceAutoExpeditions(userId: number, state: Types.GuildState): { string }
	local completedNames: { string } = {}
	local toFinish: { Types.ExpeditionState } = {}
	for _, exp in pairs(state.ActiveExpeditions) do
		if exp.Status == "Active" and exp.Tactics.Mode == "Auto" then
			exp.DaysRemaining -= 1
			if exp.DaysRemaining <= 0 then
				table.insert(toFinish, exp)
			end
		end
	end

	for _, exp in ipairs(toFinish) do
		local dungeonDef = DungeonsConfig.ById[exp.DungeonId]
		if dungeonDef then
			local rt = createPartyRuntime(state, exp.PartyIds, exp)
			local path = traverseToBoss(exp, exp.Tactics.Stance)
			local outcome: "Victory" | "Retreated" | "Defeat" = "Victory"
			for _, node in ipairs(path) do
				node.Visited = true
				local won, retreat = simulateRoomCombatInstant(state, exp, dungeonDef, node, rt)
				node.Cleared = won
				if not won then
					outcome = "Defeat"
					break
				elseif retreat then
					outcome = "Retreated"
					break
				end
			end
			finalizeExpedition(userId, state, exp, dungeonDef, outcome, rt)
			table.insert(completedNames, dungeonDef.Name .. " (" .. outcome .. ")")
		end
	end
	return completedNames
end

-- ============================================================================
-- buildTickPayload
-- ============================================================================

local function buildTickPayload(
	exp: Types.ExpeditionState,
	session: LiveSession,
	status: "Running" | "Branch" | "Victory" | "Retreated" | "Defeat",
	report: Types.ExpeditionReport?
): Types.LiveExpeditionTickPayload
	local partyList: { Types.LiveUnitState } = {}
	for _, id in ipairs(exp.PartyIds) do
		local u = session.PartyRuntime[id]
		if u then
			local effects: { string } = {}
			for k, v in pairs((u.Buffs :: any)) do
				table.insert(effects, k .. ":" .. v)
			end
			for k, v in pairs((u.Cooldowns :: any)) do
				table.insert(effects, "CD:" .. k .. ":" .. v)
			end
			local availSkillsPayload: { { Name: string, Category: string, Cost: number, Cooldown: number, Ready: boolean, IsAoE: boolean? } } = {}
			for _, sName in ipairs(u.AvailableSkills or {}) do
				local sDef = SkillsConfig.GetSkillDef(sName)
				if sDef then
					local cd = (u.Cooldowns :: any)[sName] or 0
					local effCost = sDef.ResourceCost or 0
					if u.Formation == "Back" and u.Adv and not isFrontlineClass(u.Adv.ClassId) then
						effCost = math.max(0, math.floor(effCost * 0.90))
					end
					table.insert(availSkillsPayload, {
						Name = sDef.Name,
						Category = sDef.Category,
						Cost = effCost,
						Cooldown = cd,
						Ready = (cd <= 0 and u.Resource >= effCost and u.Alive),
						IsAoE = sDef.IsAoE,
					})
				end
			end
			table.insert(partyList, {
				Id = id,
				Name = u.Adv.Name,
				ClassId = u.Adv.ClassId,
				Hp = math.max(0, math.floor(u.Hp)),
				MaxHp = u.MaxHp,
				Alive = u.Alive,
				Injured = u.Hp < u.MaxHp * 0.35,
				Rating = 6.5,
				Resource = math.floor(u.Resource),
				MaxResource = u.MaxResource,
				Shield = math.floor(u.Shield),
				RoleName = (u.RoleDef and u.RoleDef.Name) or nil,
				ActiveEffects = effects,
				Formation = u.Formation,
				Incapacitated = u.Incapacitated == true,
				Dead = u.Dead == true,
				AvailableSkills = availSkillsPayload,
			})
		end
	end

	local enemiesList: { Types.LiveEnemyState } = {}
	local primaryEnemy: { Name: string, Hp: number, MaxHp: number, IsBoss: boolean }? = nil
	local bossTelegraph: string? = nil

	-- Boss first, then first alive
	local ordered: { any } = {}
	for _, e in ipairs(session.PartyRuntime and {} or {}) do end
	-- Rebuild from session enemies if stored; otherwise use EnemyHp/MaxHp fallback
	local enemiesRef: { any } = (session :: any).Enemies or {}
	if #enemiesRef == 0 then
		-- synthetic single enemy for backwards compat
		if session.EnemyMaxHp > 0 and status == "Running" then
			table.insert(enemiesRef, {
				Name = session.EnemyName,
				Archetype = "Boss",
				Hp = session.EnemyHp,
				MaxHp = session.EnemyMaxHp,
				IsBoss = session.EnemyIsBoss,
				Alive = true,
				Charging = false,
				Debuffs = {},
			})
		end
	end

	local bossFirst: { any } = {}
	local rest: { any } = {}
	for _, e in ipairs(enemiesRef) do
		if e.IsBoss then
			table.insert(bossFirst, e)
		else
			table.insert(rest, e)
		end
	end
	local orderedEnemies = {}
	for _, e in ipairs(bossFirst) do table.insert(orderedEnemies, e) end
	for _, e in ipairs(rest) do table.insert(orderedEnemies, e) end

	for _, e in ipairs(orderedEnemies) do
		if not e.Alive then continue end
		local debuffs: { string }? = nil
		if e.Debuffs and next(e.Debuffs) then
			debuffs = {}
			for k, v in pairs(e.Debuffs) do
				table.insert(debuffs, k .. ":" .. v)
			end
		end
		local chargingText: string? = nil
		if e.Charging then
			chargingText = string.format("%s is charging %s!", e.Name, e.ChargeName or "a strike")
			if not bossTelegraph then
				bossTelegraph = string.format("[BOSS] %s begins charging %s!", e.Name, e.ChargeName or "a strike")
			end
		end
		table.insert(enemiesList, {
			Id = e.Id,
			Name = e.Name,
			Archetype = e.Archetype,
			Hp = math.max(0, math.floor(e.Hp)),
			MaxHp = e.MaxHp,
			IsBoss = e.IsBoss,
			Alive = e.Alive,
			ChargingText = chargingText,
			Debuffs = debuffs,
		})
		if not primaryEnemy then
			primaryEnemy = {
				Name = e.Name,
				Hp = math.max(0, math.floor(e.Hp)),
				MaxHp = e.MaxHp,
				IsBoss = e.IsBoss,
			}
		end
	end

	if not primaryEnemy and session.EnemyMaxHp > 0 and status == "Running" then
		primaryEnemy = {
			Name = session.EnemyName,
			Hp = math.max(0, math.floor(session.EnemyHp)),
			MaxHp = session.EnemyMaxHp,
			IsBoss = session.EnemyIsBoss,
		}
	end

	return {
		ExpeditionId = exp.Id,
		DungeonName = exp.DungeonName,
		Status = status,
		Nodes = StatCalculator.DeepCopy(exp.Nodes),
		CurrentNodeId = exp.CurrentNodeId,
		PendingBranchIds = exp.PendingBranchIds,
		StageIndex = (session :: any).StageIndex,
		TotalStages = (session :: any).TotalStages,
		StageLabel = (session :: any).StageLabel,
		StageType = (session :: any).StageType,
		Doors = (session :: any).Doors,
		ActiveHeroId = (session :: any).ActiveHeroId,
		AutoBattle = (session :: any).AutoBattle,
		LastActionAnim = (session :: any).LastActionAnim,
		Party = partyList,
		Enemy = primaryEnemy,
		Enemies = #enemiesList > 0 and enemiesList or nil,
		BossTelegraph = bossTelegraph,
		Stance = exp.Tactics.Stance,
		Speed = exp.Speed,
		Paused = exp.Paused,
		ConsumablesLeft = exp.ConsumablesLeft,
		Log = StatCalculator.DeepCopy(exp.Log),
		Report = report,
	}
end

-- ============================================================================
-- Stage depth & Atmospheric Doors helpers (2D Dungeon Delve)
-- ============================================================================

local function computeTotalStages(exp: Types.ExpeditionState): number
	local maxCol = 0
	for _, n in ipairs(exp.Nodes) do
		if n.Column > maxCol then
			maxCol = n.Column
		end
	end
	return math.max(1, maxCol + 1)
end

local function computeAvgPartyWis(rt: { [string]: any }): number
	local sum = 0
	local count = 0
	for _, u in pairs(rt) do
		if u.Alive then
			sum += (u.Wisdom or 10)
			count += 1
		end
	end
	return if count > 0 then math.floor(sum / count + 0.5) else 10
end

local function buildDoorOptions(exp: Types.ExpeditionState, nextIds: { string }, avgWis: number): { Types.DoorOption }
	local out: { Types.DoorOption } = {}
	for _, nid in ipairs(nextIds) do
		local n = findNode(exp, nid)
		if n then
			local hint = "Torches flicker beyond the iron-bound archway."
			local insight: string? = nil
			local danger: "Quiet" | "Danger" | "Treasure" | "Boss" = "Quiet"
			if n.Type == "Skirmish" then
				hint = "Scratching claws and hushed movement echo behind the stone."
				insight = if avgWis >= 13 then "[WIS] Skirmish Pack" else nil
				danger = "Danger"
			elseif n.Type == "Elite" then
				hint = "You sense a powerful, disciplined presence guarding this chamber."
				insight = if avgWis >= 13 then "[WIS] Elite Guardian" else nil
				danger = "Danger"
			elseif n.Type == "Hazard" then
				hint = "Cold drafts hiss from narrow slits along the archway."
				insight = if avgWis >= 13 then "[WIS] Trap Mechanism" else nil
				danger = "Danger"
			elseif n.Type == "Treasure" then
				hint = "The hall seems quiet — a faint metallic glint catches your torchlight."
				insight = if avgWis >= 13 then "[WIS] Relic Cache" else nil
				danger = "Treasure"
			elseif n.Type == "Boss" then
				hint = "An oppressive, ancient aura pulses beyond the great iron doors."
				insight = if avgWis >= 13 then "[WIS] Boss Sanctum" else nil
				danger = "Boss"
			end
			table.insert(out, {
				NodeId = n.Id,
				Label = n.Label,
				Hint = hint,
				WisdomInsight = insight,
				DangerHint = danger,
			})
		end
	end
	return out
end

local function runManualHeroAction(
	u: any,
	actionPayload: any,
	rt: { [string]: any },
	enemies: { any },
	ctx: StepContext,
	logFn: any,
	exp: Types.ExpeditionState
): (boolean, any?)
	local kind = (type(actionPayload) == "table" and actionPayload.Kind) or "Basic"
	local targetId = (type(actionPayload) == "table" and actionPayload.TargetId) or nil
	local skillName = (type(actionPayload) == "table" and actionPayload.SkillName) or nil

	local function findEnemyById(eid: string?): any?
		if eid then
			for _, e in ipairs(enemies) do
				if e.Alive and e.Id == eid then return e end
			end
		end
		return pickLivingEnemy(enemies)
	end

	local function findAllyById(aid: string?): any
		if aid and rt[aid] and rt[aid].Alive then
			return rt[aid]
		end
		return pickLowestHpLivingAlly(u, rt)
	end

	if kind == "Flask" then
		if exp.ConsumablesLeft > 0 then
			exp.ConsumablesLeft -= 1
			for _, ally in pairs(rt) do
				if ally.Alive then
					ally.Hp = math.min(ally.MaxHp, ally.Hp + math.floor(ally.MaxHp * 0.35))
				end
			end
			logFn("HEAL", string.format("%s used a Healing Flask! Living party restored 35%% HP.", u.Adv.Name))
			return true, { ActorId = u.Id, TargetId = u.Id, Kind = "Heal", Text = "FLASK +35%" }
		end
		return false, nil
	elseif kind == "Guard" then
		applyBuff(u, u, "Guard", 2, logFn, "SKILL")
		applyBuff(u, u, "Taunt", 2, logFn, "SKILL")
		grantShield(u, u, 0.14, logFn, "SKILL")
		u.Resource = math.min(u.MaxResource, u.Resource + 10)
		return true, { ActorId = u.Id, TargetId = u.Id, Kind = "Guard", Text = "GUARD" }
	elseif kind == "Skill" and type(skillName) == "string" then
		local sDef = findReadySkill(u, skillName)
		if sDef then
			local isSupport = (sDef.Category == "Heal" or sDef.Category == "Shield" or sDef.Category == "Buff" or sDef.Category == "Guard")
			local target = if isSupport then findAllyById(targetId) else findEnemyById(targetId)
			if target and castSkill(u, sDef, target, enemies, ctx, logFn) then
				return true, { ActorId = u.Id, TargetId = target.Id, Kind = if isSupport then "Heal" else "Skill", Text = sDef.Name }
			end
		end
	end

	-- Default: Basic Attack
	local enemyTarget = findEnemyById(targetId)
	if enemyTarget then
		local atkMod = ctx.stanceMods[1]
		basicAttack(u, enemyTarget, atkMod, ctx, logFn)
		return true, { ActorId = u.Id, TargetId = enemyTarget.Id, Kind = "Attack", Text = "STRIKE" }
	end
	return false, nil
end

-- ============================================================================
-- StartLiveSession (Stage-by-Stage 2D Dungeon Delve + Manual/Auto Combat)
-- ============================================================================

function DungeonEngine.StartLiveSession(
	player: Player,
	userId: number,
	state: Types.GuildState,
	exp: Types.ExpeditionState,
	tickEvent: RemoteEvent,
	onComplete: () -> ()
)
	local dungeonDef = DungeonsConfig.ById[exp.DungeonId]
	if not dungeonDef then
		return
	end
	if liveSessions[exp.Id] then
		return
	end

	local rt = createPartyRuntime(state, exp.PartyIds, exp)
	local totalStages = computeTotalStages(exp)
	local session: LiveSession = {
		ExpeditionId = exp.Id,
		Player = player,
		State = state,
		UserId = userId,
		Active = true,
		PendingBranch = false,
		ChosenBranchId = nil,
		PendingRetreat = false,
		PendingConsumable = false,
		EnemyHp = 0,
		EnemyMaxHp = 0,
		EnemyName = "",
		EnemyIsBoss = false,
		PartyRuntime = rt,
	}
	local sAny: any = session
	sAny.Enemies = {}
	sAny.AutoBattle = false
	sAny.SkipEncounter = false
	sAny.StageIndex = 1
	sAny.TotalStages = totalStages
	sAny.StageLabel = "Entrance"
	sAny.StageType = "Entry"
	sAny.Doors = nil
	sAny.ActiveHeroId = nil
	sAny.PendingHeroAction = nil
	sAny.LastActionAnim = nil

	liveSessions[exp.Id] = session
	exp.Status = "Active"

	local function waitForDoorChoice(nextIds: { string }): string?
		local avgWis = computeAvgPartyWis(rt)
		local doors = buildDoorOptions(exp, nextIds, avgWis)
		sAny.Doors = doors
		sAny.ActiveHeroId = nil
		sAny.LastActionAnim = nil
		exp.PendingBranchIds = nextIds
		session.PendingBranch = true
		session.ChosenBranchId = nil
		if #doors > 1 then
			appendLog(exp, "SYSTEM", string.format("Path splits ahead! %d doors stand before you.", #doors))
		else
			appendLog(exp, "SYSTEM", "Stage clear. Open the door ahead when ready to proceed.")
		end
		tickEvent:FireClient(player, buildTickPayload(exp, session, "DoorChoice", nil))
		while session.Active and session.PendingBranch and not session.PendingRetreat and player.Parent ~= nil do
			if session.PendingConsumable and exp.ConsumablesLeft > 0 then
				session.PendingConsumable = false
				exp.ConsumablesLeft -= 1
				for _, u in pairs(rt) do
					if u.Alive then
						u.Hp = math.min(u.MaxHp, u.Hp + math.floor(u.MaxHp * 0.35))
					end
				end
				appendLog(exp, "HEAL", "Used Healing Flask! Living party restored 35% HP.")
				tickEvent:FireClient(player, buildTickPayload(exp, session, "DoorChoice", nil))
			end
			task.wait(0.1)
		end
		sAny.Doors = nil
		exp.PendingBranchIds = nil
		if session.PendingRetreat then
			return nil
		end
		return session.ChosenBranchId or nextIds[1]
	end

	task.spawn(function()
		local currentNodeId = "n1"
		local outcome: "Victory" | "Retreated" | "Defeat" = "Victory"
		local roundNum = 0

		while session.Active and player.Parent ~= nil do
			if session.PendingRetreat then
				outcome = "Retreated"
				appendLog(exp, "SYSTEM", "Guildmaster ordered tactical retreat!")
				break
			end

			local node = findNode(exp, currentNodeId)
			if not node then
				break
			end
			exp.CurrentNodeId = node.Id
			node.Visited = true
			sAny.StageIndex = math.clamp(node.Column + 1, 1, totalStages)
			sAny.StageLabel = node.Label
			sAny.StageType = node.Type
			sAny.SkipEncounter = false

			local tierScale = 1.0 + (dungeonDef.Tier - 1) * 0.42
			local isBoss = (node.Type == "Boss")
			local isElite = (node.Type == "Elite")
			session.EnemyIsBoss = isBoss
			session.EnemyName = if isBoss then dungeonDef.BossName else dungeonDef.EnemyNames[math.random(1, #dungeonDef.EnemyNames)]

			if node.Type == "Entry" then
				sAny.Enemies = {}
				session.EnemyMaxHp = 0
				appendLog(exp, "INFO", string.format("Stage %d/%d — Entered %s.", sAny.StageIndex, totalStages, node.Label))
			elseif node.Type == "Treasure" then
				sAny.Enemies = {}
				session.EnemyMaxHp = 0
				local bonusGold = 120 * dungeonDef.Tier
				state.Gold += bonusGold
				appendLog(exp, "LOOT", string.format("Stage %d/%d — Discovered a relic vault (+%dg)!", sAny.StageIndex, totalStages, bonusGold))
			elseif node.Type == "Hazard" then
				sAny.Enemies = {}
				session.EnemyMaxHp = 0
				appendLog(exp, "INJURY", string.format("Stage %d/%d — Dungeon traps sprung in %s!", sAny.StageIndex, totalStages, node.Label))
				local hazardSev = (dungeonDef.Scouting and dungeonDef.Scouting.Hazard and dungeonDef.Scouting.Hazard.Severity) or "Low"
				local baseDmg = if hazardSev == "Low" then 6 elseif hazardSev == "Moderate" then 11 elseif hazardSev == "High" then 17 else 24
				local logFn = function(tag: any, text: string) appendLog(exp, tag, text) end
				for _, u in pairs(rt) do
					if u.Alive then
						local resist = u.RoleDef.HazardResist or 0
						local wisMult = 1.0
						if (u.Wisdom or 10) >= 14 then
							wisMult = 0.70
							appendLog(exp, "WISDOM", string.format("[WISDOM] %s anticipated the trap mechanism (-30%% hazard dmg)!", u.Adv.Name))
						elseif (u.Wisdom or 10) <= 8 then
							wisMult = 1.25
							appendLog(exp, "WISDOM", string.format("[WISDOM] %s blundered into the trap (+25%% hazard dmg)!", u.Adv.Name))
						end
						local dmg = math.max(1, math.floor(baseDmg * (1 - resist) * wisMult))
						dealDamageToUnit(u, dmg, node.Label, logFn)
						u.HazardDamageTaken = (u.HazardDamageTaken or 0) + dmg
					end
				end
				if countLivingParty(rt) == 0 then
					outcome = "Defeat"
					break
				end
			else
				local enemies = buildRoomEnemies(dungeonDef, node.Type, tierScale)
				sAny.Enemies = enemies
				session.EnemyMaxHp = enemies[1] and enemies[1].MaxHp or 0
				session.EnemyHp = session.EnemyMaxHp
				appendLog(exp, "INFO", string.format("Stage %d/%d — Engaged %s (%d enemies)!", sAny.StageIndex, totalStages, node.Label, #enemies))

				local logFn = function(tag: any, text: string)
					appendLog(exp, tag, text)
				end

				while session.Active and countLivingParty(rt) > 0 do
					local anyEnemyAlive = false
					for _, e in ipairs(enemies) do
						if e.Alive then anyEnemyAlive = true break end
					end
					if not anyEnemyAlive then break end
					if session.PendingRetreat then
						outcome = "Retreated"
						break
					end

					local atkMod, defMod, _ = computeStanceMods(exp.Tactics.Stance)
					local ctx: StepContext = {
						exp = exp,
						dungeonDef = dungeonDef,
						rt = rt,
						enemies = enemies,
						logFn = logFn,
						isBossOrElite = isBoss or isElite,
						isBossRoom = isBoss,
						stanceMods = { atkMod, defMod, 1 },
						roundNum = roundNum,
					}

					-- Skip Encounter: resolve remainder turn-by-turn into log immediately
					if sAny.SkipEncounter then
						local defeated, wiped = stepCombatRound(ctx)
						roundNum = ctx.roundNum
						if wiped then outcome = "Defeat"; break end
						if defeated then break end
						continue
					end

					-- Auto-Battle mode: execute full round with animation pacing
					if sAny.AutoBattle then
						if exp.Paused then
							tickEvent:FireClient(player, buildTickPayload(exp, session, "Running", nil))
							task.wait(0.2)
							continue
						end
						if session.PendingConsumable and exp.ConsumablesLeft > 0 then
							session.PendingConsumable = false
							exp.ConsumablesLeft -= 1
							for _, u in pairs(rt) do
								if u.Alive then u.Hp = math.min(u.MaxHp, u.Hp + math.floor(u.MaxHp * 0.35)) end
							end
							appendLog(exp, "HEAL", "Used Healing Flask! Party restored 35% HP.")
						end
						roundNum += 1
						local defeated, wiped = stepCombatRound(ctx)
						roundNum = ctx.roundNum
						sAny.LastActionAnim = { ActorId = "auto", Kind = "Attack", Text = "ROUND " .. tostring(roundNum) }
						if wiped then outcome = "Defeat"; break end
						if defeated then break end
						tickEvent:FireClient(player, buildTickPayload(exp, session, "Running", nil))
						task.wait(math.max(0.25, 0.70 / math.max(1, exp.Speed)))
						continue
					end

					-- MANUAL TURN-BASED MODE
					roundNum += 1
					-- 1. Tick round start (shared with Auto / stepCombatRound)
					local livingOrder = tickCombatRoundStart(rt, enemies)

					-- 2. Each living hero acts manually
					for _, u in ipairs(livingOrder) do
						if not session.Active or session.PendingRetreat or sAny.AutoBattle or sAny.SkipEncounter then break end
						if not u.Alive then continue end
						local liveE = false
						for _, e in ipairs(enemies) do if e.Alive then liveE = true break end end
						if not liveE then break end

						local skipTurn = evaluateHeroStatTriggers(u, enemies, ctx, logFn)
						if skipTurn then
							sAny.LastActionAnim = { ActorId = u.Id, Kind = "StatEvent", Text = "FALTER!" }
							tickEvent:FireClient(player, buildTickPayload(exp, session, "Running", nil))
							task.wait(0.45)
							continue
						end

						sAny.ActiveHeroId = u.Id
						sAny.PendingHeroAction = nil
						tickEvent:FireClient(player, buildTickPayload(exp, session, "PlayerTurn", nil))

						while session.Active and not session.PendingRetreat and not sAny.AutoBattle and not sAny.SkipEncounter and sAny.PendingHeroAction == nil and player.Parent ~= nil do
							task.wait(0.08)
						end

						if not session.Active or session.PendingRetreat or sAny.AutoBattle or sAny.SkipEncounter then
							break
						end

						local actionPayload = sAny.PendingHeroAction
						sAny.PendingHeroAction = nil
						sAny.ActiveHeroId = nil
						local _, anim = runManualHeroAction(u, actionPayload, rt, enemies, ctx, logFn, exp)
						sAny.LastActionAnim = anim
						tickEvent:FireClient(player, buildTickPayload(exp, session, "Running", nil))
						task.wait(0.32)
					end

					sAny.ActiveHeroId = nil
					if session.PendingRetreat then outcome = "Retreated"; break end
					if sAny.AutoBattle or sAny.SkipEncounter then continue end

					-- Check enemies defeated
					local enemiesLeft = false
					for _, e in ipairs(enemies) do if e.Alive then enemiesLeft = true break end end
					if not enemiesLeft then break end

					-- 3. Enemy turn phase (shared with Auto / stepCombatRound)
					runEnemyTurnPhase(rt, enemies, defMod, logFn, function(anim)
						sAny.LastActionAnim = anim
						tickEvent:FireClient(player, buildTickPayload(exp, session, "Running", nil))
						task.wait(0.28)
						return session.Active and not session.PendingRetreat
					end)
				end

				if session.PendingRetreat then
					outcome = "Retreated"
					break
				end
				if countLivingParty(rt) == 0 then
					outcome = "Defeat"
					break
				end
				appendLog(exp, "INFO", string.format("Cleared %s!", node.Label))
			end

			node.Cleared = true
			if #node.NextIds == 0 then
				outcome = "Victory"
				break
			else
				-- Always pause at DoorChoice (even for 1 door!) — never auto-skip!
				local chosen = waitForDoorChoice(node.NextIds)
				if not chosen then
					outcome = "Retreated"
					break
				end
				currentNodeId = chosen
			end
		end

		liveSessions[exp.Id] = nil
		if player.Parent ~= nil then
			local report = finalizeExpedition(userId, state, exp, dungeonDef, outcome, rt)
			local finalStatus: "Victory" | "Retreated" | "Defeat" = outcome
			tickEvent:FireClient(player, buildTickPayload(exp, session, finalStatus, report))
			onComplete()
		end
	end)
end

-- ============================================================================
-- HandleLiveCommand
-- ============================================================================

function DungeonEngine.HandleLiveCommand(expId: string, command: string, value: any): (boolean, string)
	local session = liveSessions[expId]
	if not session then
		return false, "Live session not active."
	end
	local exp = session.State.ActiveExpeditions[expId]
	if not exp then
		return false, "Expedition not found."
	end

	if command == "SetSpeed" then
		exp.Speed = math.clamp(tonumber(value) or 1, 1, 4)
		return true, "Speed set."
	elseif command == "TogglePause" then
		exp.Paused = not exp.Paused
		return true, if exp.Paused then "Paused." else "Resumed."
	elseif command == "SetStance" then
		if value == "Aggressive" or value == "Balanced" or value == "Cautious" or value == "LootFocused" then
			exp.Tactics.Stance = value
			appendLog(exp, "SYSTEM", "Tactical stance changed to " .. value .. ".")
			return true, "Stance updated."
		end
	elseif command == "UseConsumable" then
		if exp.ConsumablesLeft <= 0 then
			return false, "No flasks left."
		end
		session.PendingConsumable = true
		return true, "Healing Flask queued."
	elseif command == "ProceedDoor" or command == "ChooseBranch" then
		if session.PendingBranch and type(value) == "string" then
			session.ChosenBranchId = value
			session.PendingBranch = false
			return true, "Opening door..."
		end
	elseif command == "HeroAction" then
		if (session :: any).ActiveHeroId and type(value) == "table" then
			(session :: any).PendingHeroAction = value
			return true, "Action queued."
		end
		return false, "Not awaiting a hero action."
	elseif command == "ToggleAutoBattle" then
		(session :: any).AutoBattle = not (session :: any).AutoBattle
		appendLog(exp, "SYSTEM", if (session :: any).AutoBattle then "Auto-Battle engaged." else "Switched to Manual Turn-Based control.")
		return true, if (session :: any).AutoBattle then "Auto-Battle ON." else "Manual Mode ON."
	elseif command == "SkipEncounter" then
		(session :: any).SkipEncounter = true
		appendLog(exp, "SYSTEM", "Resolving encounter turn-by-turn...")
		return true, "Skipping encounter."
	elseif command == "Retreat" then
		session.PendingRetreat = true
		exp.Paused = false
		return true, "Retreat ordered."
	end
	return false, "Unknown command."
end

function DungeonEngine.CleanupPlayer(player: Player, state: Types.GuildState?)
	for id, session in pairs(liveSessions) do
		if session.Player == player then
			session.Active = false
			liveSessions[id] = nil
		end
	end
	if state then
		for expId, exp in pairs(state.ActiveExpeditions) do
			if exp.Tactics.Mode == "Live" then
				for _, pid in ipairs(exp.PartyIds) do
					local adv = state.Roster[pid]
					if adv and adv.AssignedExpeditionId == expId then
						adv.AssignedExpeditionId = nil
					end
				end
				state.ActiveExpeditions[expId] = nil
			end
		end
	end
end

return DungeonEngine

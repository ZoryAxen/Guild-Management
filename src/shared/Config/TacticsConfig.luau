--!strict

local Types = require(script.Parent.Parent.Types)

export type TacticalRoleDef = {
	Id: string,
	Name: string,
	ClassId: Types.AdventurerClass,
	Duty: Types.TacticalDuty,
	ShortDesc: string,
	AtkMult: number,
	DefMult: number,
	HealMult: number,
	CritBonus: number,
	MitigationBonus: number,
	ThreatWeight: number,
	HazardResist: number,
	LootBonus: number,
	ResourceRegenBonus: number,
	DefaultPriority: Types.TargetPriority,
	DefaultGambit: Types.GambitRule,
	PreferredCategories: { string },
}

local Roles: { TacticalRoleDef } = {
	-- Tank
	{
		Id = "tank_bulwark",
		Name = "Bulwark",
		ClassId = "Tank",
		Duty = "Defend",
		ShortDesc = "Stalwart defender who shields the line.",
		AtkMult = 0.85,
		DefMult = 1.35,
		HealMult = 0.90,
		CritBonus = 0.00,
		MitigationBonus = 0.20,
		ThreatWeight = 1.50,
		HazardResist = 0.15,
		LootBonus = 0.00,
		ResourceRegenBonus = 0.05,
		DefaultPriority = "Frontline",
		DefaultGambit = "GuardLowestAlly",
		PreferredCategories = { "Guard", "Shield", "Buff" },
	},
	{
		Id = "tank_vanguard",
		Name = "Vanguard",
		ClassId = "Tank",
		Duty = "Support",
		ShortDesc = "Balanced protector who disrupts the enemy.",
		AtkMult = 1.00,
		DefMult = 1.10,
		HealMult = 0.95,
		CritBonus = 0.05,
		MitigationBonus = 0.10,
		ThreatWeight = 1.20,
		HazardResist = 0.10,
		LootBonus = 0.05,
		ResourceRegenBonus = 0.10,
		DefaultPriority = "Frontline",
		DefaultGambit = "InterruptCaster",
		PreferredCategories = { "Attack", "Buff", "Interrupt" },
	},
	{
		Id = "tank_juggernaut",
		Name = "Juggernaut",
		ClassId = "Tank",
		Duty = "Attack",
		ShortDesc = "Relentless frontline damage dealer.",
		AtkMult = 1.15,
		DefMult = 1.00,
		HealMult = 0.85,
		CritBonus = 0.10,
		MitigationBonus = 0.05,
		ThreatWeight = 1.30,
		HazardResist = 0.05,
		LootBonus = 0.10,
		ResourceRegenBonus = 0.05,
		DefaultPriority = "Frontline",
		DefaultGambit = "ExecuteLowHp",
		PreferredCategories = { "Attack", "AoE" },
	},
	-- Warrior
	{
		Id = "war_shock",
		Name = "Shock Trooper",
		ClassId = "Warrior",
		Duty = "Attack",
		ShortDesc = "High-impact frontline attacker.",
		AtkMult = 1.20,
		DefMult = 0.85,
		HealMult = 0.80,
		CritBonus = 0.15,
		MitigationBonus = 0.00,
		ThreatWeight = 1.25,
		HazardResist = 0.00,
		LootBonus = 0.10,
		ResourceRegenBonus = 0.05,
		DefaultPriority = "Frontline",
		DefaultGambit = "ExecuteLowHp",
		PreferredCategories = { "Attack", "AoE" },
	},
	{
		Id = "war_bodyguard",
		Name = "Bodyguard",
		ClassId = "Warrior",
		Duty = "Defend",
		ShortDesc = "Durable guardian for the party.",
		AtkMult = 0.90,
		DefMult = 1.25,
		HealMult = 0.95,
		CritBonus = 0.00,
		MitigationBonus = 0.15,
		ThreatWeight = 1.40,
		HazardResist = 0.10,
		LootBonus = 0.00,
		ResourceRegenBonus = 0.05,
		DefaultPriority = "Frontline",
		DefaultGambit = "GuardLowestAlly",
		PreferredCategories = { "Guard", "Buff" },
	},
	{
		Id = "war_executioner",
		Name = "Executioner",
		ClassId = "Warrior",
		Duty = "Attack",
		ShortDesc = "Glass-cannon finisher vs low-HP foes.",
		AtkMult = 1.25,
		DefMult = 0.75,
		HealMult = 0.75,
		CritBonus = 0.20,
		MitigationBonus = -0.05,
		ThreatWeight = 1.10,
		HazardResist = -0.05,
		LootBonus = 0.15,
		ResourceRegenBonus = 0.00,
		DefaultPriority = "LowestHp",
		DefaultGambit = "ExecuteLowHp",
		PreferredCategories = { "Attack" },
	},
	-- Mage
	{
		Id = "mage_artillery",
		Name = "Artillery",
		ClassId = "Mage",
		Duty = "Attack",
		ShortDesc = "Long-range AoE burst specialist.",
		AtkMult = 1.25,
		DefMult = 0.70,
		HealMult = 0.70,
		CritBonus = 0.15,
		MitigationBonus = -0.10,
		ThreatWeight = 1.00,
		HazardResist = 0.00,
		LootBonus = 0.10,
		ResourceRegenBonus = 0.05,
		DefaultPriority = "Backline",
		DefaultGambit = "SaveBurstForBoss",
		PreferredCategories = { "AoE", "Attack", "Burst" },
	},
	{
		Id = "mage_duelist",
		Name = "Arcane Duelist",
		ClassId = "Mage",
		Duty = "Attack",
		ShortDesc = "Precision caster who interrupts foes.",
		AtkMult = 1.15,
		DefMult = 0.85,
		HealMult = 0.75,
		CritBonus = 0.20,
		MitigationBonus = -0.05,
		ThreatWeight = 0.90,
		HazardResist = 0.00,
		LootBonus = 0.10,
		ResourceRegenBonus = 0.10,
		DefaultPriority = "Backline",
		DefaultGambit = "InterruptCaster",
		PreferredCategories = { "Attack", "Interrupt" },
	},
	{
		Id = "mage_hexweaver",
		Name = "Hexweaver",
		ClassId = "Mage",
		Duty = "Support",
		ShortDesc = "Debuffer who weakens enemy casters.",
		AtkMult = 0.95,
		DefMult = 0.85,
		HealMult = 0.85,
		CritBonus = 0.10,
		MitigationBonus = 0.00,
		ThreatWeight = 0.80,
		HazardResist = 0.05,
		LootBonus = 0.05,
		ResourceRegenBonus = 0.15,
		DefaultPriority = "Backline",
		DefaultGambit = "None",
		PreferredCategories = { "Debuff", "Interrupt" },
	},
	-- Cleric
	{
		Id = "cleric_triage",
		Name = "Triage Healer",
		ClassId = "Cleric",
		Duty = "Defend",
		ShortDesc = "Emergency healer for critical allies.",
		AtkMult = 0.70,
		DefMult = 0.95,
		HealMult = 1.30,
		CritBonus = 0.00,
		MitigationBonus = 0.05,
		ThreatWeight = 0.70,
		HazardResist = 0.05,
		LootBonus = 0.00,
		ResourceRegenBonus = 0.15,
		DefaultPriority = "Backline",
		DefaultGambit = "EmergencyHeal55",
		PreferredCategories = { "Heal", "Shield" },
	},
	{
		Id = "cleric_wardkeeper",
		Name = "Wardkeeper",
		ClassId = "Cleric",
		Duty = "Support",
		ShortDesc = "Shield-focused support guardian.",
		AtkMult = 0.80,
		DefMult = 1.10,
		HealMult = 1.10,
		CritBonus = 0.05,
		MitigationBonus = 0.15,
		ThreatWeight = 0.75,
		HazardResist = 0.10,
		LootBonus = 0.00,
		ResourceRegenBonus = 0.10,
		DefaultPriority = "Backline",
		DefaultGambit = "GuardLowestAlly",
		PreferredCategories = { "Shield", "Buff" },
	},
	{
		Id = "cleric_battle",
		Name = "Battle Cleric",
		ClassId = "Cleric",
		Duty = "Attack",
		ShortDesc = "Combat-ready healer who strikes and mends.",
		AtkMult = 1.05,
		DefMult = 0.90,
		HealMult = 0.95,
		CritBonus = 0.10,
		MitigationBonus = 0.05,
		ThreatWeight = 0.90,
		HazardResist = 0.05,
		LootBonus = 0.05,
		ResourceRegenBonus = 0.05,
		DefaultPriority = "Frontline",
		DefaultGambit = "InterruptCaster",
		PreferredCategories = { "Attack", "Heal" },
	},
	-- Ranger
	{
		Id = "ranger_sniper",
		Name = "Sniper",
		ClassId = "Ranger",
		Duty = "Attack",
		ShortDesc = "High-crit single-target marksman.",
		AtkMult = 1.20,
		DefMult = 0.75,
		HealMult = 0.80,
		CritBonus = 0.20,
		MitigationBonus = -0.10,
		ThreatWeight = 0.90,
		HazardResist = 0.00,
		LootBonus = 0.15,
		ResourceRegenBonus = 0.05,
		DefaultPriority = "Backline",
		DefaultGambit = "ExecuteLowHp",
		PreferredCategories = { "Attack" },
	},
	{
		Id = "ranger_skirmisher",
		Name = "Skirmisher",
		ClassId = "Ranger",
		Duty = "Support",
		ShortDesc = "Mobile striker who weakens foes.",
		AtkMult = 1.05,
		DefMult = 0.85,
		HealMult = 0.85,
		CritBonus = 0.15,
		MitigationBonus = 0.00,
		ThreatWeight = 0.85,
		HazardResist = 0.05,
		LootBonus = 0.10,
		ResourceRegenBonus = 0.10,
		DefaultPriority = "Backline",
		DefaultGambit = "InterruptCaster",
		PreferredCategories = { "Attack", "Debuff" },
	},
	{
		Id = "ranger_trapper",
		Name = "Trapper",
		ClassId = "Ranger",
		Duty = "Defend",
		ShortDesc = "Hazard-resistant controller.",
		AtkMult = 0.95,
		DefMult = 0.95,
		HealMult = 0.90,
		CritBonus = 0.10,
		MitigationBonus = 0.10,
		ThreatWeight = 0.80,
		HazardResist = 0.20,
		LootBonus = 0.05,
		ResourceRegenBonus = 0.05,
		DefaultPriority = "Backline",
		DefaultGambit = "None",
		PreferredCategories = { "Debuff", "Guard" },
	},
	-- Summoner
	{
		Id = "sum_packmaster",
		Name = "Packmaster",
		ClassId = "Summoner",
		Duty = "Defend",
		ShortDesc = "Summoner whose familiars soak damage.",
		AtkMult = 0.90,
		DefMult = 1.15,
		HealMult = 0.85,
		CritBonus = 0.05,
		MitigationBonus = 0.15,
		ThreatWeight = 1.00,
		HazardResist = 0.10,
		LootBonus = 0.00,
		ResourceRegenBonus = 0.05,
		DefaultPriority = "Frontline",
		DefaultGambit = "GuardLowestAlly",
		PreferredCategories = { "Guard", "Attack" },
	},
	{
		Id = "sum_riftcaller",
		Name = "Riftcaller",
		ClassId = "Summoner",
		Duty = "Attack",
		ShortDesc = "Burst caster who saves power for bosses.",
		AtkMult = 1.20,
		DefMult = 0.80,
		HealMult = 0.80,
		CritBonus = 0.15,
		MitigationBonus = -0.05,
		ThreatWeight = 1.00,
		HazardResist = 0.00,
		LootBonus = 0.10,
		ResourceRegenBonus = 0.10,
		DefaultPriority = "Backline",
		DefaultGambit = "SaveBurstForBoss",
		PreferredCategories = { "AoE", "Burst" },
	},
	{
		Id = "sum_spiritbinder",
		Name = "Spiritbinder",
		ClassId = "Summoner",
		Duty = "Support",
		ShortDesc = "Team mana battery and debuffer.",
		AtkMult = 0.90,
		DefMult = 0.90,
		HealMult = 1.00,
		CritBonus = 0.10,
		MitigationBonus = 0.05,
		ThreatWeight = 0.75,
		HazardResist = 0.05,
		LootBonus = 0.05,
		ResourceRegenBonus = 0.20,
		DefaultPriority = "Backline",
		DefaultGambit = "None",
		PreferredCategories = { "Buff", "Debuff" },
	},
	-- Bard
	{
		Id = "bard_warchanter",
		Name = "Warchanter",
		ClassId = "Bard",
		Duty = "Attack",
		ShortDesc = "Damage-boosting battle singer.",
		AtkMult = 1.10,
		DefMult = 0.85,
		HealMult = 0.80,
		CritBonus = 0.20,
		MitigationBonus = 0.00,
		ThreatWeight = 0.85,
		HazardResist = 0.05,
		LootBonus = 0.10,
		ResourceRegenBonus = 0.15,
		DefaultPriority = "Backline",
		DefaultGambit = "SaveBurstForBoss",
		PreferredCategories = { "Buff", "Attack", "Burst" },
	},
	{
		Id = "bard_balladeer",
		Name = "Balladeer",
		ClassId = "Bard",
		Duty = "Support",
		ShortDesc = "Mana-restoring party healer.",
		AtkMult = 0.85,
		DefMult = 0.90,
		HealMult = 1.05,
		CritBonus = 0.10,
		MitigationBonus = 0.05,
		ThreatWeight = 0.70,
		HazardResist = 0.05,
		LootBonus = 0.05,
		ResourceRegenBonus = 0.20,
		DefaultPriority = "Backline",
		DefaultGambit = "None",
		PreferredCategories = { "Buff", "Heal" },
	},
	{
		Id = "bard_trickster",
		Name = "Trickster",
		ClassId = "Bard",
		Duty = "Support",
		ShortDesc = "Debuffer who interrupts enemy casters.",
		AtkMult = 1.00,
		DefMult = 0.80,
		HealMult = 0.90,
		CritBonus = 0.15,
		MitigationBonus = 0.00,
		ThreatWeight = 0.75,
		HazardResist = 0.00,
		LootBonus = 0.10,
		ResourceRegenBonus = 0.15,
		DefaultPriority = "Backline",
		DefaultGambit = "InterruptCaster",
		PreferredCategories = { "Debuff", "Interrupt" },
	},
}

local RoleById: { [string]: TacticalRoleDef } = {}
for _, role in ipairs(Roles) do
	RoleById[role.Id] = role
end

local RolesByClass: { [Types.AdventurerClass]: { TacticalRoleDef } } = {
	Tank = {},
	Warrior = {},
	Mage = {},
	Cleric = {},
	Ranger = {},
	Summoner = {},
	Bard = {},
}
for _, role in ipairs(Roles) do
	table.insert(RolesByClass[role.ClassId], role)
end

local DefaultRoleForClass: { [Types.AdventurerClass]: TacticalRoleDef } = {
	Tank = RoleById.tank_bulwark,
	Warrior = RoleById.war_shock,
	Mage = RoleById.mage_artillery,
	Cleric = RoleById.cleric_triage,
	Ranger = RoleById.ranger_sniper,
	Summoner = RoleById.sum_packmaster,
	Bard = RoleById.bard_warchanter,
}

local Priorities = {
	{ Id = "RoleDefault", Label = "Role Default", ShortLabel = "Role", Desc = "Use the tactical role's default target priority." },
	{ Id = "Frontline", Label = "Frontline", ShortLabel = "Front", Desc = "Prioritize frontline enemies." },
	{ Id = "Backline", Label = "Backline", ShortLabel = "Back", Desc = "Prioritize backline enemies." },
	{ Id = "LowestHp", Label = "Lowest HP", ShortLabel = "Low HP", Desc = "Target the enemy with the lowest HP." },
	{ Id = "Boss", Label = "Boss", ShortLabel = "Boss", Desc = "Focus the boss above all else." },
}

local Tempos = {
	{ Id = "Conserve", Label = "Conserve", ShortLabel = "Save", Desc = "Hold resources for critical moments." },
	{ Id = "Balanced", Label = "Balanced", ShortLabel = "Bal.", Desc = "Spend resources steadily across the expedition." },
	{ Id = "Unleash", Label = "Unleash", ShortLabel = "Go", Desc = "Spend resources aggressively as available." },
}

local Gambits = {
	{ Id = "None", Label = "None", ShortLabel = "-", Desc = "No automatic behavior; player commands manually." },
	{ Id = "SaveBurstForBoss", Label = "Save Burst for Boss", ShortLabel = "Boss Burst", Desc = "Hold burst skills for the boss encounter." },
	{ Id = "EmergencyHeal55", Label = "Emergency Heal 55%", ShortLabel = "Heal 55%", Desc = "Auto-heal an ally when HP drops below 55%." },
	{ Id = "GuardLowestAlly", Label = "Guard Lowest Ally", ShortLabel = "Guard Ally", Desc = "Guard the ally with the lowest HP." },
	{ Id = "InterruptCaster", Label = "Interrupt Caster", ShortLabel = "Interrupt", Desc = "Interrupt enemy casters when they charge." },
	{ Id = "ExecuteLowHp", Label = "Execute Low HP", ShortLabel = "Execute", Desc = "Finish off low-HP enemies." },
}

local ValidPriority: { [string]: boolean } = {
	RoleDefault = true,
	Frontline = true,
	Backline = true,
	LowestHp = true,
	Boss = true,
}

local ValidTempo: { [string]: boolean } = {
	Conserve = true,
	Balanced = true,
	Unleash = true,
}

local ValidGambit: { [string]: boolean } = {
	None = true,
	SaveBurstForBoss = true,
	EmergencyHeal55 = true,
	GuardLowestAlly = true,
	InterruptCaster = true,
	ExecuteLowHp = true,
}

local TacticsConfig = {
	Roles = Roles,
	RoleById = RoleById,
	RolesByClass = RolesByClass,
	DefaultRoleForClass = DefaultRoleForClass,
	Priorities = Priorities,
	Tempos = Tempos,
	Gambits = Gambits,
}

function TacticsConfig.GetRolesForClass(classId: Types.AdventurerClass): { TacticalRoleDef }
	return RolesByClass[classId] or {}
end

function TacticsConfig.GetRoleDef(roleId: string?): TacticalRoleDef?
	if not roleId then
		return nil
	end
	return RoleById[roleId]
end

function TacticsConfig.GetDefaultRoleForClass(classId: Types.AdventurerClass): TacticalRoleDef
	return DefaultRoleForClass[classId] or Roles[1]
end

function TacticsConfig.GetDefaultUnitPlan(classId: Types.AdventurerClass): Types.UnitTacticPlan
	local role = DefaultRoleForClass[classId] or Roles[1]
	return {
		RoleId = role.Id,
		TargetPriority = role.DefaultPriority,
		SkillTempo = "Balanced",
		Gambit = role.DefaultGambit,
	}
end

function TacticsConfig.SanitizeUnitPlan(classId: Types.AdventurerClass, raw: any): Types.UnitTacticPlan
	local default = TacticsConfig.GetDefaultUnitPlan(classId)
	if typeof(raw) ~= "table" then
		return default
	end
	local plan: Types.UnitTacticPlan = {
		RoleId = if typeof(raw.RoleId) == "string" then raw.RoleId else default.RoleId,
		TargetPriority = raw.TargetPriority or default.TargetPriority,
		SkillTempo = raw.SkillTempo or default.SkillTempo,
		Gambit = raw.Gambit or default.Gambit,
	}
	if TacticsConfig.GetRoleDef(plan.RoleId) == nil then
		plan.RoleId = default.RoleId
	end
	if not ValidPriority[plan.TargetPriority] then
		plan.TargetPriority = default.TargetPriority
	end
	if not ValidTempo[plan.SkillTempo] then
		plan.SkillTempo = default.SkillTempo
	end
	if not ValidGambit[plan.Gambit] then
		plan.Gambit = default.Gambit
	end
	return plan
end

return TacticsConfig

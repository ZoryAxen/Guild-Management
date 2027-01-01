--!strict

export type CoreStatKey = "STR" | "DEX" | "INT" | "VIT" | "WIS" | "LCK"

export type CoreStats = {
	STR: number,
	DEX: number,
	INT: number,
	VIT: number,
	WIS: number,
	LCK: number,
}

export type HiddenMentalStats = {
	Bravery: number,
	Tactics: number,
	Composure: number,
}

export type PotentialGrade = "D" | "C" | "B" | "A" | "S"

export type AdventurerClass =
	"Tank"
	| "Warrior"
	| "Mage"
	| "Cleric"
	| "Ranger"
	| "Summoner"
	| "Bard"

export type HiddenTraitId =
	"InjuryProne"
	| "IronBody"
	| "Greedy"
	| "Loyal"
	| "BigGame"
	| "Choker"
	| "Prodigy"
	| "LootSense"

export type EquipmentSlot = "Weapon" | "Armor" | "Artifact"

export type ItemRarity = "Common" | "Uncommon" | "Rare" | "Epic" | "Legendary"

export type SquadRolePromise = "Star" | "Regular" | "Rotation" | "Prospect"

export type ExpeditionStance = "Aggressive" | "Balanced" | "Cautious" | "LootFocused"

export type ResolutionMode = "Live" | "Auto"

export type TargetPriority = "RoleDefault" | "Frontline" | "Backline" | "LowestHp" | "Boss"

export type SkillTempo = "Conserve" | "Balanced" | "Unleash"

export type GambitRule =
	"None"
	| "SaveBurstForBoss"
	| "EmergencyHeal55"
	| "GuardLowestAlly"
	| "InterruptCaster"
	| "ExecuteLowHp"

export type TacticalDuty = "Defend" | "Support" | "Attack"

export type UnitTacticPlan = {
	RoleId: string,
	TargetPriority: TargetPriority,
	SkillTempo: SkillTempo,
	Gambit: GambitRule,
}

export type EnemyArchetype = "Brute" | "Caster" | "Flanker" | "Skirmisher" | "Boss"

export type LiveEnemyState = {
	Id: string,
	Name: string,
	Archetype: EnemyArchetype,
	Hp: number,
	MaxHp: number,
	IsBoss: boolean,
	Alive: boolean,
	ChargingText: string?,
	Debuffs: { string }?,
}

export type UnitCombatAnalytics = {
	Name: string,
	ClassId: AdventurerClass,
	RoleName: string,
	DamageDealt: number,
	DamageTaken: number,
	DamageMitigated: number,
	EffectiveHealing: number,
	Overhealing: number,
	SkillsCast: number,
	Kills: number,
	Interrupts: number,
	Rating: number,
	CauseOfDown: string?,
}

export type ExpeditionAnalytics = {
	TotalRounds: number,
	RoomsCleared: number,
	TotalRooms: number,
	TotalDamageDealt: number,
	TotalDamageTaken: number,
	TotalDamageMitigated: number,
	TotalEffectiveHealing: number,
	TotalOverhealing: number,
	TotalSkillsCast: number,
	InterruptsLanded: number,
	HazardDamageTaken: number,
	TacticalVerdict: string,
	UnitAnalytics: { [string]: UnitCombatAnalytics },
}

export type FacilityId =
	"Quarters"
	| "TrainingGrounds"
	| "Infirmary"
	| "ScoutingBureau"
	| "Treasury"

export type ItemData = {
	Id: string,
	TemplateId: string,
	Name: string,
	Slot: EquipmentSlot,
	Rarity: ItemRarity,
	BaseValue: number,
	StatBonuses: { [string]: number },
	PassiveId: string?,
	PassiveDescription: string?,
	Description: string,
}

export type ArmoryOffer = {
	OfferId: string,
	Item: ItemData,
	Price: number,
	Purchased: boolean,
}

export type ContractData = {
	WeeklyWage: number,
	YearsRemaining: number,
	ExpiryDay: number,
	RolePromise: SquadRolePromise,
	BuyoutClause: number?,
}

export type InjuryData = {
	Name: string,
	Severity: "Minor" | "Moderate" | "Severe",
	DaysRemaining: number,
	TotalDays: number,
}

export type AdventurerData = {
	Id: string,
	Name: string,
	ClassId: AdventurerClass,
	Age: number,
	Tier: number,
	Stats: CoreStats,
	MentalStats: HiddenMentalStats,
	Overall: number,
	Potential: PotentialGrade,
	PotentialCap: number,
	HiddenTraits: { HiddenTraitId },
	PassiveName: string,
	PassiveDescription: string,
	ActiveSkills: { string },
	LegendarySkill: string?,
	Equipment: {
		Weapon: string?,
		Armor: string?,
		Artifact: string?,
	},
	Morale: number,
	Condition: number,
	Xp: number,
	Level: number,
	Fame: number,
	Valuation: number,
	Contract: ContractData,
	Injury: InjuryData?,
	IsDead: boolean,
	TransferListed: boolean,
	AskingPrice: number?,
	IsMercenary: boolean,
	MercenaryFee: number?,
	MercenaryLootCut: number?,
	AssignedExpeditionId: string?,
	TrainingTaskId: string?,
	LastRating: number?,
	ExpeditionsCompleted: number,
	UnmetPromiseCount: number,
	RetirementPrompted: boolean,
	LastDeployedDay: number,
	JoinedDay: number,
	Scars: { string },
	KillCount: number,
	ClutchSaves: number,
	Bonds: { { PartnerId: string, PartnerName: string, Kind: "Bond" | "Rivalry", Level: number } },
	DelvesObserved: number,
	MentalRevealStage: number,
}

export type ScoutedAdventurerView = {
	Id: string,
	Name: string,
	ClassId: AdventurerClass,
	Age: number,
	Tier: number,
	IsOwned: boolean,
	IsMercenary: boolean,
	ScoutProgress: number,
	Clarity: number,
	ExactStats: CoreStats?,
	StatRanges: { [string]: { Min: number, Max: number } }?,
	ExactOverall: number?,
	OverallRange: { Min: number, Max: number }?,
	ExactPotential: PotentialGrade?,
	PotentialRange: string?,
	MentalStats: HiddenMentalStats?,
	MentalStatsRevealed: boolean,
	MentalRevealStage: number,
	MentalWarnings: { string },
	HiddenTraits: { HiddenTraitId }?,
	TraitsRevealed: boolean,
	PassiveName: string?,
	PassiveDescription: string?,
	ActiveSkills: { string }?,
	SkillsRevealed: boolean,
	LegendarySkill: string?,
	Equipment: {
		Weapon: string?,
		Armor: string?,
		Artifact: string?,
	},
	Morale: number,
	Condition: number,
	Level: number,
	Fame: number,
	Valuation: number,
	AskingPrice: number,
	Contract: ContractData,
	Injury: InjuryData?,
	IsDead: boolean,
	TransferListed: boolean,
	MercenaryFee: number?,
	MercenaryLootCut: number?,
	AssignedExpeditionId: string?,
	TrainingTaskId: string?,
	LastRating: number?,
	ExpeditionsCompleted: number,
	JoinedDay: number,
	Scars: { string },
	KillCount: number,
	ClutchSaves: number,
	Bonds: { { PartnerId: string, PartnerName: string, Kind: "Bond" | "Rivalry", Level: number } },
	DelvesObserved: number,
}

export type MarketListing = {
	Id: string,
	Adventurer: AdventurerData,
	AskingPrice: number,
	ScoutProgress: number,
	IsScouting: boolean,
	SourceGuildName: string,
}

export type MercenaryListing = {
	Id: string,
	Adventurer: AdventurerData,
	RentalFee: number,
	LootCut: number,
}

export type StaffMember = {
	Id: string,
	Name: string,
	Role: FacilityId,
	Rating: number,
	WeeklySalary: number,
	IsRetiredVeteran: boolean,
	SourceAdventurerName: string?,
}

export type FacilityState = {
	Id: FacilityId,
	Level: number,
	Staff: StaffMember?,
}

export type GuildModifiers = {
	RosterCap: number,
	MaxConcurrentSquads: number,
	MoraleBaseline: number,
	WageUpkeepMult: number,
	XpMultiplier: number,
	BreakthroughBonus: number,
	InjuryRecoveryMult: number,
	DeathSaveBonus: number,
	ScoutingClarity: number,
	ScoutingSpeed: number,
	EarlyMentalRevealBonus: number,
	AppraisalMult: number,
	PassiveWeeklyGold: number,
	WeeklyFacilityUpkeep: number,
}

export type DungeonNodeType = "Entry" | "Skirmish" | "Hazard" | "Treasure" | "Elite" | "Boss"

export type DungeonNode = {
	Id: string,
	Column: number,
	Row: number,
	Type: DungeonNodeType,
	Label: string,
	NextIds: { string },
	Visited: boolean,
	Cleared: boolean,
}

export type DungeonDef = {
	Id: string,
	Name: string,
	Subtitle: string,
	Tier: number,
	RecommendedOvr: number,
	DurationDays: number,
	MinParty: number,
	MaxParty: number,
	IsMilestone: boolean,
	MilestoneOrder: number?,
	BaseGoldReward: number,
	BaseXpReward: number,
	ArtifactDropChance: number,
	EnemyNames: { string },
	BossName: string,
	MortalityRisk: number,
	Description: string,
	Topology: {
		{
			Id: string,
			Column: number,
			Row: number,
			Type: "Entry" | "Skirmish" | "Hazard" | "Treasure" | "Elite" | "Boss",
			Label: string,
			NextIds: { string },
		}
	}?,
	Scouting: {
		PrimaryDamage: string,
		Summary: string,
		RecommendedCounters: { string },
		Enemies: {
			{
				Name: string,
				Archetype: "Brute" | "Caster" | "Flanker" | "Skirmisher",
				HpMult: number,
				AtkMult: number,
				DefMult: number,
				Trait: string,
				ThreatNote: string,
				CanCharge: boolean?,
				ChargeName: string?,
			}
		},
		BossMechanic: {
			Name: string,
			TelegraphName: string,
			ChargeEveryRounds: number,
			DamageMult: number,
			IsAoE: boolean,
			Interruptible: boolean,
			Description: string,
			CounterHint: string,
		},
		Hazard: {
			Name: string,
			DamageType: string,
			Severity: "Low" | "Moderate" | "High" | "Extreme",
			MitigationHint: string,
		},
	}?,
}

export type FormationRow = "Front" | "Back"

export type DoorOption = {
	NodeId: string,
	Label: string,
	Hint: string,
	WisdomInsight: string?,
	DangerHint: "Quiet" | "Danger" | "Treasure" | "Boss",
}

export type ExpeditionTactics = {
	Stance: ExpeditionStance,
	RetreatHpPct: number,
	Mode: ResolutionMode,
	UnitPlans: { [string]: UnitTacticPlan }?,
	Formation: { [string]: FormationRow }?,
}

export type CombatLogEntry = {
	Timestamp: number,
	Tag: "INFO" | "ATK" | "HEAL" | "CRIT" | "LOOT" | "INJURY" | "DEATH" | "BREAKTHROUGH" | "SYSTEM" | "SKILL" | "BURST" | "LEGENDARY" | "INTERRUPT" | "BOSS" | "BRAVERY" | "TACTICS" | "WISDOM" | "COMPOSURE" | "DEATHBLOW",
	Text: string,
}

export type LiveUnitState = {
	Id: string,
	Name: string,
	ClassId: AdventurerClass,
	Hp: number,
	MaxHp: number,
	Alive: boolean,
	Injured: boolean,
	Rating: number,
	Resource: number?,
	MaxResource: number?,
	Shield: number?,
	RoleName: string?,
	ActiveEffects: { string }?,
	Formation: FormationRow?,
	Incapacitated: boolean?,
	Dead: boolean?,
	AvailableSkills: { { Name: string, Category: string, Cost: number, Cooldown: number, Ready: boolean, IsAoE: boolean? } }?,
}

export type ExpeditionReport = {
	ExpeditionId: string,
	DungeonId: string,
	DungeonName: string,
	Outcome: "Victory" | "Retreated" | "Defeat",
	CompletedDay: number,
	GoldEarned: number,
	MercenaryCutPaid: number,
	XpEarned: number,
	LootItems: { ItemData },
	PartyRatings: { [string]: { Name: string, ClassId: AdventurerClass, Rating: number, XpGained: number, LevelUp: boolean, Breakthrough: string? } },
	Injuries: { { Name: string, InjuryName: string, Days: number } },
	Deaths: { string },
	Revivals: { string },
	LogSummary: { CombatLogEntry },
	MilestoneUnlocked: number?,
	Analytics: ExpeditionAnalytics?,
}

export type ExpeditionContextKind = "Standard" | "SideContract" | "Salvage" | "Vanguard" | "CalamityStage1" | "CalamityStage2"

export type ExpeditionState = {
	Id: string,
	DungeonId: string,
	DungeonName: string,
	PartyIds: { string },
	Tactics: ExpeditionTactics,
	StartedDay: number,
	TotalDays: number,
	DaysRemaining: number,
	Status: "Active" | "AwaitingLive" | "Completed",
	Nodes: { DungeonNode },
	CurrentNodeId: string,
	PendingBranchIds: { string }?,
	ConsumablesLeft: number,
	Log: { CombatLogEntry },
	Speed: number,
	Paused: boolean,
	IsMilestone: boolean,
	ContextKind: ExpeditionContextKind?,
	ContextRefId: string?,
}

export type LiveExpeditionTickPayload = {
	ExpeditionId: string,
	DungeonName: string,
	Status: "Running" | "PlayerTurn" | "DoorChoice" | "Branch" | "Victory" | "Retreated" | "Defeat",
	Nodes: { DungeonNode },
	CurrentNodeId: string,
	PendingBranchIds: { string }?,
	StageIndex: number?,
	TotalStages: number?,
	StageLabel: string?,
	StageType: string?,
	Doors: { DoorOption }?,
	ActiveHeroId: string?,
	AutoBattle: boolean?,
	LastActionAnim: {
		ActorId: string,
		TargetId: string?,
		Kind: "Attack" | "Skill" | "Heal" | "Guard" | "EnemyHit" | "StatEvent" | "Deathblow",
		Text: string?,
	}?,
	Party: { LiveUnitState },
	Enemy: { Name: string, Hp: number, MaxHp: number, IsBoss: boolean }?,
	Enemies: { LiveEnemyState }?,
	BossTelegraph: string?,
	Stance: ExpeditionStance,
	Speed: number,
	Paused: boolean,
	ConsumablesLeft: number,
	Log: { CombatLogEntry },
	Report: ExpeditionReport?,
}

export type InboxChoice = {
	Id: string,
	Label: string,
	Style: "Primary" | "Success" | "Danger" | "Secondary",
	Hint: string?,
}

export type InboxEvent = {
	Id: string,
	Day: number,
	Category: "Transfer" | "Poach" | "Morale" | "Injury" | "Retirement" | "Contract" | "Expedition" | "Finance" | "Milestone" | "Calamity" | "Salvage" | "System",
	Title: string,
	Body: string,
	Read: boolean,
	RequiresResponse: boolean,
	Resolved: boolean,
	ExpiresOnDay: number?,
	Choices: { InboxChoice }?,
	Meta: { [string]: any }?,
	Report: ExpeditionReport?,
}

export type ChronicleEntry = {
	Id: string,
	Day: number,
	Tag: "Rival" | "Calamity" | "Guild" | "World",
	Text: string,
}

export type PinnedDeadline = {
	Id: string,
	Label: string,
	TargetDay: number,
	DaysLeft: number,
	Kind: "Wage" | "Vanguard" | "Calamity" | "Contract" | "Salvage" | "Quest" | "Training" | "Scout",
}

export type SideContractCategory = "PowerUp" | "Sabotage" | "Vanguard"

export type SideContract = {
	Id: string,
	Title: string,
	Category: SideContractCategory,
	DungeonId: string,
	DurationDays: number,
	RiskRating: "Low" | "Moderate" | "High" | "Extreme",
	RecommendedOvr: number,
	GoldReward: number,
	XpReward: number,
	TargetAspectId: string?,
	ExpiresOnDay: number,
	Description: string,
	ImpactLabel: string,
	Completed: boolean,
}

export type SalvageContract = {
	Id: string,
	DungeonId: string,
	DungeonName: string,
	Tier: number,
	CreatedDay: number,
	ExpiresOnDay: number,
	FallenNames: { string },
	Items: { ItemData },
	Attempted: boolean,
}

export type TrainingAssignment = {
	Id: string,
	AdvId: string,
	FocusStat: CoreStatKey | "Sparring",
	StartedDay: number,
	DaysRemaining: number,
	TotalDays: number,
}

export type GuildLoanState = {
	Principal: number,
	RemainingOwed: number,
	TakenDay: number,
	InterestRate: number,
}

export type CalamityLordId = "iron_warlord" | "mire_sovereign" | "hollow_choir"

export type CalamityAspectState = {
	Id: string,
	Name: string,
	EffectSummary: string,
	Neutralized: boolean,
	NeutralizedDay: number?,
}

export type CalamityRelayState = {
	Active: boolean,
	Stage: "Stage1" | "BenchSwap" | "Stage2",
	Mode: ResolutionMode,
	Stage1PartyIds: { string },
	ExhaustedIds: { string },
	Stage1Summary: string?,
	Stage1HpMap: { [string]: number }?,
}

export type CalamityState = {
	YearNumber: number,
	LordId: CalamityLordId,
	LordName: string,
	LordTitle: string,
	RaidDay: number,
	Aspects: { CalamityAspectState },
	EnragedDesperation: boolean,
	VanguardStatus: { [number]: "Pending" | "Active" | "Cleared" | "Skipped" },
	Relay: CalamityRelayState?,
	CampaignOutcome: ("Victory" | "Defeat")?,
	CampaignScarDaysLeft: number,
	IronmanMode: boolean,
	InOffSeason: boolean,
	VictoriesCount: number,
}

export type RivalGuildSummary = {
	Id: string,
	Name: string,
	Tier: number,
	Prestige: number,
	Focus: string,
	HotProspectNote: string?,
}

export type ExpeditionRiskPreview = {
	WinChancePct: number,
	CasualtyRisk: "Low" | "Moderate" | "High" | "Extreme",
	ConfidenceLabel: string,
	Warnings: { string },
	RecommendedOvr: number,
	SquadOvr: number,
}

export type InterruptPrefs = {
	PauseOnInjuryRecovered: boolean,
}

export type HallOfLegendsEntry = {
	Id: string,
	Name: string,
	ClassId: AdventurerClass,
	PeakOverall: number,
	Potential: PotentialGrade,
	RetiredAge: number,
	RetiredDay: number,
	LegendarySkill: string?,
	ExpeditionsCompleted: number,
	Fame: number,
}

export type FallenHeroEntry = {
	Id: string,
	Name: string,
	ClassId: AdventurerClass,
	Overall: number,
	DungeonName: string,
	CauseOfDeath: string,
	FallenDay: number,
	TenureDays: number,
	KillCount: number,
}

export type GuildState = {
	SchemaVersion: number,
	GuildName: string,
	Gold: number,
	Prestige: number,
	GuildTier: number,
	CurrentDay: number,
	HighestMilestone: number,
	Roster: { [string]: AdventurerData },
	Inventory: { [string]: ItemData },
	Facilities: { [FacilityId]: FacilityState },
	MarketListings: { MarketListing },
	MercenaryListings: { MercenaryListing },
	ArmoryOffers: { ArmoryOffer },
	ActiveExpeditions: { [string]: ExpeditionState },
	Inbox: { InboxEvent },
	Chronicle: { ChronicleEntry },
	SideContracts: { SideContract },
	SalvageContracts: { SalvageContract },
	ActiveTraining: { TrainingAssignment },
	GuildLoan: GuildLoanState?,
	Calamity: CalamityState,
	RivalGuilds: { RivalGuildSummary },
	HallOfLegends: { HallOfLegendsEntry },
	FallenMemorial: { FallenHeroEntry },
	InterruptPrefs: InterruptPrefs,
	WeeklyLastIncome: number,
	WeeklyLastExpense: number,
	LastMarketRefreshDay: number,
	SeedCounter: number,
}

export type ClientStateSnapshot = {
	GuildName: string,
	Gold: number,
	Prestige: number,
	GuildTier: number,
	CurrentDay: number,
	Year: number,
	DayOfYear: number,
	FormattedDate: string,
	HighestMilestone: number,
	WeeklyWages: number,
	WeeklyUpkeep: number,
	WeeklyPassiveIncome: number,
	WeeklyLastIncome: number,
	WeeklyLastExpense: number,
	Modifiers: GuildModifiers,
	Roster: { ScoutedAdventurerView },
	Inventory: { ItemData },
	Facilities: { [FacilityId]: FacilityState },
	MarketListings: { { Id: string, View: ScoutedAdventurerView, AskingPrice: number, ScoutProgress: number, IsScouting: boolean, SourceGuildName: string } },
	MercenaryListings: { { Id: string, View: ScoutedAdventurerView, RentalFee: number, LootCut: number } },
	ArmoryOffers: { ArmoryOffer },
	ActiveExpeditions: { ExpeditionState },
	Inbox: { InboxEvent },
	Chronicle: { ChronicleEntry },
	HasUrgentInbox: boolean,
	UnreadInboxCount: number,
	PinnedDeadlines: { PinnedDeadline },
	AllDeadlines: { PinnedDeadline },
	SideContracts: { SideContract },
	SalvageContracts: { SalvageContract },
	ActiveTraining: { TrainingAssignment },
	GuildLoan: GuildLoanState?,
	CanTakeLoan: boolean,
	LoanMaxAvailable: number,
	Calamity: CalamityState,
	RivalGuilds: { RivalGuildSummary },
	HallOfLegends: { HallOfLegendsEntry },
	FallenMemorial: { FallenHeroEntry },
	InterruptPrefs: InterruptPrefs,
}

return nil

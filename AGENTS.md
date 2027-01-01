# Guildmaster Chronicles — Agent Notes

## Toolchain & Shell (Windows PowerShell 5.1)
- Do NOT use `python`, `python3`, or `py` (Windows Store stubs). Use `node` for scripts/audits.
- Do NOT use `&&` / `||` in shell commands; use `;` and check `$LASTEXITCODE`.
- Build: `rojo build -o build/GuildManager.rbxl` (`rojo 7.8.1` in `aftman.toml`).
- Audit: `node scripts/audit.js` | Regression: `node scripts/test_regression.js`.
- Headless suite: `node tests/run_tests.js` | Visual diff: `node tests/visual/run_visual.js` (never run `--update-baselines` without explicit user approval).
- Not installed: `luau`, `luau-analyze`, `lune`, `selene`, `stylua`.

## Layout
- `src/shared/` — `Types.luau`, `Config/{Classes,Dungeons,Facilities,Game,Items,Skills,Tactics}Config.luau`, `Util/{StatCalculator,Remotes}.luau`
- `src/server/` — `Main.server.luau` (27 actions), `Services/{AdventurerGenerator,CalamityService,DayCycleService,DungeonEngine,EventService,FacilityService,MarketService,RivalGuildService,SaveService}.luau`, `Tests/RegressionRunner.luau`
- `src/client/` — `Main.client.luau`, `Controllers/{InputPromptService,SettingsStore,StateStore}.luau`, `UI/{Theme,AppShell}.luau`, `UI/Components/{NotificationQueue,TooltipController,TomeDrawer}.luau`, `UI/Views/{Portal,Inbox,Squad,Dungeons,Market,Facilities,WarLedger}View.luau`, `UI/Views/{LiveExpeditionModal,SettingsModal}.luau`, `Tests/UIRegressionCheck.luau`
- Docs: `docs/DESIGN_ARCHITECTURE.md` (high-level overview).

## Strict Rules
- Strict `--!strict` Luau. Zero `rbxassetid://` placeholders. Zero raw emoji icons in UI.
- `script.Parent` for a `ModuleScript` is its containing folder.
- Solo calendar strictly uses **Years & Days**; reserve **"Season"** for Online Play only.
- Fog-of-war is server-enforced via `AdventurerGenerator.BuildScoutedView`; never send raw market `AdventurerData`.
- Client UI dispatches via `StateStore.Dispatch("<Action>", payload)`; keep in sync with `Main.server.luau`.
- Pure 2D UI management game: no 3D Workspace assets/cameras; `Players.CharacterAutoLoads = false`.
- **Human-only file (DO NOT READ)**: Never read, grep, or inspect `docs/INNER_WORKINGS_VISUAL.html`; it is solely for the user's visual reference. Read `src/` directly by symbol name instead.

## Mandatory Regression Testing Rules
1. **No untested logic changes:** Any modification to calendar timing, wages, scouting, combat math, Deathblow/permadeath, Retreat/Salvage, War Ledger/Sabotage, or NPC market logic must keep existing tests passing and add/update deterministic seeded tests for the changed behavior.
2. **Never hide regressions:** Never delete, skip, mock out, or loosen an existing failing test to make the suite pass. Fix the regression or stop and explain explicitly why the requirement intentionally changed.
3. **Update tests whenever a bug is fixed:** Every confirmed gameplay or UI bug fix must include one new permanent regression test that would have caught it.
4. **Always run the full headless suite:** Run `node tests/run_tests.js` (static audit, unit/scenario tests, 10-year Monte Carlo soak test, and save-fixture load tests) after each phase and report exact pass/fail results.
5. **Visual diff check for UI/scene/asset edits:** Whenever UI layouts, fonts, shaders, sprites, icons, or combat scenes change, run `node tests/visual/run_visual.js` (`1920x1080` and `1280x720` diffs + asset sanity), list every changed screenshot, and never run `--update-baselines` without explicit user approval.
6. **Keep commits/steps reviewable:** Work one phase at a time and report exact files changed + test results before moving on.

## State-Mutation Ordering Invariants
- Call `OnlineService.RecordMilestoneEcho` **before** dismissing rented mercenaries (Echo only overwrites when `TeamPower >= existing`).
- Enforce `AssignedExpeditionId ~= nil` deployment locks in `EventService` (transfer/poach/retirement), `MarketService` (equip/unequip/transfer), and `OnlineService` (auction listing).
- Clear stale `Mode == "Live"` expeditions and release `AssignedExpeditionId` locks both in `DungeonEngine.CleanupPlayer(player, state)` on disconnect and during `PlayerAdded` save load recovery.
- Permadeath gear invariant: `Victory` returns dead heroes' equipped items to `state.Inventory`; `Defeat` destroys all equipped items on every party member brought into the run.
- `OnlineService.ListOnGlobalAuction` must clear `adv.Equipment` when listing to prevent item duplication; `BuyGlobalAuction` must enforce `RosterCap`.
- Suppress/defer `StateStore.Subscribe` background re-renders while `LiveExpeditionModal` is open so Live ticks are never clobbered.
- `buildDoorOptions` / `waitForDoorChoice` must always pause at `DoorChoice` in Live mode even when `#NextIds == 1` (never auto-skip single-door stages).
- `evaluateHeroStatTriggers` runs once per living hero turn before action selection (in both Auto and Manual Live); high-Bravery 1-HP Last Stand (`LastStandUsed`) triggers at most once per delve.

## Architectural Sharp Edges & Pitfalls
- **Single combat loop source of truth**: `tickCombatRoundStart` and `runEnemyTurnPhase` in `DungeonEngine.luau` are shared by both `stepCombatRound` (Auto/Skip/Auto-Battle) and `StartLiveSession` (Manual Live). Edit those shared helpers so both modes remain in parity.
- `applyMitigation` is single-pass (`Def` + `Guard`/`ShieldWall` + `+8%` Frontline Tank/Warrior) and must run before HP/Shield subtraction.
- Whenever `enemy.Hp` is clamped to `0` (including Bleed ticks and direct damage), also set `enemy.Alive = false`.
- **Declaration order**: Declare local helpers (`hasTrait`, `hasPassive`, `evaluateHeroStatTriggers`, `tickCombatRoundStart`, `runEnemyTurnPhase`, topology builders) above all call sites (`audit.js` enforces this).
- **Luau syntax**: Never place a leading `;` immediately after `then` (e.g., `then ;(x :: any).Y = ...` fails to parse).
- **Types**: Always qualify `Types.*` in files that `require(Types)`.
- **Roblox UI API traps** (`audit.js` guarded): `UISizeConstraint` uses `MinSize`/`MaxSize` (`Vector2`), never `MinWidth`/`MaxWidth`; `UIListLayout` uses `Padding` (`UDim`), never `Spacing`; `ScreenGui` has no `.ZIndex`.
- `UIListLayout` with `HorizontalAlignment.Right` requires explicit `SortOrder = Enum.SortOrder.LayoutOrder`.
- `Theme.MakeLabel` enforces a `math.max(14, textSize)` floor; containers holding labels must be at least `18px` tall to avoid clipping.
- `UDim2.new` scale-vs-offset trap: never put pixel multipliers (e.g., `rowIdx * 36`) in Scale slots; scrolling multi-line panels (such as `InboxView` Tactical Verdict) require `AutomaticSize.Y`.
- Known struct field names: `GhostGuildSnapshot.Tier` (not `.GuildTier`); `ExpeditionState.StartedDay + exp.TotalDays` (no `.FinishDay`).
- Combat log is capped at `320` entries in `appendLog`.

## Cross-File Sync Checklists
- **Add Server Action**: `Main.server.luau` (`DispatchAction`) -> client `StateStore.Dispatch` -> `AGENTS.md` action list -> run `node scripts/audit.js`.
- **Add Facility**: `Types.luau` (`FacilityId`) -> `FacilitiesConfig.luau` -> `FacilityService.luau` -> `SaveService.luau` (initial `GuildState.Facilities`) -> `FacilitiesView.luau`.
- **Add Alliance Perk**: `OnlineService.luau` (alliance defs & helper) -> consuming service (`DayCycleService`, `MarketService`, etc.) -> `OnlineView.luau`.
- **Add Combat Stat Trigger**: `DungeonEngine.luau` (`evaluateHeroStatTriggers` or `dealDamageToUnit` / trap handler) -> `Types.luau` (`CombatLogEntry` tag if new) -> `LiveExpeditionModal.luau` & `InboxView.luau` log tag colors.
- **Add `LiveCommand` Sub-Command**: `DungeonEngine.luau` (`HandleLiveCommand` + `StartLiveSession`) -> `LiveExpeditionModal.luau` dispatcher -> `Types.luau` (`LiveExpeditionTickPayload` if payload changes).

## Server Actions (27)
`GuildRemotes`: `GetState`, `DispatchAction`, `StateUpdated`, `LiveExpeditionTick`.
`DispatchAction` -> `{ Ok, Message, Extra, State }`:
1. `AdvanceDay` -> `DayCycleService.AdvanceDay` (Smart Interrupt Clock: returns `Extra = { Interrupted, Reason, Category }`)
2. `ResolveInbox` -> `EventService.ResolveInboxChoice`
3. `MarkInboxRead` -> marks Inbox event `Read`
4. `ScoutTarget` -> `MarketService.StartScouting`
5. `SignAdventurer` -> `MarketService.SignAdventurer`
6. `RentMercenary` -> `MarketService.RentMercenary`
7. `RefreshMarket` -> `MarketService.RefreshMarket`
8. `EquipItem` -> `MarketService.EquipItem`
9. `UnequipSlot` -> `MarketService.UnequipSlot`
10. `SellItem` -> `MarketService.SellItem`
11. `BuyArmoryItem` -> `MarketService.BuyArmoryItem`
12. `RenewContract` -> inline (1–5 yrs, bonus = `max(100, wage * 2)`)
13. `TransferList` -> toggles `TransferListed`, `AskingPrice = Valuation`
14. `UpgradeFacility` -> `FacilityService.UpgradeFacility`
15. `HireStaff` -> `FacilityService.HireSpecialistStaff`
16. `AssignTraining` -> `FacilityService.AssignTraining`
17. `CancelTraining` -> `FacilityService.CancelTraining`
18. `TakeLoan` -> `MarketService.TakeEmergencyLoan`
19. `RepayLoan` -> `MarketService.RepayEmergencyLoan`
20. `LaunchExpedition` -> `DungeonEngine.CreateExpedition` (+ `StartLiveSession` if Live)
21. `LaunchSideContract` -> `DungeonEngine.CreateExpedition` (`SideContract`/`Vanguard`)
22. `LaunchSalvage` -> `DungeonEngine.CreateExpedition` (`Salvage`)
23. `LaunchCalamityStage` -> `DungeonEngine.CreateExpedition` (`CalamityStage1`/`CalamityStage2`)
24. `BeginNextYear` -> `CalamityService.BeginNextYearCampaign`
25. `ToggleIronman` -> toggles `state.Calamity.IronmanMode`
26. `SetInterruptPrefs` -> updates `state.InterruptPrefs`
27. `LiveCommand` -> `DungeonEngine.HandleLiveCommand` (`SetSpeed|TogglePause|SetStance|UseConsumable|ProceedDoor|ChooseBranch|HeroAction|ToggleAutoBattle|SkipEncounter|Retreat`)

## Key Symbol Map
- `src/shared/Types.luau`: `FacilityId`, `DungeonDef`, `CombatLogEntry`, `FormationRow`, `DoorOption`, `LiveExpeditionTickPayload`, `CalamityState`, `SideContract`, `SalvageContract`, `TrainingAssignment`
- `src/shared/Util/StatCalculator.luau`: `ToInternal`, `ToDisplay`, `CalculateOverall`, `CalculateEffectiveStats`, `CalculateUnitCombatPower`, `GetMentalWarnings`, `CalculateWeeklyWage`, `CalculateValuation`, `GetYearAndDay`, `FormatDate`
- `src/server/Services/AdventurerGenerator.luau`: `GenerateAdventurer`, `GenerateStarterRoster`, `BuildScoutedView`
- `src/server/Services/CalamityService.luau`: `CreateInitialCalamity`, `NeutralizeAspect`, `RefreshSideContracts`, `CheckVanguardMilestone`, `GetCombatModifiersForRaid`, `ApplyCampaignOutcome`, `BeginNextYearCampaign`, `ComputeHorizonDeadlines`
- `src/server/Services/RivalGuildService.luau`: `CreateInitialRivals`, `PickRivalForPoach`, `TickDailyRivalActivity`, `GraduateVeteranToHallOfLegends`, `RecordFallenHero`
- `src/server/Services/DungeonEngine.luau`: `buildNodeGraph`, `sanitizeFormation`, `createPartyRuntime`, `applyMitigation`, `dealDamageToEnemy`, `dealDamageToUnit`, `castSkill`, `evaluateHeroStatTriggers`, `tickCombatRoundStart`, `runEnemyTurnPhase`, `stepCombatRound`, `finalizeExpedition`, `simulateRoomCombatInstant`, `EstimateExpeditionRisk`, `CreateExpedition`, `StartLiveSession`, `HandleLiveCommand`, `CleanupPlayer`
- `src/server/Services/DayCycleService.luau`: `AdvanceDay`
- `src/server/Services/EventService.luau`: `PushChronicle`, `ExpireOverdueInbox`, `EvaluateDailyEvents`, `ResolveInboxChoice`
- `src/client/UI/Views/LiveExpeditionModal.luau`: `tagColor`, `Mount`
- `src/client/UI/Views/DungeonsView.luau`: `ensureFormation`, `ensurePlan`, `Render`
- `src/client/UI/Views/WarLedgerView.luau`: `Render`

# Guildmaster Chronicles — Design & Technical Architecture

A **Football Manager–inspired Medieval Fantasy Adventurer Guild Manager** built for Roblox (Rojo-ready, strict `--!strict` Luau, server-authoritative, pure 2D UI).

> Human-only visual reference: `docs/INNER_WORKINGS_VISUAL.html` (agents must NOT read/grep/inspect it; inspect `src/` symbols and `AGENTS.md` instead).

## 1. Core Loop
- **Solo FM Career** advancing on a player-paced clock measured in **Years & Days** (`Year 1, Day 1`; `120` days/year, `7` days/week). The term **Season** is reserved exclusively for Online Play.
- **Daily Cycle**: Clicking **Continue (Next Day)** processes injury recovery, scouting progress, passive Training Grounds growth, morale drift, aging/year rollovers, weekly financial ledgers (wages, upkeep, Treasury income), Auto-Resolve expedition progression, and daily Inbox events. Urgent Inbox events (`RequiresResponse = true`) pause the clock.
- **Multi-Squad Expeditions**: Dispatch 1–3 concurrent parties of 1–4 adventurers across tiered dungeons (1–6 days) and **3 Major Milestone Expeditions**, using either **Auto** resolution or **Live** tactical command.

## 2. World & Online Play (Milestone Echo + Veteran Graduation)
- **Rival Ghost Guilds** appear inside solo play immediately, matched by Guild Tier (seeded in-memory AI pool with player snapshots published via `OnlineService.PublishGhostSnapshot`).
- **Online Play Unlock**: Clearing *Milestone I: Ashen Stronghold* unlocks the **Global Auction House**, **Seasonal Leaderboards** (`Season 1`), **Async PvP Guild Cups**, and **Player Alliances**.
- **Read-Only Milestone Echoes**: Clearing (or re-clearing with equal/higher `TeamPower`) a Milestone deep-clones the clearing squad and their gear into an immutable `MilestoneEcho`. Your live solo roster stays **100% unlocked**—free to sell, trade, age, or be poached without duplicating items or invalidating your Echo.
- **Veteran Graduation**: Adventurers aged 34+ can retire into the permanent **Online Hall of Legends** (granting Prestige/Online Marks and a small Async Cup bonus), become **Guild Staff**, or stay another year.

## 3. Adventurers, Fog-of-War & Mortality
- **6 Classic Core Stats**: `STR`, `DEX`, `INT`, `VIT`, `WIS`, `LCK`.
- **Exact Class-Weighted Overall Rating (`1–99`)**: Weighted sum per class (weights sum to `1.0`).
- **Potential Grade (`D`–`S`)**: `A` and `S` potential adventurers can awaken a class-specific **Legendary Breakthrough Skill** on high-stakes dungeon moments (elite/boss clears or `8.5+` ratings), boosted by `Bravery`, `Composure`, and `TrainingGrounds`.
- **Server-Enforced Fog-of-War**: Unscouted market targets are never sent as raw `AdventurerData`. `AdventurerGenerator.BuildScoutedView` obscures Core Stats/OVR/Potential into confidence ranges and hides `Bravery`, `Tactics`, `Composure`, `Passives`, `Skills`, and `HiddenTraits` until scouted (`ScoutingBureau` level + daily scouting + `mods.ScoutingClarity`).
- **7 Core Classes**: `Tank`, `Warrior`, `Mage`, `Cleric`, `Ranger`, `Summoner`, `Bard`.
- **High-Stakes Mortality**: Knockouts first inflict **Injuries** (3–30 days, reduced by Infirmary & Clerics). True **Permadeath** occurs on deep wipes or pushing injured adventurers—mitigated by Retreat orders, Clerics/Tanks, Infirmary staff, and Revival Artifacts.

## 4. Economy, Equipment & Contracts
- **3-Slot Loadout**: `Weapon`, `Armor`, `Artifact`. Artifacts grant passive effects (`Soulburn`, `ApexPower`, `GoldFind`, `ArtifactHunter`, `XpBoost`, etc.) and high resale/auction value.
- **FM-Style Valuation**: Computed dynamically from `OVR`, `Potential`, `Age curve`, `Dungeon Fame`, and remaining contract years.
- **Contracts**: Multi-year agreements with Weekly Wages, Squad Role Promises (`Star`, `Regular`, `Rotation`, `Prospect`), and optional Buyout Clauses.
- **Mercenary Rentals**: Short-term freelancers hired for an upfront fee + dungeon loot cut %, dismissed automatically after the run (recorded in Milestone Echoes prior to dismissal).
- **5 Core Facilities + Staff Slots**: `Quarters`, `TrainingGrounds`, `Infirmary`, `ScoutingBureau`, `Treasury` (levels 1–5).

## 5. Architecture Layout
```text
src/
  shared/
    Types.luau
    Config/        # Game, Classes, Items, Dungeons, Facilities, Skills, Tactics
    Util/          # StatCalculator, Remotes
  server/
    Main.server.luau   # 22-action dispatcher & snapshot broadcaster
    Services/          # Save, AdventurerGenerator, Facility, Market, DungeonEngine, Event, Online, DayCycle
  client/
    Main.client.luau
    Controllers/       # InputPromptService, SettingsStore, StateStore
    UI/                # Theme, AppShell
    UI/Components/     # TooltipController, NotificationQueue, SettingsModal
    UI/Views/          # Inbox, Squad, Dungeons, LiveExpeditionModal, Market, Facilities, Online
```
Pure 2D full-screen UI architecture: no 3D Workspace assets, no 3D camera controllers; `Players.CharacterAutoLoads = false`.

## 6. Key Formulas (Verified against `StatCalculator.luau` & `AdventurerGenerator.luau`)
- **OVR**: `clamp(round(Σ stat[k] * classWeight[k]), 1, 99)`
- **Weekly Wage**: `max(25, round(((max(25, ovr)^1.85) * 0.055 * potMult * ageMult) / 5) * 5)`
- **Valuation**: `max(120, round(((max(30, ovr)^2.32) * 0.075 * potMult * ageMult * fameMult * contractMult) / 10) * 10)`
- **Scouting Clarity**: `clamp(0.18 + scoutingLevel * 0.10 + scoutProgress * 0.72 + clarityBonus, 0.18, 1.0)`
  - `>= 0.45`: Mental Stats (`Bravery`, `Tactics`, `Composure`)
  - `>= 0.65`: Active Skills & Passive
  - `>= 0.72`: Exact Potential grade
  - `>= 0.80`: Exact Core Stats & Overall Rating
  - `>= 0.85`: Hidden Traits

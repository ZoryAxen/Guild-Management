// Layer 1 Automated Regression Test Suite (CLI Node)
// Verifies scripts/audit.js catches every historical bug class on synthetic fixtures
// AND passes with 0 errors on the live src/ codebase.

const { execFileSync } = require("child_process");
const fs = require("fs");
const os = require("os");
const path = require("path");

const repoRoot = path.join(__dirname, "..");
const auditScript = path.join(__dirname, "audit.js");

function runAudit(rootDir) {
  const env = {
    ...process.env,
    AUDIT_ROOT: rootDir,
    AUDIT_TYPES: path.join(repoRoot, "src", "shared", "Types.luau"),
  };
  let out = "";
  let code = 0;
  try {
    out = execFileSync("node", [auditScript], { env, encoding: "utf8" });
  } catch (err) {
    out = (err.stdout || "") + (err.stderr || "");
    code = err.status || 1;
  }
  return { out, code };
}

const tmpDir = fs.mkdtempSync(path.join(os.tmpdir(), "guild-reg-"));
fs.mkdirSync(path.join(tmpDir, "client", "UI", "Views"), { recursive: true });
fs.mkdirSync(path.join(tmpDir, "server", "Services"), { recursive: true });
fs.mkdirSync(path.join(tmpDir, "shared", "Config"), { recursive: true });

// Minimal server main stub
fs.writeFileSync(path.join(tmpDir, "server", "Main.server.luau"), `--!strict\nlocal a = ""\nif action == "AdvanceDay" then end\n`);

// Synthetic fixture containing all historical regression bug classes
fs.writeFileSync(path.join(tmpDir, "client", "UI", "Views", "BadView.luau"), `--!strict
local Types = require(ReplicatedStorage.Shared.Types)
local c = Instance.new("UISizeConstraint")
c.MinWidth = 90
local f = Theme.MakeFrame(parent, UDim2.new(0, 0, rowIdx * 36, 0))
local srLayout = Instance.new("UIListLayout")
srLayout.HorizontalAlignment = Enum.HorizontalAlignment.Right
local x = ghosts[1].GuildTier
local y = exp.FinishDay
local u: { LiveEnemyState } = {}
local bad = "rbxassetid://123"
`);

fs.writeFileSync(path.join(tmpDir, "server", "Services", "BadService.luau"), `--!strict
local function caller()
  return callee()
end
local function callee()
  return 1
end
`);

fs.writeFileSync(path.join(tmpDir, "shared", "Config", "DungeonsConfig.luau"), `--!strict
local DungeonsConfig = {
  List = {
    {
      Id = "test_dng",
      Name = "Test",
      Topology = {
        { Id = "n1", Column = 0, Row = 0, Type = "Entry", Label = "Start", NextIds = { "n3" } },
        { Id = "n2", Column = 1, Row = 0, Type = "Skirmish", Label = "Orphan", NextIds = { "n3" } },
        { Id = "n3", Column = 2, Row = 0, Type = "Boss", Label = "Boss", NextIds = {} },
      },
      Scouting = {},
    },
  },
}
return DungeonsConfig
`);

const checks = [
  { name: "Invalid UISizeConstraint.MinWidth", match: "invalid UISizeConstraint property" },
  { name: "UDim2 Y.Scale typo (rowIdx * 36)", match: "suspicious Y.Scale" },
  { name: "UIListLayout.Right without SortOrder", match: "without SortOrder = Enum.SortOrder.LayoutOrder" },
  { name: "GhostGuild.GuildTier typo", match: "uses '.Tier', not '.GuildTier'" },
  { name: "ExpeditionState.FinishDay typo", match: "has no '.FinishDay'" },
  { name: "Unqualified exported Types.*", match: "unqualified exported type 'LiveEnemyState'" },
  { name: "Forbidden rbxassetid://", match: "contains rbxassetid://" },
  { name: "Forward-ref local function call", match: "forward-ref call to local function 'callee'" },
  { name: "DungeonsConfig unreachable orphan node", match: "unreachable orphan node 'n2'" },
];

console.log("=== LAYER 1 REGRESSION SUITE ===");
const synth = runAudit(tmpDir);
let failed = 0;
for (const c of checks) {
  const ok = synth.out.includes(c.match);
  console.log(`  [${ok ? "PASS" : "FAIL"}] Catches: ${c.name}`);
  if (!ok) failed++;
}

// Cleanup temp dir
fs.rmSync(tmpDir, { recursive: true, force: true });

// Run against real src/
const real = runAudit(path.join(repoRoot, "src"));
const realOk = real.code === 0 && real.out.includes("ERRORS: 0");
console.log(`  [${realOk ? "PASS" : "FAIL"}] Live src/ passes audit with 0 errors`);
if (!realOk) {
  console.log(real.out);
  failed++;
}

console.log(`\nRESULT: ${failed === 0 ? "ALL REGRESSION CHECKS PASSED" : failed + " CHECK(S) FAILED"}`);
process.exit(failed === 0 ? 0 : 1);

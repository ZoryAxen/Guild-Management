const fs = require("fs");
const path = require("path");

const targetSrc = process.env.AUDIT_ROOT ? path.resolve(process.env.AUDIT_ROOT) : path.join(__dirname, "..", "src");
const typesPath = process.env.AUDIT_TYPES ? path.resolve(process.env.AUDIT_TYPES) : path.join(targetSrc, "shared", "Types.luau");

function walk(dir, out = []) {
  for (const entry of fs.readdirSync(dir, { withFileTypes: true })) {
    const full = path.join(dir, entry.name);
    if (entry.isDirectory()) walk(full, out);
    else if (entry.name.endsWith(".luau")) out.push(full);
  }
  return out;
}

const files = walk(targetSrc).sort();
console.log(`Auditing ${files.length} Luau files...`);

const errors = [];
const serverMainPath = path.join(targetSrc, "server", "Main.server.luau");
const serverMain = fs.existsSync(serverMainPath) ? fs.readFileSync(serverMainPath, "utf8") : "";
const handledActions = new Set([...serverMain.matchAll(/action\s*==\s*"([^"]+)"/g)].map((m) => m[1]));
const clientActions = new Set();

// Collect exported type names from Types.luau for unqualified type check
const exportedTypes = new Set();
if (fs.existsSync(typesPath)) {
  const typesTxt = fs.readFileSync(typesPath, "utf8");
  for (const m of typesTxt.matchAll(/^export\s+type\s+([A-Za-z_][A-Za-z0-9_]*)\s*=/gm)) {
    exportedTypes.add(m[1]);
  }
}

const emojiRegex = /[\u{1F300}-\u{1FAFF}\u{2600}-\u{26FF}\u{2700}-\u{27BF}]/gu;

function stripCommentsAndStrings(txt) {
  let cleaned = txt.replace(/--\[\[[\s\S]*?\]\]/g, (m) => m.replace(/[^\n]/g, " "));
  cleaned = cleaned.replace(/--.*/g, (m) => " ".repeat(m.length));
  cleaned = cleaned.replace(/"(?:\\.|[^"\\])*"/g, (m) => '""' + " ".repeat(Math.max(0, m.length - 2)));
  return cleaned;
}

for (const f of files) {
  const txt = fs.readFileSync(f, "utf8");
  const rel = path.relative(targetSrc, f);

  if (txt.includes("rbxassetid://") && path.basename(f) !== "AssetRegistry.luau") {
    errors.push(`${rel}: contains rbxassetid:// reference (only allowed in AssetRegistry.luau)`);
  }

  if (rel.startsWith("client" + path.sep)) {
    for (const m of txt.matchAll(/StateStore\.Dispatch\("([^"]+)"/g)) {
      clientActions.add(m[1]);
    }
    const emojis = txt.match(emojiRegex);
    if (emojis) {
      errors.push(`${rel}: contains raw emoji icon(s): ${[...new Set(emojis)].join(" ")}`);
    }
  }

  for (const m of txt.matchAll(/require\(([^)]+)\)/g)) {
    const expr = m[1].trim();
    if (expr.startsWith("ReplicatedStorage.Shared.")) {
      const sub = expr.slice("ReplicatedStorage.Shared.".length).replace(/\./g, path.sep);
      const target = path.join(targetSrc, "shared", sub + ".luau");
      if (!fs.existsSync(target)) {
        errors.push(`${rel}: broken require -> ${expr} (missing ${target})`);
      }
    } else if (expr.startsWith("script.Parent.")) {
      let cur = path.dirname(f);
      const parts = expr.split(".").slice(2);
      for (let i = 0; i < parts.length - 1; i++) {
        cur = parts[i] === "Parent" ? path.dirname(cur) : path.join(cur, parts[i]);
      }
      const target = path.join(cur, parts[parts.length - 1] + ".luau");
      if (!fs.existsSync(target)) {
        errors.push(`${rel}: broken require -> ${expr} (missing ${target})`);
      }
    }
  }

  const cleaned = stripCommentsAndStrings(txt);

  const count = (ch) => (cleaned.match(new RegExp("\\" + ch, "g")) || []).length;
  if (count("(") !== count(")")) errors.push(`${rel}: unbalanced () -> ${count("(")} vs ${count(")")}`);
  if (count("{") !== count("}")) errors.push(`${rel}: unbalanced {} -> ${count("{")} vs ${count("}")}`);
  if (count("[") !== count("]")) errors.push(`${rel}: unbalanced [] -> ${count("[")} vs ${count("]")}`);

  const base = path.basename(f);
  if (["DayCycleService.luau", "StatCalculator.luau", "EventService.luau", "SquadView.luau", "AppShell.luau"].includes(base)) {
    const scrubbed = txt.replace(/off-season|offseason/gi, "");
    if (/season/i.test(scrubbed)) {
      errors.push(`${rel}: unexpected word 'season' (outside Off-Season) in solo calendar module`);
    }
  }

  // Strictly Offline PvE V2 guard: forbid deleted online stubs
  if (base !== "SaveService.luau" && base !== "RegressionRunner.luau") {
    const onlineHit = txt.match(/\b(OnlineService|OnlineView|ListAuction|BuyAuction|RunAsyncCup|JoinAlliance|CreateAlliance|MilestoneEcho)\b/);
    if (onlineHit) {
      errors.push(`${rel}: strictly-offline V2 violation — found leftover symbol '${onlineHit[1]}'`);
    }
  }
  if (rel.startsWith("client" + path.sep)) {
    const deadOnline = txt.match(/\.Online\b|\bGhostGuilds\b/);
    if (deadOnline) {
      errors.push(`${rel}: dead V1 online field '${deadOnline[0]}' in client code`);
    }
  }

  // Ambiguous Luau leading-'(' after expression statement (causes runtime parse error)
  const rawLines = txt.split(/\r?\n/);
  for (let i = 1; i < rawLines.length; i++) {
    const cur = rawLines[i].trim();
    const prev = rawLines[i - 1].trim();
    if (
      cur.startsWith("(") &&
      prev.length > 0 &&
      !/^(?:--.*)/.test(prev) &&
      !/(?:then|do|else|elseif|repeat|return|\(|{|,|;|=)$/.test(prev) &&
      !/^local\s+[A-Za-z_][A-Za-z0-9_]*$/.test(prev) &&
      prev.startsWith("local ")
    ) {
      errors.push(`${rel}:${i + 1}: ambiguous Luau syntax — leading '(' immediately after '${prev.slice(0, 48)}'`);
    }
  }

  // NEW CHECK 1: Local function called before declaration (without prior forward declaration)
  const localFnDecls = new Map(); // name -> line (1-indexed)
  const forwardDecls = new Map(); // name -> earliest `local name` line
  const cleanedLines = cleaned.split(/\r?\n/);
  cleanedLines.forEach((line, idx) => {
    const ln = idx + 1;
    const fnMatch = line.match(/^\s*local\s+function\s+([A-Za-z_][A-Za-z0-9_]*)\s*\(/);
    if (fnMatch) {
      if (!localFnDecls.has(fnMatch[1])) localFnDecls.set(fnMatch[1], ln);
    } else {
      const varMatch = line.match(/^\s*local\s+([A-Za-z_][A-Za-z0-9_]*)\s*(?::|=|,|$)/);
      if (varMatch && !forwardDecls.has(varMatch[1])) {
        forwardDecls.set(varMatch[1], ln);
      }
    }
  });
  for (const [fnName, declLine] of localFnDecls.entries()) {
    const fwdLine = forwardDecls.get(fnName);
    if (fwdLine !== undefined && fwdLine < declLine) continue;
    const callRe = new RegExp(`(?<![.\\w:])${fnName}\\s*\\(`);
    for (let idx = 0; idx < declLine - 1; idx++) {
      if (callRe.test(cleanedLines[idx])) {
        errors.push(`${rel}:${idx + 1}: forward-ref call to local function '${fnName}' declared at line ${declLine}`);
        break;
      }
    }
  }

  // NEW CHECK 2: Unqualified Types.* annotations in files that require Types
  if (exportedTypes.size > 0 && base !== "Types.luau" && /local\s+Types\s*=\s*require\(/.test(txt)) {
    const localTypeNames = new Set();
    for (const m of cleaned.matchAll(/\b(?:export\s+)?type\s+([A-Za-z_][A-Za-z0-9_]*)\s*=/g)) {
      localTypeNames.add(m[1]);
    }
    cleanedLines.forEach((line, idx) => {
      // Match explicit type annotations: `: { Foo }`, `:: { Foo }`, or `: Foo` (never `{ Key = val }` table literals)
      for (const m of line.matchAll(/::?\s*(?:\{\s*)?([A-Z][A-Za-z0-9_]*)(?=\s*(?:\}|,|\)|=|$))/g)) {
        const typeName = m[1];
        if (!exportedTypes.has(typeName) || localTypeNames.has(typeName)) continue;
        // Skip `{ TypeName = expr }` table literal keys
        const after = line.slice(m.index + m[0].length);
        if (/^\s*=/.test(after) && !/^\s*=\s*[^=]/.test(after)) continue;
        if (/^\s*=\s*/.test(after) && line.slice(0, m.index).includes("{") && !line.slice(0, m.index).includes("local ")) continue;
        if (/^[^:]*\{\s*$/.test(line.slice(Math.max(0, m.index - 20), m.index + 2))) continue;
        const before = line.slice(Math.max(0, m.index - 10), m.index);
        if (!before.includes("Types.")) {
          errors.push(`${rel}:${idx + 1}: unqualified exported type '${typeName}' (use 'Types.${typeName}')`);
        }
      }
    });
  }

  // NEW CHECK 5: Invalid Roblox API Property Guard (derived from past crashes)
  const invalidApiPatterns = [
    { re: /\.\s*(MinWidth|MaxWidth|MinHeight|MaxHeight)\s*=/, msg: "invalid UISizeConstraint property (use MinSize / MaxSize Vector2)" },
    { re: /ScreenGui[\s\S]{0,120}\.ZIndex\s*=/, msg: "invalid ScreenGui.ZIndex property" },
    { re: /UIListLayout[\s\S]{0,120}\.Spacing\s*=/, msg: "invalid UIListLayout.Spacing property (use Padding UDim)" },
  ];
  for (const pat of invalidApiPatterns) {
    cleanedLines.forEach((line, idx) => {
      if (pat.re.test(line)) {
        errors.push(`${rel}:${idx + 1}: ${pat.msg}`);
      }
    });
  }

  // NEW CHECK 6: Known struct field mismatch guards (past bugs)
  cleanedLines.forEach((line, idx) => {
    if (/ghosts\[[^\]]+\]\.GuildTier\b/.test(line)) {
      errors.push(`${rel}:${idx + 1}: GhostGuildSnapshot uses '.Tier', not '.GuildTier'`);
    }
    if (/\bexp\.FinishDay\b/.test(line)) {
      errors.push(`${rel}:${idx + 1}: ExpeditionState has no '.FinishDay' (use StartedDay + TotalDays)`);
    }
  });

  // NEW CHECK 7: UIListLayout.SortOrder guard when HorizontalAlignment.Right is used
  if (rel.startsWith("client" + path.sep)) {
    const layoutVarMatches = [...txt.matchAll(/local\s+([A-Za-z_][A-Za-z0-9_]*)\s*=\s*Instance\.new\("UIListLayout"\)/g)];
    for (const lm of layoutVarMatches) {
      const v = lm[1];
      const block = txt.slice(lm.index, lm.index + 320);
      if (new RegExp(`${v}\\.HorizontalAlignment\\s*=\\s*Enum\\.HorizontalAlignment\\.Right`).test(block) &&
          !new RegExp(`${v}\\.SortOrder\\s*=\\s*Enum\\.SortOrder\\.LayoutOrder`).test(block)) {
        errors.push(`${rel}: UIListLayout '${v}' uses HorizontalAlignment.Right without SortOrder = Enum.SortOrder.LayoutOrder`);
      }
    }
  }

  // NEW CHECK 3: UDim2.new offset-in-scale typo (e.g., rowIdx * 36 in Y.Scale slot with 0 Offset)
  if (rel.startsWith("client" + path.sep)) {
    cleanedLines.forEach((line, idx) => {
      for (const m of line.matchAll(/UDim2\.new\(([^)]+)\)/g)) {
        const args = m[1].split(",").map((s) => s.trim());
        if (args.length === 4) {
          for (const [scaleIdx, offIdx, label] of [[0, 1, "X.Scale"], [2, 3, "Y.Scale"]]) {
            if (args[offIdx] === "0") {
              const scaleExpr = args[scaleIdx];
              const multMatch = scaleExpr.match(/\*\s*(\d+(?:\.\d+)?)\b/);
              if ((multMatch && Number(multMatch[1]) >= 10) || /^\d{2,}$/.test(scaleExpr)) {
                errors.push(`${rel}:${idx + 1}: suspicious ${label} '${scaleExpr}' with 0 offset in UDim2.new`);
              }
            }
          }
        }
      }
    });
  }

  // NEW CHECK 4: DungeonsConfig DAG reachability, dead ends, and duplicate (Column, Row)
  if (base === "DungeonsConfig.luau") {
    const idMatches = [...txt.matchAll(/Id\s*=\s*"([^"]+)"\s*,\s*\r?\n\s*Name\s*=/g)];
    for (let i = 0; i < idMatches.length; i++) {
      const dungeonId = idMatches[i][1];
      const start = idMatches[i].index;
      const end = i + 1 < idMatches.length ? idMatches[i + 1].index : txt.length;
      const block = txt.slice(start, end);
      const topoStart = block.indexOf("Topology = {");
      if (topoStart === -1) continue;
      const nodes = [];
      const nodeRe = /\{\s*Id\s*=\s*"([^"]+)"\s*,\s*Column\s*=\s*(\d+)\s*,\s*Row\s*=\s*(\d+)\s*,\s*Type\s*=\s*"([^"]+)"\s*,\s*Label\s*=\s*"[^"]*"\s*,\s*NextIds\s*=\s*\{([^}]*)\}\s*\}/g;
      const topoSlice = block.slice(topoStart, block.indexOf("Scouting = {", topoStart) !== -1 ? block.indexOf("Scouting = {", topoStart) : block.length);
      for (const nm of topoSlice.matchAll(nodeRe)) {
        const nextIds = [...nm[5].matchAll(/"([^"]+)"/g)].map((x) => x[1]);
        nodes.push({ id: nm[1], col: Number(nm[2]), row: Number(nm[3]), type: nm[4], nextIds });
      }
      const incoming = new Map(nodes.map((n) => [n.id, 0]));
      const coords = new Map();
      for (const n of nodes) {
        const key = `${n.col},${n.row}`;
        if (coords.has(key)) {
          errors.push(`${rel}: dungeon '${dungeonId}' duplicate (Column, Row) (${key}) on nodes '${coords.get(key)}' and '${n.id}'`);
        } else {
          coords.set(key, n.id);
        }
        for (const nxt of n.nextIds) {
          if (incoming.has(nxt)) incoming.set(nxt, incoming.get(nxt) + 1);
          else errors.push(`${rel}: dungeon '${dungeonId}' node '${n.id}' references missing NextId '${nxt}'`);
        }
        if (n.type !== "Boss" && n.nextIds.length === 0) {
          errors.push(`${rel}: dungeon '${dungeonId}' dead-end non-Boss node '${n.id}'`);
        }
      }
      for (const n of nodes) {
        if (n.type !== "Entry" && incoming.get(n.id) === 0) {
          errors.push(`${rel}: dungeon '${dungeonId}' unreachable orphan node '${n.id}' (0 incoming edges)`);
        }
      }
      // Also check for 3+ nodes stacked in same column when one links to another
      const byCol = new Map();
      for (const n of nodes) {
        if (!byCol.has(n.col)) byCol.set(n.col, []);
        byCol.get(n.col).push(n);
      }
      for (const [col, colNodes] of byCol.entries()) {
        const colIds = new Set(colNodes.map((x) => x.id));
        for (const n of colNodes) {
          for (const nxt of n.nextIds) {
            if (colIds.has(nxt)) {
              errors.push(`${rel}: dungeon '${dungeonId}' same-column vertical edge '${n.id}' -> '${nxt}' in Column ${col}`);
            }
          }
        }
      }
    }
  }
}

for (const a of [...clientActions].sort()) {
  if (!handledActions.has(a)) {
    errors.push(`Action '${a}' dispatched on client but missing handler in Main.server.luau`);
  }
}
const unusedServerActions = [...handledActions].filter((a) => !clientActions.has(a)).sort();

// Repo-only guards: verify human-only doc migration & AGENTS.md Key Symbol Map
if (!process.env.AUDIT_ROOT) {
  const repoRoot = path.join(__dirname, "..");
  const removedInnerWorkings = path.join(repoRoot, "docs", "INNER_WORKINGS.md");
  if (fs.existsSync(removedInnerWorkings)) {
    errors.push("docs/INNER_WORKINGS.md must be deleted (migrated to human-only HTML guide)");
  }
  const visualGuide = path.join(repoRoot, "docs", "INNER_WORKINGS_VISUAL.html");
  if (!fs.existsSync(visualGuide)) {
    errors.push("docs/INNER_WORKINGS_VISUAL.html is missing");
  }
  const agentsPath = path.join(repoRoot, "AGENTS.md");
  if (fs.existsSync(agentsPath)) {
    const agentsTxt = fs.readFileSync(agentsPath, "utf8");
    const symHeaderIdx = agentsTxt.indexOf("## Key Symbol Map");
    if (symHeaderIdx !== -1) {
      const symSection = agentsTxt.slice(symHeaderIdx).split(/\r?\n/);
      for (const line of symSection.slice(1)) {
        if (line.startsWith("## ")) break;
        const m = line.match(/^- `([^`]+)`:\s*(.+)$/);
        if (!m) continue;
        const relFile = m[1];
        const fullFile = path.join(repoRoot, relFile);
        if (!fs.existsSync(fullFile)) {
          errors.push(`AGENTS.md Key Symbol Map: missing file '${relFile}'`);
          continue;
        }
        const fileTxt = fs.readFileSync(fullFile, "utf8");
        const symbols = [...m[2].matchAll(/`([^`]+)`/g)].map((x) => x[1]);
        for (const sym of symbols) {
          const esc = sym.replace(/[.*+?^${}()|[\]\\]/g, "\\$&");
          const declRe = new RegExp(
            `(?:export\\s+type\\s+${esc}\\b|local\\s+function\\s+${esc}\\b|function\\s+(?:[A-Za-z0-9_]+\\.)?${esc}\\b|\\b${esc}\\s*=)`,
            "m"
          );
          if (!declRe.test(fileTxt)) {
            errors.push(`AGENTS.md Key Symbol Map: symbol '${sym}' not found in '${relFile}'`);
          }
        }
      }
    }
  }
}

if (serverMain) {
  console.log(`Server actions (${handledActions.size}):`, [...handledActions].sort().join(", "));
  console.log(`Client actions (${clientActions.size}):`, [...clientActions].sort().join(", "));
  console.log(`Unused server actions (${unusedServerActions.length}):`, unusedServerActions.join(", "));
}
console.log("ERRORS:", errors.length);
for (const e of errors) console.log("  ERROR:", e);
process.exit(errors.length ? 1 : 0);

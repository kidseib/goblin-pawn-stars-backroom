#!/usr/bin/env node
/*
 * Lua 5.1 syntax check for every addon source file.
 * WoW uses Lua 5.1, so parsing with luaparse's 5.1 grammar catches constructs
 * that would work in Lua 5.3 but fail in the client (goto, integer division,
 * bitwise operators, \z escapes and so on).
 */
const fs = require("fs");
const path = require("path");
const parser = require("luaparse");

const root = path.join(__dirname, "..", "addon", "GoblinPawnStars");

function collect(dir, out) {
  for (const entry of fs.readdirSync(dir, { withFileTypes: true })) {
    const full = path.join(dir, entry.name);
    if (entry.isDirectory()) collect(full, out);
    else if (entry.name.endsWith(".lua")) out.push(full);
  }
  return out;
}

const files = collect(root, []).sort();
let errors = 0;
let lines = 0;

for (const file of files) {
  const code = fs.readFileSync(file, "utf8");
  lines += code.split("\n").length;
  try {
    parser.parse(code, { luaVersion: "5.1", comments: false, locations: true });
  } catch (error) {
    errors += 1;
    const relative = path.relative(process.cwd(), file);
    console.error(`${relative}:${error.line}:${error.column} — ${error.message}`);
  }
}

// Static audit of the boundaries the addon promises never to cross. These are the
// calls that would break the hard invariants in AGENTS.md -- talking to other
// clients, touching the real bags, acting for the player -- and none of them can
// be exercised from a mock, so they are checked in the source itself.
const forbidden = [
  {
    pattern: /\bSendAddonMessage\b|C_ChatInfo\s*\.\s*Send|\bSendChatMessage\b|\bRegisterAddonMessagePrefix\b/,
    why: "the addon never sends chat or addon messages (there is no multiplayer surface)",
  },
  {
    pattern: /\bPickupContainerItem\b|\bUseContainerItem\b|\bUseContainerItemByName\b/,
    why: "the real bags are read-only",
  },
  {
    pattern: /\bRunMacro\b|\bRunMacroText\b|\bClickButton\b/,
    why: "the addon never acts for the player",
  },
];

let violations = 0;
for (const file of files) {
  const relative = path.relative(process.cwd(), file);
  fs.readFileSync(file, "utf8").split(/\r?\n/).forEach((text, index) => {
    for (const rule of forbidden) {
      if (rule.pattern.test(text)) {
        violations += 1;
        console.error(`${relative}:${index + 1} -- ${rule.why}: ${text.trim()}`);
      }
    }
  });
}

if (violations > 0) {
  console.error(`\nForbidden API audit failed: ${violations} call(s) in the addon source.`);
  process.exit(1);
}

if (errors > 0) {
  console.error(`\nLua 5.1 syntax check failed: ${errors} error(s) in ${files.length} files.`);
  process.exit(1);
}

console.log(`Lua 5.1 syntax OK: ${files.length} files, ${lines} lines.`);
console.log(`Forbidden API audit OK: no chat sends, no bag writes and no automation in ${files.length} files.`);

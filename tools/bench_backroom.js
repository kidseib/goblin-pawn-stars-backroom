#!/usr/bin/env node
/*
 * Back-room refresh benchmark (dev only, never shipped).
 *
 * The shop window refreshes its active tab once a second. This measures what
 * that costs while the back room is visible, in a real Lua VM with the mocked
 * client, so a change to the tab can be compared instead of guessed at.
 *
 *   node tools/bench_backroom.js [iterations]
 */
const fs = require("fs");
const path = require("path");
const { lua, lauxlib, lualib, to_luastring } = require("fengari");

const addonPath = path.join(__dirname, "..", "addon", "GoblinPawnStars");
const tocPath = path.join(addonPath, "GoblinPawnStars.toc");

function tocFiles() {
  return fs.readFileSync(tocPath, "utf8")
    .split("\n")
    .map((line) => line.trim())
    .filter((line) => line && !line.startsWith("#"))
    .map((line) => line.replace(/\\/g, path.sep));
}

const L = lauxlib.luaL_newstate();
lualib.luaL_openlibs(L);

function check(status, context) {
  if (status !== lua.LUA_OK) {
    const message = lua.lua_tojsstring(L, -1);
    lua.lua_settop(L, 0);
    console.error(`${context}: ${message}`);
    process.exit(1);
  }
}

function runFile(file, chunkName, pushArgs) {
  const source = fs.readFileSync(file, "utf8");
  const status = lauxlib.luaL_loadbuffer(L, to_luastring(source), null, to_luastring(chunkName));
  check(status, `load ${chunkName}`);
  let args = 0;
  if (pushArgs) {
    args = 2;
    lua.lua_pushstring(L, to_luastring("GoblinPawnStars"));
    lua.lua_getglobal(L, to_luastring("__NS"));
  }
  check(lua.lua_pcall(L, args, 0, 0), `run ${chunkName}`);
  lua.lua_settop(L, 0);
}

runFile(path.join(__dirname, "mock_wow.lua"), "mock_wow.lua", false);
runFile(path.join(__dirname, "ns_init.lua"), "ns_init.lua", false);
for (const relative of tocFiles()) {
  runFile(path.join(addonPath, relative), relative, true);
}

const iterations = Number(process.argv[2] || 400);
const bench = `
local ns = __NS
local scratch = ns.DB.Scratch()
scratch.credits = 50000
scratch.tier = 4
scratch.campaign.paid = 2
__NS.db = scratch
ns.Backroom.Unlocked()

-- A played table: a settled hand, a hand log and a pending pot all populated,
-- which is the heaviest refresh the tab ever does.
ns.Backroom.Open(1)
local realRandom = math.random
local draws = { 50, 1 }
local index = 0
math.random = function() index = index + 1; return draws[index] or 1 end
ns.Backroom.Roll()
math.random = realRandom
ns.Backroom.Take()

-- What the room costs in the save: empty room versus one with a hand log, a
-- transcript and a settled hand behind it.
local emptySize = #ns.DB.Export()
for hand = 1, 12 do
    ns.Backroom.Open(1)
    local queue = hand % 2 == 0 and { 30, 1 } or { 1 }
    local at = 0
    math.random = function() at = at + 1; return queue[at] or 1 end
    ns.Backroom.Roll()
    math.random = realRandom
    if ns.Backroom.Pending() > 0 then ns.Backroom.Take() end
end
local playedSize = #ns.DB.Export()
print(string.format("save cost: room untouched %d chars, room played twelve hands %d chars (+%d)",
    emptySize, playedSize, playedSize - emptySize))

ns.UI.Open()
ns.UI.ShowTab("backroom")
ns.UI.Refresh()

local count = ${iterations}
local started = os.clock()
for _ = 1, count do ns.UI.Refresh() end
local elapsed = (os.clock() - started) * 1000
print(string.format("back room refresh: %d iterations, %.1f ms total, %.3f ms each",
    count, elapsed, elapsed / count))
`;
const benchStatus = lauxlib.luaL_loadbuffer(L, to_luastring(bench), null, to_luastring("bench"));
check(benchStatus, "load bench");
check(lua.lua_pcall(L, 0, 0, 0), "run bench");

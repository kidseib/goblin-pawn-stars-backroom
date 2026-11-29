#!/usr/bin/env node
/*
 * How expensive is a text update in the headless harness?
 *
 * The UI smoke asserts that reading the ledger by day costs no more than reading
 * it by entry, because an absolute budget measured with the mock would be a
 * budget on fengari's string handling, not on the addon. This script prints the
 * number behind that decision so the claim can be re-checked after a Node or
 * fengari upgrade: `node tools/bench_text.js`.
 */
const fs = require("fs");
const path = require("path");
const { lua, lauxlib, lualib, to_luastring } = require("fengari");

const L = lauxlib.luaL_newstate();
lualib.luaL_openlibs(L);

function run(source, label) {
  const status = lauxlib.luaL_loadstring(L, to_luastring(source));
  if (status !== lua.LUA_OK) {
    console.error(`${label}: ${lua.lua_tojsstring(L, -1)}`);
    process.exit(1);
  }
  const call = lua.lua_pcall(L, 0, 1, 0);
  if (call !== lua.LUA_OK) {
    console.error(`${label}: ${lua.lua_tojsstring(L, -1)}`);
    process.exit(1);
  }
  const value = lua.lua_tojsstring(L, -1);
  lua.lua_pop(L, 1);
  return value;
}

const mock = fs.readFileSync(path.join(__dirname, "mock_wow.lua"), "utf8");
run(mock, "mock");

const report = run(`
local font = CreateFrame("FontString")
local noop = function() end
local SAMPLES = 2000
local text = "12 entries aged out of the list"

local started = os.clock()
for index = 1, SAMPLES do font:SetText(text .. index) end
local setText = (os.clock() - started) / SAMPLES

started = os.clock()
for index = 1, SAMPLES do noop(text .. index) end
local call = (os.clock() - started) / SAMPLES

started = os.clock()
for index = 1, SAMPLES do local unused = text .. index end
local concat = (os.clock() - started) / SAMPLES

return string.format(
  "SetText %.1f us/call | plain call %.1f us/call | concat %.1f us/call | 60-row refresh %.2f ms",
  setText * 1e6, call * 1e6, concat * 1e6, setText * 60 * 1000)
`, "bench");

console.log(report);

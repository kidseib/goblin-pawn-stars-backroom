#!/usr/bin/env node
/*
 * Back-room economy simulation (dev only, never shipped).
 *
 * The rake is the only edge on an honest coin, so every hand should cost the
 * player 8% of whatever was on the felt. That is easy to assert and easy to get
 * wrong once a pot can be ridden: a ride doubles the exposure without going back
 * through the wallet. This plays thousands of real hands through the real module
 * and reports what actually happens, plus a conservation check that credits are
 * never minted.
 *
 *   node tools/sim_backroom.js [trials] [hands]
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
  check(lauxlib.luaL_loadbuffer(L, to_luastring(source), null, to_luastring(chunkName)) === 0
    ? lua.LUA_OK : 1, `load ${chunkName}`);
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

const trials = Number(process.argv[2] || 400);
const hands = Number(process.argv[3] || 60);

const sim = `
local ns = __NS
local trials = ${trials}
local handCap = ${hands}

local function playOne(banker, rung, rideCap)
    -- Returns: hands played, credits delta, pots taken, longest ride, peak pot,
    -- hands won. The banker is a fresh scratch save per trial.
    local start = banker.credits
    local rungDef = ns.Backroom.Rungs()[rung]
    local stakeLimit = rungDef.stake
    local played, taken, best, ride, potPeak = 0, 0, 0, 0, 0
    local won = 0
    while played < handCap do
        if banker.credits < stakeLimit then break end
        local ok = ns.Backroom.Open(rung)
        if not ok then break end
        played = played + 1
        -- Play the hand out: throw until somebody finds the one.
        local guard = 0
        while ns.Backroom.Sitting() and guard < 400 do
            ns.Backroom.Roll()
            guard = guard + 1
        end
        if guard >= 400 then error("a hand did not resolve in 400 throws") end
        -- Resolve the pot.
        local rides = 0
        while ns.Backroom.Pending() > 0 do
            if rides < rideCap then
                local pot = ns.Backroom.Pending()
                if pot > potPeak then potPeak = pot end
                ns.Backroom.Ride()
                rides = rides + 1
                played = played + 1
                local inner = 0
                while ns.Backroom.Sitting() and inner < 400 do
                    ns.Backroom.Roll()
                    inner = inner + 1
                end
                if inner >= 400 then error("a ridden hand did not resolve") end
            else
                local pot = ns.Backroom.Pending()
                if pot > potPeak then potPeak = pot end
                taken = taken + pot
                won = won + 1
                ns.Backroom.Take()
            end
        end
        if rides > best then best = rides end
        if ns.Backroom.Pending() > 0 then error("a pot survived Take/Ride") end
    end
    local record = ns.Backroom.Record()
    local net = banker.credits - start
    return played, net, taken, best, potPeak, record.wins
end

local function newBanker(credits)
    local scratch = ns.DB.Scratch()
    scratch.credits = credits
    scratch.tier = 4
    scratch.campaign.paid = 2
    __NS.db = scratch
    ns.Backroom.Unlocked()
    return scratch
end

print("table | strategy | hands | net | net/hand | hands/run | longest ride | peak pot")
local strategies = {
    { name = "take", cap = 0 },
    { name = "ride 1", cap = 1 },
    { name = "ride 3", cap = 3 },
    { name = "ride all", cap = 99 },
}

for rung = 1, 4 do
    local stake = ns.Backroom.Rungs()[rung].stake
    for _, strategy in ipairs(strategies) do
        local totalHands, totalNet, longest, peak, trialsPlayed = 0, 0, 0, 0, 0
        local ruined = 0
        for trial = 1, trials do
            local banker = newBanker(stake * 20)
            local played, net, _, best, potPeak = playOne(banker, rung, strategy.cap)
            totalHands = totalHands + played
            totalNet = totalNet + net
            if best > longest then longest = best end
            if potPeak > peak then peak = potPeak end
            trialsPlayed = trialsPlayed + 1
            if banker.credits < stake then ruined = ruined + 1 end
        end
        local perHand = totalHands > 0 and (totalNet / totalHands) or 0
        local expected = -0.08 * stake
        print(string.format("%d (%d gc) | %s | %d | %d | %+.1f (%+.1f expected) | %.1f | %d | %d | ruined %d%%",
            rung, stake, strategy.name, totalHands, totalNet, perHand, expected,
            totalHands / trialsPlayed, longest, peak, math.floor(ruined * 100 / trialsPlayed + 0.5)))
    end
end

-- Conservation: over a long take-only session the wallet must equal the wallet
-- we started with, plus every pot taken, minus every stake lost. Nothing else.
-- Riding is checked separately because a ride moves no credits at all until the
-- player takes: the pot is on the felt, not in the wallet.
local banker = newBanker(100000)
local start = banker.credits
local staked, pots = 0, 0
for i = 1, 200 do
    local rung = (i % 4) + 1
    local stakeNow = ns.Backroom.Rungs()[rung].stake
    if banker.credits < stakeNow then break end
    if ns.Backroom.Open(rung) then
        staked = staked + stakeNow
        local guard = 0
        while ns.Backroom.Sitting() and guard < 400 do ns.Backroom.Roll(); guard = guard + 1 end
        while ns.Backroom.Pending() > 0 do
            pots = pots + ns.Backroom.Pending()
            ns.Backroom.Take()
        end
    end
end
local endCredits = banker.credits
print(string.format("conservation: start %d, staked %d, pots taken %d, end %d, unreconciled %d",
    start, staked, pots, endCredits, endCredits - (start - staked + pots)))

-- A ride must not touch the wallet at all, win or lose.
local rides = 0
local moved = 0
for i = 1, 100 do
    if banker.credits < 50 then break end
    if ns.Backroom.Open(1) then
        local guard = 0
        while ns.Backroom.Sitting() and guard < 400 do ns.Backroom.Roll(); guard = guard + 1 end
        if ns.Backroom.Pending() > 0 then
            local before = banker.credits
            ns.Backroom.Ride()
            rides = rides + 1
            local after = banker.credits
            if after ~= before then moved = moved + (after - before) end
            local inner = 0
            while ns.Backroom.Sitting() and inner < 400 do ns.Backroom.Roll(); inner = inner + 1 end
            if ns.Backroom.Pending() > 0 then ns.Backroom.Take() end
        end
    end
end
print(string.format("rides: %d, wallet moved by riding: %d (must be 0)", rides, moved))
print(string.format("conservation: start %d, staked %d, pots taken %d, end %d, unreconciled %d",
    start, staked, pots, endCredits, endCredits - (start - staked + pots)))
`;

check(lauxlib.luaL_loadbuffer(L, to_luastring(sim), null, to_luastring("sim")) === 0
  ? lua.LUA_OK : 1, "load sim");
check(lua.lua_pcall(L, 0, 0, 0), "run sim");

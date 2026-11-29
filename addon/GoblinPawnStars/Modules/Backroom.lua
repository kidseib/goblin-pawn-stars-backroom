--[[ Goblin Pawn Stars -------------------------------------------------------
    Modules/Backroom.lua
    The back room: a deathroll table against the Baron and his regulars.

    The rules are the ones every back room uses. The ceiling starts at
    `Data/Backroom.opening`; whoever rolls a 1 loses the hand; any other number
    becomes the ceiling for the other side. The numbers only shrink, so a hand
    is never more than a handful of throws, and the player always opens.

    Money moves exactly once in each direction:
        Open()   takes the stake out of the wallet and puts it on the felt
        settle() pays the doubled pot minus the house rake on a win, or nothing
                 on a loss
    so every credit the table pays was on the felt first and the shop cannot
    print credits by sitting down. The stake is escrowed in the save, not in a
    local, which is what stops a reload from walking out of a bad opening roll:
    the hand is still open when the player comes back.

    Nothing here runs on a timer. A hand advances one exchange per click, and
    both throws of that exchange are resolved in the same call.
--------------------------------------------------------------------------- ]]

local ADDON, ns = ...
local U = ns.Util
local B = {}
ns.Backroom = B

local MAX_TRANSCRIPT = 6
local UNLOCK_PAYMENTS = 2
local MAX_STAKE = 100000
-- The shop ledger is 250 entries and it belongs to the shop. A 50 gc hand is
-- noise in it: the room keeps its own five-hand log, and only hands worth a
-- line (Sable's table and up) reach the ledger.
local LEDGER_STAKE = 200

local function data()
    return ns.Data.Backroom
end

local function db()
    return ns.DB.Get()
end

local function state()
    return db().backroom
end

local function rungAt(index)
    local list = data().rungs or {}
    return list[tonumber(index) or 0]
end

--- The number a table opens on. Older saves have no per-rung opening, so the
--  room's own opening is the fallback.
local function openingAt(index)
    local rung = rungAt(index)
    local opening = tonumber(rung and rung.opening) or tonumber(data().opening) or 100
    return math.max(2, math.floor(opening))
end

local function record(s, who, value)
    s.rolls = s.rolls or {}
    s.rolls[#s.rolls + 1] = { who = who, v = value }
    while #s.rolls > MAX_TRANSCRIPT do
        table.remove(s.rolls, 1)
    end
end

--- True once the shop owes enough to the cartel that the back room opens.
--  Deliberately the same gate the curator uses: the debt has to be a habit.
function B.Eligible()
    local campaign = db().campaign
    local paid = tonumber(campaign and campaign.paid) or 0
    return paid >= UNLOCK_PAYMENTS
end

--- Opens the room on a save that is already eligible. Returns true when it
--  opened just now, so the caller can say something about it once.
function B.Sync()
    local s = state()
    if not s then return false end
    if s.unlocked then return false end
    if not B.Eligible() then return false end
    s.unlocked = true
    return true
end

function B.Unlocked()
    local s = state()
    if not s then return false end
    if not s.unlocked then B.Sync() end
    return s.unlocked == true
end

--- The table's rungs, each with whether this shop is big enough for it.
--  The window refreshes its tab once a second, so the list is cached per shop
--  tier: it only changes when the shop changes size. Treat the result as
--  read-only; nothing in the room mutates it.
local rungCache, rungCacheTier
function B.Rungs()
    local tier = tonumber(db().tier) or 1
    if rungCache and rungCacheTier == tier then return rungCache end
    local list = {}
    for index, rung in ipairs(data().rungs or {}) do
        list[#list + 1] = {
            index = index,
            stake = rung.stake,
            name = rung.name,
            title = rung.title,
            purse = rung.purse,
            tier = rung.tier,
            opening = openingAt(index),
            rep = tonumber(rung.rep) or tonumber(data().repWin) or 1,
            allowed = tier >= (rung.tier or 1),
        }
    end
    rungCache, rungCacheTier = list, tier
    return list
end

--- The pot, the rake and what a win actually pays for a stake.
function B.Odds(stake)
    local value = math.max(0, math.floor(tonumber(stake) or 0))
    local gross = value * 2
    local rake = math.floor(gross * (tonumber(data().rake) or 0))
    return {
        stake = value,
        gross = gross,
        rake = rake,
        payout = math.max(0, gross - rake),
    }
end

--- A live hand whose stake is gone cannot hold the table. A hand-edited or
--  half-written save can leave `live` set with nothing on the felt, and the
--  "already open" refusal would then lock the player out of the room forever.
--  Repairing it here costs nothing: no credits were on the felt to lose.
local function heal(s)
    if not s or not s.live then return false end
    if (tonumber(s.stake) or 0) > 0 then return false end
    s.live = false
    s.stake = 0
    s.max = 0
    s.turn = "you"
    return true
end

--- The live hand, if one is on the felt.
function B.Sitting()
    local s = state()
    if not s then return nil end
    heal(s)
    if not s.live then return nil end
    return s
end

--- Sits down at a rung. The stake leaves the wallet here and stays on the felt.
function B.Open(index)
    local s = state()
    if not s then return false, "The back room is not ready." end
    if not B.Unlocked() then return false, (data().lines.locked or {})[1] or "The room is locked." end
    heal(s)
    if (tonumber(s.pending) or 0) > 0 then
        return false, "Take the pot off the felt before you sit down again."
    end
    if s.live then return false, "A hand is already open." end

    local rung = rungAt(index)
    if not rung then return false, "That table is not dealing." end
    if (tonumber(db().tier) or 1) < (rung.tier or 1) then
        return false, "That table wants a bigger shop."
    end

    local stake = math.floor(tonumber(rung.stake) or 0)
    if stake <= 0 or stake > MAX_STAKE then return false, "That stake is not real money." end
    if (tonumber(db().credits) or 0) < stake then return false, "Not enough credits for that stake." end

    db().credits = (tonumber(db().credits) or 0) - stake
    s.live = true
    s.stake = stake
    -- The stake is remembered after the hand settles so the room can say what
    -- was actually on the felt; `stake` itself goes back to zero with the pot.
    s.lastStake = stake
    s.rung = tonumber(index) or 1
    s.max = openingAt(index)
    s.open = s.max
    s.turn = "you"
    s.rolls = {}
    s.result = nil
    s.payout = 0
    s.ride = 0
    s.hands = (tonumber(s.hands) or 0) + 1
    return true, rung
end

--- Resolves a hand. A win does not pay into the wallet: the pot sits on the
--  felt as `pending` until the player takes it or rides it, which is the whole
--  decision the table is built around. This is also the only place the house
--  can take a stake, so no path pays a hand twice.
local function settle(s, won)
    local odds = B.Odds(s.stake)
    -- Where the room's regard stood before the hand. Standing is derived from
    -- hands sat through, so a win and a loss both move it; the announce below is
    -- the only thing that needs the before/after pair.
    local beforeIndex = B.Standing((tonumber(s.wins) or 0) + (tonumber(s.losses) or 0)).index
    s.live = false
    s.result = won and "win" or "lose"
    s.payout = won and odds.payout or 0
    s.max = 0
    s.turn = "you"
    s.stake = 0

    -- One entry per hand, written where the hand resolves, so a ridden pot
    -- never shows up twice in the table's history.
    s.log = s.log or {}
    s.log[#s.log + 1] = {
        won = won and true or false,
        stake = odds.stake,
        pot = won and odds.payout or 0,
        rung = tonumber(s.rung) or 0,
    }
    while #s.log > MAX_TRANSCRIPT - 1 do table.remove(s.log, 1) end

    -- The hand is the moment the shop's money changes state, so it says so. The
    -- pot is still on the felt: a win is announced as owed, not as banked.
    if ns.UI and ns.UI.Toast then
        if won then
            ns.UI.Toast(string.format("The table pays %s gc. Take it or ride it.",
                U.comma(odds.payout)))
        else
            ns.UI.Toast(string.format("The table keeps %s gc.", U.comma(odds.stake)))
        end
    end

    local rankUp = nil
    if won then
        s.pending = odds.payout
        s.wins = (tonumber(s.wins) or 0) + 1
        s.run = (tonumber(s.run) or 0) + 1
        s.best = math.max(tonumber(s.best) or 0, odds.payout - odds.stake)
        -- How far up the room this shop has actually won. Read by the
        -- achievements, never by the economy.
        s.wonRung = math.max(tonumber(s.wonRung) or 0, tonumber(s.rung) or 0)
        local rung = rungAt(s.rung)
        local rep = tonumber(rung and rung.rep) or tonumber(data().repWin) or 1
        db().reputation = math.min(1000, (tonumber(db().reputation) or 0) + rep)
    else
        s.pending = 0
        s.losses = (tonumber(s.losses) or 0) + 1
        s.run = 0
        s.ride = 0
        local rung = rungAt(s.rung)
        local name = (rung and rung.name) or "the house"
        if odds.stake >= LEDGER_STAKE and ns.History and ns.History.Add then
            ns.History.Add({
                kind = "backroom",
                text = "Lost the deathroll to " .. name,
                detail = string.format("stake %s", U.comma(odds.stake)),
                amount = -odds.stake,
            })
        end
    end

    -- A rank change is announced once, by the hand that caused it: the caller
    -- gets the new rank's name and nothing else. Settling again at the same rank
    -- returns nil, so the table cannot repeat itself every hand.
    local after = B.Standing((tonumber(s.wins) or 0) + (tonumber(s.losses) or 0))
    if after.index > beforeIndex then rankUp = after.rank end

    return won, rankUp
end

--- One exchange: the player throws, then the Baron answers. Each throw is a
--  real roll against the current ceiling. Ends the hand on a 1.
--  Returns nil when nothing is on the felt, otherwise a round summary.
function B.Roll()
    local s = state()
    if not s or not s.live then return nil end

    local round = { player = 0, baron = 0, won = nil, stake = s.stake }

    local ceiling = math.max(2, math.floor(tonumber(s.max) or data().opening))
    local playerRoll = math.random(ceiling)
    s.max = playerRoll
    record(s, "you", playerRoll)
    round.player = playerRoll
    if playerRoll == 1 then
        round.won, round.rankUp = settle(s, false)
        return round
    end

    local baronRoll = math.random(playerRoll)
    s.max = baronRoll
    record(s, "baron", baronRoll)
    round.baron = baronRoll
    if baronRoll == 1 then
        round.won, round.rankUp = settle(s, true)
        return round
    end

    s.turn = "you"
    round.won = nil
    return round
end

--- What is on the felt waiting for the player, if anything.
function B.Pending()
    local s = state()
    return math.max(0, math.floor(tonumber(s and s.pending) or 0))
end

--- Credits the pot that is sitting on the felt. This is the only place a won
--  hand reaches the wallet, so riding a pot can never pay twice.
function B.Take()
    local s = state()
    if not s then return false, "The back room is not ready." end
    local pending = math.max(0, math.floor(tonumber(s.pending) or 0))
    if pending <= 0 then return false, "Nothing is on the felt." end
    local rung = rungAt(s.rung)
    local name = (rung and rung.name) or "the house"
    local stake = math.max(0, math.floor(tonumber(s.lastStake) or 0))
    local rides = tonumber(s.ride) or 0
    db().credits = (tonumber(db().credits) or 0) + pending
    s.pending = 0
    s.result = "win"
    s.payout = pending
    if stake >= LEDGER_STAKE and ns.History and ns.History.Add then
        ns.History.Add({
            kind = "backroom",
            text = "Won the deathroll against " .. name,
            detail = rides > 0
                and string.format("rode the pot %d time%s", rides, rides == 1 and "" or "s")
                or string.format("pot %s", U.comma(pending)),
            amount = pending - stake,
        })
    end
    s.ride = 0
    return true, pending
end

--- The biggest pot this room will put back on the felt. A ride chain multiplies
--  the stake by 1.84 a win, so it passes this ceiling after roughly a dozen wins
--  at the Baron's table. The cap is not a punishment: it is the point where the
--  table stops covering the bet and the player has to take the money.
function B.RideCap()
    return MAX_STAKE
end

--- Whether the pot on the felt can be ridden again, and why not when it cannot.
function B.CanRide()
    local s = state()
    if not s then return false, "The back room is not ready." end
    local pending = math.max(0, math.floor(tonumber(s.pending) or 0))
    if pending <= 0 then return false, "Nothing is on the felt to ride." end
    if s.live then return false, "A hand is already open." end
    if pending > MAX_STAKE then
        return false, string.format("The house will not cover a pot over %s gc. Take it.",
            U.comma(MAX_STAKE))
    end
    return true
end

--- Puts the pot back on the felt as the next stake. No credit moves: the money
--  was never in the wallet, it is simply staked again for another hand, which
--  is why riding can never create credits.
function B.Ride()
    local s = state()
    if not s then return false, "The back room is not ready." end
    local allowed, why = B.CanRide()
    if not allowed then return false, why end
    local pending = math.max(0, math.floor(tonumber(s.pending) or 0))
    s.pending = 0
    s.live = true
    s.stake = pending
    s.lastStake = pending
    s.max = openingAt(s.rung)
    s.open = s.max
    s.turn = "you"
    s.rolls = {}
    s.result = nil
    s.payout = 0
    s.hands = (tonumber(s.hands) or 0) + 1
    s.ride = (tonumber(s.ride) or 0) + 1
    return true, pending
end

--- Standing up while the dice are still in the cup refunds the stake. Once a
--  throw has been made the hand is on the felt and walking away forfeits it.
function B.Walk()
    local s = state()
    if not s or not s.live then return false, "Nothing is on the felt." end
    if not B.CanWalk() then return false, "The dice are already rolling." end
    local odds = B.Odds(s.stake)
    db().credits = (tonumber(db().credits) or 0) + odds.stake
    s.lastStake = odds.stake
    s.live = false
    s.stake = 0
    s.max = 0
    s.turn = "you"
    s.rolls = {}
    s.result = "walk"
    s.payout = 0
    return true
end

--- Whether the player may still stand up without losing the stake.
function B.CanWalk()
    local s = state()
    if not s or not s.live then return false end
    return (s.rolls == nil) or (#s.rolls == 0)
end

--- A spoken line for the table, filled with the hand's numbers.
--  Never says the same thing twice in a row: a room that repeats itself reads as
--  a room that is not paying attention. The memory is per session, not in the save.
local lastLine, lastIndex = {}, {}
function B.Line(key, vars)
    local pool = (data().lines or {})[key]
    if type(pool) ~= "table" or #pool == 0 then return "" end
    local pick = math.random(#pool)
    if #pool > 1 and pick == lastIndex[key] then
        pick = (pick % #pool) + 1
    end
    lastIndex[key] = pick
    lastLine[key] = pool[pick]
    return U.fill(pool[pick], vars or {})
end

--- Which spoken pool the table at `index` uses for a hand's result. The room has
--  one voice for the felt, and a named table reacts in its own: the pool is keyed
--  `win<N>`/`lose<N>` and the room's line is the fallback whenever that table has
--  nothing of its own. Additive data only -- nothing here is stored, and a save
--  written by an older build reads exactly the same lines it always did.
function B.ReactionKey(base, index)
    base = tostring(base or "")
    local rung = rungAt(index)
    if not rung then return base end
    local key = base .. tostring(tonumber(index) or 0)
    local pool = (data().lines or {})[key]
    if type(pool) == "table" and #pool > 0 then return key end
    return base
end

-- How the room reads a player. Standing is derived on demand from hands sat
-- through (wins + losses), never stored: a save written before this line reads
-- exactly the same ranks as a fresh one, and nothing here can change the books.
local STANDING = {
    { at = 0, name = "unknown to the room" },
    { at = 5, name = "a face at the table" },
    { at = 15, name = "a regular" },
    { at = 40, name = "a name the house knows" },
    { at = 100, name = "the room's problem" },
}

--- Which rung of the room's regard this shop has reached. `hands` may be given
-- by a caller that already knows the count (settle, between increments).
function B.Standing(hands)
    local s = state() or {}
    local played = tonumber(hands)
    if not played then
        played = (tonumber(s.wins) or 0) + (tonumber(s.losses) or 0)
    end
    local index = 1
    for position = 1, #STANDING do
        if played >= STANDING[position].at then index = position end
    end
    local nextAt = STANDING[index + 1] and STANDING[index + 1].at or nil
    return {
        played = played,
        rank = STANDING[index].name,
        index = index,
        nextAt = nextAt,
        ranks = #STANDING,
    }
end

--- Which spoken pool the felt should use for this shop. A table that knows you
-- says so instead of reading the same sit-down line to everybody; the rank is
-- the standing that is already derived, never a stored one.
function B.OpeningKey(firstSit)
    local standing = B.Standing()
    if standing.index >= 2 then return "regard" .. standing.index end
    return firstSit and "greeting" or "open"
end

-- What each rung makes of a player, in the room's own voice. The thresholds are
-- standing ranks (`STANDING`), not hand counts, so a table's reading of you moves
-- the moment the header does. Rung one sits with anyone who can pay, which is the
-- joke: it is the only table that has no opinion.
local RUNG_REGARD = {
    {
        at = 1,
        low = "Nib will sit with anyone who can pay.",
        high = "Nib will sit with anyone who can pay.",
    },
    {
        at = 2,
        low = "Sable takes your stake, but not your name.",
        high = "Sable knows your name now. That costs extra.",
    },
    {
        at = 3,
        low = "Old Gristle deals to strangers. You are still one.",
        high = "Old Gristle nods when you sit down.",
    },
    {
        at = 4,
        low = "Baron Vex has never heard of your shop.",
        high = "Baron Vex knows the shop's name. It is not a compliment.",
    },
}

--- What the table at `index` makes of this shop right now. Derived from the
-- standing the header already shows, so the ladder and the header cannot
-- disagree, and nothing here is stored.
function B.RungLine(index)
    local rung = rungAt(index)
    if not rung then return "" end
    local regard = RUNG_REGARD[tonumber(index) or 0]
    if not regard then return "" end
    local standing = B.Standing()
    return standing.index >= regard.at and regard.high or regard.low
end

--- The room's record, for the header.
function B.Record()
    local s = state() or {}
    local wins = tonumber(s.wins) or 0
    local losses = tonumber(s.losses) or 0
    local standing = B.Standing(wins + losses)
    return {
        wins = wins,
        losses = losses,
        run = tonumber(s.run) or 0,
        best = tonumber(s.best) or 0,
        hands = wins + losses,
        played = standing.played,
        rank = standing.rank,
        nextAt = standing.nextAt,
    }
end

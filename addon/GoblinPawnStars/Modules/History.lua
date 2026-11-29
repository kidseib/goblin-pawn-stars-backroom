--[[ Goblin Pawn Stars -------------------------------------------------------
    Modules/History.lua
    Newest-first ledger of sales, purchases, expenses and notable events.

    Retention is two-tier on purpose. The detail list is bounded (250 newest
    entries); anything older is folded into a per-day bucket that keeps a count,
    a signed credit total and how many of each kind happened. The save therefore
    stops growing, the day's numbers survive the entry, and no statement in the
    UI has to pretend the list is complete.
--------------------------------------------------------------------------- ]]

local ADDON, ns = ...
local U = ns.Util
local DB = ns.DB
local H = {}
ns.History = H

local MAX_ENTRIES = 250
local MAX_DAYS = 90

-- Kinds that keep a per-day count, so a folded day still says what happened.
local COUNTED = { sale = true, purchase = true, expense = true, market = true, achievement = true }
local ROLLUP_FIELDS = { "count", "net", "sale", "purchase", "expense", "market", "achievement" }

local function rollup(db)
    if type(db.historyRollup) ~= "table" then db.historyRollup = {} end
    return db.historyRollup
end

local function bucketFor(db, day)
    local days = rollup(db)
    local bucket = days[day]
    if type(bucket) ~= "table" then
        bucket = { count = 0, net = 0 }
        days[day] = bucket
    end
    return bucket
end

-- An entry leaving the detail list is not an entry leaving the books: its day
-- keeps the count and the credits, so "what did I make yesterday" never depends
-- on how much detail the save can still afford to carry.
local function fold(db, entry)
    if type(entry) ~= "table" then return end
    local day = entry.day or U.today()
    local bucket = bucketFor(db, day)
    bucket.count = bucket.count + 1
    bucket.net = bucket.net + (tonumber(entry.amount) or 0)
    local kind = entry.kind
    if kind and COUNTED[kind] then bucket[kind] = (bucket[kind] or 0) + 1 end
end

-- Ninety days is a quarter of a year of daily totals; past that the oldest day
-- goes, so the roll-up itself cannot grow without bound either.
local function trimDays(db)
    local days = rollup(db)
    local keys, total = {}, 0
    for key in pairs(days) do
        keys[#keys + 1] = key
        total = total + 1
    end
    if total <= MAX_DAYS then return end
    table.sort(keys)
    for index = 1, total - MAX_DAYS do
        days[keys[index]] = nil
    end
end

-- Trims an oversized detail list (an imported or older save) into the roll-up.
-- Safe to call repeatedly: it folds only what is over the cap.
function H.Prune(db)
    db = db or DB.Get()
    if type(db) ~= "table" then return end
    if type(db.history) ~= "table" then db.history = {} end
    while #db.history > MAX_ENTRIES do
        fold(db, table.remove(db.history))
    end
    trimDays(db)
end

function H.Add(entry)
    if type(entry) ~= "table" then return end
    local db = DB.Get()
    if type(db.history) ~= "table" then db.history = {} end

    entry.at = entry.at or U.now()
    entry.day = entry.day or U.today()

    table.insert(db.history, 1, entry)
    H.Prune(db)
    return entry
end

-- Newest first. `offset` skips that many matches before collecting, which is
-- how the ledger reaches page two without copying the save into another list.
function H.List(kind, limit, offset)
    local db = DB.Get()
    local list = {}
    local skip = tonumber(offset) or 0
    for _, entry in ipairs(db.history) do
        if not kind or kind == "all" or entry.kind == kind then
            if skip > 0 then
                skip = skip - 1
            else
                list[#list + 1] = entry
                if limit and #list >= limit then break end
            end
        end
    end
    return list
end

-- How many entries a filter would show, so a pager can say "of 137" without
-- building the list it is counting.
function H.Count(kind)
    local db = DB.Get()
    if not kind or kind == "all" then return #db.history end
    local total = 0
    for _, entry in ipairs(db.history) do
        if entry.kind == kind then total = total + 1 end
    end
    return total
end

-- Newest day first. Each row is the folded summary of entries the detail list no
-- longer holds; `count` includes entries still in the list for that day.
function H.Days(limit)
    local days = rollup(DB.Get())
    local keys = {}
    for key in pairs(days) do keys[#keys + 1] = key end
    table.sort(keys, function(a, b) return tostring(a) > tostring(b) end)

    local out = {}
    local wanted = limit or #keys
    for index = 1, math.min(#keys, wanted) do
        local bucket = days[keys[index]]
        if type(bucket) == "table" then
            out[#out + 1] = {
                day = keys[index],
                count = tonumber(bucket.count) or 0,
                net = tonumber(bucket.net) or 0,
                sale = tonumber(bucket.sale) or 0,
                expense = tonumber(bucket.expense) or 0,
            }
        end
    end
    return out
end

function H.DayCount()
    local total = 0
    for _ in pairs(rollup(DB.Get())) do total = total + 1 end
    return total
end

function H.Limits()
    return MAX_ENTRIES, MAX_DAYS
end

function H.Clear()
    DB.Get().history = {}
end

function H.Sum(kind)
    local total = 0
    for _, entry in ipairs(DB.Get().history) do
        if entry.kind == kind and entry.amount then total = total + entry.amount end
    end
    return total
end

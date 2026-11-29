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
-- `backroom` belongs here: a big hand is a real ledger entry, and a day that
-- quietly dropped it would under-report what the table did to the shop.
local COUNTED = {
    sale = true, purchase = true, expense = true, market = true,
    achievement = true, backroom = true,
}
local ROLLUP_FIELDS = {
    "count", "net", "sale", "purchase", "expense", "market", "achievement", "backroom",
}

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

-- Newest day first, optionally narrowed to one kind and paged by day rather
-- than by entry. `count` is the number for the requested kind (or every kind);
-- `totalCount` is always the whole day, and `net` is always the whole day's
-- credits because the roll-up does not split credits per kind.
function H.DayPage(kind, limit, offset)
    local days = rollup(DB.Get())
    local rows = {}
    for key, bucket in pairs(days) do
        if type(bucket) == "table" then
            local total = tonumber(bucket.count) or 0
            local wanted = total
            if kind and kind ~= "all" then
                wanted = tonumber(bucket[kind]) or 0
            end
            if wanted > 0 then
                rows[#rows + 1] = {
                    day = key,
                    count = wanted,
                    totalCount = total,
                    net = tonumber(bucket.net) or 0,
                    sale = tonumber(bucket.sale) or 0,
                    purchase = tonumber(bucket.purchase) or 0,
                    expense = tonumber(bucket.expense) or 0,
                    market = tonumber(bucket.market) or 0,
                    achievement = tonumber(bucket.achievement) or 0,
                    backroom = tonumber(bucket.backroom) or 0,
                }
            end
        end
    end
    table.sort(rows, function(a, b) return tostring(a.day) > tostring(b.day) end)

    local skip = tonumber(offset) or 0
    local out = {}
    for index = skip + 1, #rows do
        out[#out + 1] = rows[index]
        if limit and #out >= limit then break end
    end
    return out
end

-- How many days a filter would show, so the day view can page without building
-- the rows it is counting.
function H.DayTotal(kind)
    local total = 0
    for _, bucket in pairs(rollup(DB.Get())) do
        if type(bucket) == "table" then
            local wanted
            if not kind or kind == "all" then
                wanted = tonumber(bucket.count) or 0
            else
                wanted = tonumber(bucket[kind]) or 0
            end
            if wanted > 0 then total = total + 1 end
        end
    end
    return total
end

-- Which icon a transaction wears. Back-room hands get the die so a gambler can
-- pick them out of a page of sales without reading a word.
local KIND_ICON = {
    backroom = "Interface\\Icons\\INV_Misc_Dice_02",
}
local DEFAULT_ICON = "Interface\\Icons\\INV_Misc_Note_01"

function H.KindIcon(kind)
    return KIND_ICON[kind] or DEFAULT_ICON
end

-- Seven days at a glance: the same rows the day view pages, newest first. There is
-- no second store and no second rule: a strip that disagreed with the page below it
-- would be worse than no strip.
-- Day keys are stored as YYYY-MM-DD, so the week a day belongs to is a fact
-- about the key, not a new field: days since the epoch, split into sevens. The
-- strip can then mark where one week ends and the next begins without keeping a
-- second calendar that could drift from the ledger.
local function dayNumber(year, month, day)
    if month <= 2 then year = year - 1 end
    local era = math.floor(year / 400)
    local yearOfEra = year - era * 400
    local monthShift = (month + 9) % 12
    local dayOfYear = math.floor((153 * monthShift + 2) / 5) + day - 1
    local dayOfEra = yearOfEra * 365 + math.floor(yearOfEra / 4)
        - math.floor(yearOfEra / 100) + dayOfYear
    return era * 146097 + dayOfEra - 719468
end

--- Which week a stored day key falls in. Nil for anything that is not a date.
function H.WeekOf(day)
    if type(day) ~= "string" then return nil end
    local year, month, date = day:match("^(%d%d%d%d)%-(%d%d)%-(%d%d)$")
    if not year then return nil end
    return math.floor(dayNumber(tonumber(year), tonumber(month), tonumber(date)) / 7)
end

-- The strip is the first page of days plus where the week turns inside it. A row
-- is marked when its week differs from the row below (older) one; the oldest row
-- in the strip has no older neighbour to compare with, so it is never marked.
function H.WeekStrip(kind)
    local rows = H.DayPage(kind, 7, 0)
    local previous
    for index = #rows, 1, -1 do
        local week = H.WeekOf(rows[index].day)
        if week then
            rows[index].weekStart = (previous ~= nil and week ~= previous) or nil
            previous = week
        end
    end
    return rows
end

function H.Days(limit)
    return H.DayPage("all", limit, 0)
end

function H.DayCount()
    local total = 0
    for _ in pairs(rollup(DB.Get())) do total = total + 1 end
    return total
end

function H.Limits()
    return MAX_ENTRIES, MAX_DAYS
end

-- What the books are actually holding, for the caption that says so. The detail
-- list is bounded by entries and the roll-up by days, so a long-lived save can
-- read this without guessing either bound. `oldest` is the first day still on
-- the books once the roll-up has been trimmed.
function H.Retention()
    local db = DB.Get()
    local days, oldest, folded = 0, nil, 0
    for key, bucket in pairs(rollup(db)) do
        if type(bucket) == "table" then
            days = days + 1
            folded = folded + (tonumber(bucket.count) or 0)
            local stamp = tostring(key)
            if not oldest or stamp < oldest then oldest = stamp end
        end
    end
    return {
        entries = MAX_ENTRIES,
        days = MAX_DAYS,
        listed = type(db.history) == "table" and #db.history or 0,
        foldedDays = days,
        foldedEntries = folded,
        oldest = oldest,
    }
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

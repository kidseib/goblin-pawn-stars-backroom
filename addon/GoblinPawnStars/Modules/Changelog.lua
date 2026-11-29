--[[ Goblin Pawn Stars -------------------------------------------------------
    Modules/Changelog.lua
    Reads Data/Changelog.lua for the two places that talk about a new build: the
    login line in Modules/Clock.lua and the update card in UI/WelcomeFrame.lua.
    The version comparison is done here, not with string ordering, because
    "2.10.0" sorts before "2.9.0" as text and an update from 2.9.0 would then look
    like a downgrade.
--------------------------------------------------------------------------- ]]

local ADDON, ns = ...
local C = {}
ns.Changelog = C

local function parts(version)
    local major, minor, patch = tostring(version or ""):match("^(%d+)%.(%d+)%.(%d+)$")
    if not major then return nil end
    return tonumber(major), tonumber(minor), tonumber(patch)
end

--- A comparator over dotted versions: negative, zero or positive. A value that
--  cannot be read sorts below every real version, so an unreadable save can never
--  hide a note it should have been shown.
function C.Compare(a, b)
    local a1, a2, a3 = parts(a)
    local b1, b2, b3 = parts(b)
    if not a1 then return b1 and -1 or 0 end
    if not b1 then return 1 end
    if a1 ~= b1 then return a1 < b1 and -1 or 1 end
    if a2 ~= b2 then return a2 < b2 and -1 or 1 end
    if a3 ~= b3 then return a3 < b3 and -1 or 1 end
    return 0
end

local function data()
    local table_ = ns.Data and ns.Data.Changelog
    if type(table_) ~= "table" then return nil end
    return table_
end

local function entry(version)
    if type(version) ~= "string" or version == "" then return nil end
    local all = data()
    if not all then return nil end
    local found = all[version]
    if type(found) ~= "table" then return nil end
    return found
end

--- The one-sentence note for a version, or nil when that build has no note.
function C.Line(version)
    local found = entry(version)
    if found and type(found.line) == "string" and found.line ~= "" then return found.line end
    return nil
end

--- The bullets for a version, or nil. Callers must treat nil as "say nothing"
--  rather than substituting filler: the card hides instead of inventing copy.
function C.Bullets(version)
    local found = entry(version)
    if found and type(found.bullets) == "table" and #found.bullets > 0 then return found.bullets end
    return nil
end

--- The newest entry a player coming from `previous` has not seen. `previous` nil
--  means "everything" (a fresh install); a previous version equal to or newer
--  than every entry returns nil, which is the same answer as "already on this
--  build" and is why the card has to fall back to the newest note itself.
function C.Since(previous)
    local all = data()
    if not all then return nil end
    local best, bestVersion
    for version, found in pairs(all) do
        if type(found) == "table" then
            local unseen = (previous == nil) or (C.Compare(version, previous) > 0)
            if unseen and (not bestVersion or C.Compare(version, bestVersion) > 0) then
                best, bestVersion = found, version
            end
        end
    end
    if not best then return nil end
    return { version = bestVersion, line = best.line, bullets = best.bullets }
end

--- The note the update card shows: the newest one built, whatever the player was
--  on. This is what makes a long absence show something true instead of a
--  generic "polish and fixes" line.
function C.Newest()
    return C.Since(nil)
end

--[[ Goblin Pawn Stars -------------------------------------------------------
    UI/Tabs/Backroom.lua
    The back room: a deathroll table on green felt, one throw per click.

    Layout is fixed to the tab host (744 x 508): a strip for the opponent and
    the room's record, the felt where the hand happens, and a footer that holds
    the house rules next to the throws already made. Nothing here polls; every
    change arrives through Refresh() after a click.
--------------------------------------------------------------------------- ]]

local ADDON, ns = ...
local U = ns.Util
local DB = ns.DB
local T = ns.Theme
local W = ns.Widgets

local DICE = "Interface\\Icons\\INV_Misc_Dice_02"
local function rulesText(opening, rakePercent)
    return string.format("This table opens at %d. Whoever rolls a 1 loses the hand; any "
        .. "other number becomes the other side's ceiling, so the range only shrinks. "
        .. "The pot is the doubled stake less the house's %d%%. The stake goes on the "
        .. "felt the moment you sit down and cannot be taken back once the die is "
        .. "thrown.", opening, rakePercent)
end

local RAKE_PERCENT = math.floor((tonumber(ns.Data.Backroom.rake) or 0) * 100 + 0.5)

ns.UI.Tabs.backroom = {
    title = "Back Room",
    icon = DICE,
    Create = function(parent)
        local ui = { selected = 1, stakeButtons = {}, talk = "" }

        -------------------------------------------------------------------
        -- The room: who is dealing, what the room owes you, what it says
        -------------------------------------------------------------------
        local room = W.Panel(parent, "parchment")
        room:SetPoint("TOPLEFT", 0, 0)
        room:SetPoint("TOPRIGHT", 0, 0)
        room:SetHeight(116)

        local seal = W.Icon(room, 40, DICE)
        seal:SetPoint("TOPLEFT", 12, -12)

        local heading = W.Text(room, "THE BACK ROOM", 9, T.colors.goldDim)
        heading:SetPoint("TOPLEFT", 62, -9)

        ui.opponent = W.Text(room, "", 19, T.colors.gold)
        ui.opponent:SetPoint("TOPLEFT", 62, -21)
        ui.opponent:SetPoint("TOPRIGHT", -186, -21)

        ui.opponentTitle = W.Text(room, "", 10, T.colors.muted)
        ui.opponentTitle:SetPoint("TOPLEFT", 62, -45)
        ui.opponentTitle:SetPoint("TOPRIGHT", -186, -45)

        ui.record = W.Text(room, "", 10, T.colors.parchment)
        ui.record:SetPoint("TOPRIGHT", -12, -11)
        ui.record:SetJustifyH("RIGHT")

        -- Standing: how many hands this shop has actually sat through, and what
        -- the room calls it. Derived from wins + losses on every refresh, so it
        -- cannot drift from the record above it.
        ui.standing = W.Text(room, "", 9, T.colors.dim)
        ui.standing:SetPoint("TOPRIGHT", -12, -40)
        ui.standing:SetWidth(190)
        ui.standing:SetJustifyH("RIGHT")
        W.Tip(ui.standing, function()
            local record = ns.Backroom.Record()
            local lines = {
                { "How the room reads you", 0.94, 0.78, 0.33 },
                { string.format("%d hands sat through: %d won, %d lost.",
                    record.played, record.wins, record.losses), 0.91, 0.85, 0.69 },
                { "The room counts every hand, not just the ones you win.",
                    0.62, 0.58, 0.47 },
            }
            if record.nextAt then
                lines[#lines + 1] = { string.format("%d more hands and it will call you something else.",
                    record.nextAt - record.played), 0.62, 0.58, 0.47 }
            end
            return lines
        end)

        ui.roomText = W.Text(room, "", 10, T.colors.parchment)
        ui.roomText:SetPoint("TOPLEFT", 62, -61)
        ui.roomText:SetPoint("TOPRIGHT", -12, -61)
        ui.roomText:SetHeight(28)
        ui.roomText:SetWordWrap(true)
        ui.roomText:SetSpacing(1)

        -- The table's own voice. Two lines, so a long line wraps instead of
        -- running under the seal.
        -- The dealer's last line lives in `lastLine`, never in `ui.talk`: the
        -- widget and the sentence were the same field once, so the first hand
        -- settled from the felt replaced the label with a string and the next
        -- refresh called SetText on a string.
        ui.lastLine = ""
        ui.talk = W.Text(room, "", 10, T.colors.goldDim)
        ui.talk:SetPoint("TOPLEFT", 62, -90)
        ui.talk:SetPoint("TOPRIGHT", -12, -90)
        ui.talk:SetHeight(24)
        ui.talk:SetWordWrap(true)

        -------------------------------------------------------------------
        -- The felt
        -------------------------------------------------------------------
        local felt = W.Panel(parent, "panel")
        felt:SetPoint("TOPLEFT", 0, -124)
        felt:SetPoint("TOPRIGHT", 0, -124)
        felt:SetHeight(240)

        local feltLabel = W.Text(felt, "THE FELT", 9, T.colors.goldDim)
        feltLabel:SetPoint("TOPLEFT", 12, -7)

        -- The ceiling is the whole game: one number that only ever falls.
        ui.ceiling = W.Number(felt, "100", 34, T.colors.gold)
        ui.ceiling:SetPoint("TOPLEFT", 12, -20)

        ui.ceilingCaption = W.Text(felt, "ROLLING 1-100", 9, T.colors.dim)
        ui.ceilingCaption:SetPoint("TOPLEFT", 12, -58)

        ui.rangeBar = W.Bar(felt, 214, 6, T.colors.gold)
        ui.rangeBar:SetPoint("TOPLEFT", 12, -74)

        ui.rangeCaption = W.Text(felt, "", 9, T.colors.dim)
        ui.rangeCaption:SetPoint("TOPLEFT", 12, -84)

        ui.turn = W.Text(felt, "", 10, T.colors.muted)
        ui.turn:SetPoint("TOPLEFT", 236, -30)
        ui.turn:SetPoint("TOPRIGHT", -12, -30)

        -- Two die tiles: your throw and the house's answer. A tile with nothing
        -- on it reads "-", so an empty felt never looks like a zero.
        local function tile(anchorX, caption)
            local card = W.Panel(felt, "panel")
            card:SetPoint("TOPLEFT", anchorX, -100)
            card:SetSize(150, 62)
            local label = W.Text(card, caption, 9, T.colors.dim)
            label:SetPoint("TOPLEFT", 8, -6)
            local icon = W.Icon(card, 22, DICE)
            icon:SetPoint("TOPRIGHT", -8, -16)
            local number = W.Number(card, "-", 30, T.colors.parchment)
            number:SetPoint("TOPLEFT", 8, -20)
            return number
        end
        ui.yourRoll = tile(12, "YOUR THROW")
        ui.baronRoll = tile(172, "THE HOUSE")

        ui.result = W.Text(felt, "", 11, T.colors.gold)
        ui.result:SetPoint("TOPLEFT", 336, -100)
        ui.result:SetPoint("TOPRIGHT", -12, -100)
        ui.result:SetJustifyH("LEFT")
        ui.result:SetWordWrap(true)
        ui.result:SetHeight(62)

        -- Stake ladder. A rung the shop is too small for stays visible but
        -- disabled, so the player can see what a bigger shop buys.
        for index = 1, 4 do
            local button = W.Button(felt, "", 104, 24, function()
                ui.selected = index
                if ns.UI and ns.UI.Refresh then ns.UI.Refresh() end
            end, "neutral")
            button:SetPoint("BOTTOMLEFT", 12 + (index - 1) * 112, 70)
            ui.stakeButtons[index] = button

            -- A disabled button has to say why it is disabled: the stake ladder
            -- is the room's whole menu.
            W.Tip(button, function()
                local entries = ns.Backroom.Rungs()
                local entry = entries[index]
                if not entry then return { { "This table is not dealing." } } end
                local live = ns.Backroom.Sitting()
                local rows = {
                    { string.format("%s - %s gc", entry.name, U.comma(entry.stake)), 0.94, 0.78, 0.33 },
                    { entry.title or "", 0.72, 0.68, 0.57 },
                    { string.format("Opens at %d, pays %d standing for a won hand.",
                        entry.opening or 0, entry.rep or 0), 0.85, 0.82, 0.7 },
                }
                -- What this table makes of the shop right now: the ladder and
                -- the standing line read the same derived number.
                rows[#rows + 1] = { ns.Backroom.RungLine(index), 0.62, 0.74, 0.6 }
                local shopTier = tonumber(DB.Get().tier) or 1
                if shopTier < (entry.tier or 1) then
                    rows[#rows + 1] = { string.format("Needs a tier %d shop; yours is tier %d.",
                        entry.tier or 1, shopTier), 0.86, 0.38, 0.32 }
                elseif (tonumber(DB.Get().credits) or 0) < entry.stake then
                    rows[#rows + 1] = { string.format("You are %s gc short.",
                        U.comma(entry.stake - (tonumber(DB.Get().credits) or 0))), 0.86, 0.38, 0.32 }
                elseif live then
                    rows[#rows + 1] = { "Finish the hand on the felt first.", 0.86, 0.38, 0.32 }
                else
                    rows[#rows + 1] = { "Click to pick this table, then sit down.", 0.55, 0.8, 0.5 }
                end
                return rows
            end)
        end

        ui.odds = W.Text(felt, "", 10, T.colors.muted)
        ui.odds:SetPoint("BOTTOMLEFT", 12, 52)
        ui.odds:SetPoint("BOTTOMRIGHT", -12, 52)

        local function press()
            -- A rank notice belongs to the hand that caused it, so any further
            -- action at the table dismisses it.
            ui.rankNote = nil
            if not ns.Backroom.Unlocked() then
                if ns.UI and ns.UI.ShowTab then ns.UI.ShowTab("deed") end
                return
            end
            if ns.Backroom.Pending() > 0 then
                local ok, paid = ns.Backroom.Take()
                if not ok then
                    if ns.UI and ns.UI.Toast then ns.UI.Toast(tostring(paid or "Nothing to take.")) end
                    return
                end
                if ns.Sound then ns.Sound.Play("coin") end
                if ns.UI and ns.UI.Toast then
                    ns.UI.Toast(string.format("You take %s gc off the felt.", U.comma(paid or 0)))
                end
                if ns.UI and ns.UI.Refresh then ns.UI.Refresh() end
                return
            end
            local live = ns.Backroom.Sitting()
            if live then
                local round = ns.Backroom.Roll()
                if round and round.rankUp then ui.rankNote = round.rankUp end
                if ns.Sound then ns.Sound.Play("dice") end
                if round and round.won ~= nil then
                    local rung = ns.Backroom.Rungs()[round.rung or live.rung or 1]
                    local name = (rung and rung.name) or "the house"
                    local odds = ns.Backroom.Odds(round.stake or 0)
                    local vars = { name = name, pot = U.comma(odds.payout), stake = U.comma(odds.stake) }
                    local key = "lose"
                    if round.won then
                        local record = ns.Backroom.Record()
                        if (tonumber(record.run) or 0) >= 3 then
                            key = "run"
                        elseif odds.payout >= 1000 then
                            key = "bigpot"
                        else
                            key = "win"
                        end
                    end
                    local line = ns.Backroom.Line(
                        ns.Backroom.ReactionKey(key, round.rung or live.rung or 1), vars)
                    ui.lastLine = line
                    if ns.UI and ns.UI.Toast then
                        ns.UI.Toast(line ~= "" and line
                            or (round.won and "The pot is yours." or "The die found the one."))
                    end
                    if ns.Sound then
                        ns.Sound.Play(round.rankUp and "rank" or (round.won and "coin" or "loss"))
                    end
                end
                if ns.UI and ns.UI.Refresh then ns.UI.Refresh() end
                return
            end
            local ok, why = ns.Backroom.Open(ui.selected)
            if not ok then
                if ns.UI and ns.UI.Toast then ns.UI.Toast(why or "The table stays shut.") end
                return
            end
            local rung = ns.Backroom.Rungs()[ui.selected]
            if ns.Sound then ns.Sound.Play("dice") end
            if rung then
                local firstSit = (tonumber(ns.Backroom.Record().hands) or 0) <= 1
                ui.lastLine = ns.Backroom.Line(ns.Backroom.OpeningKey(firstSit),
                    { name = rung.name, stake = U.comma(rung.stake) })
                if ns.UI and ns.UI.Toast then ns.UI.Toast(ui.lastLine) end
            end
            if ns.UI and ns.UI.Refresh then ns.UI.Refresh() end
        end

        ui.rollButton = W.Button(felt, "Sit down", 200, 40, press, "gold")
        ui.rollButton:SetPoint("BOTTOMLEFT", 12, 8)

        -- The felt is a table, so the felt itself throws: anywhere on it that is
        -- not already a button. Bigger target, no hunting for the small button
        -- between hands.
        felt:EnableMouse(true)
        felt:SetScript("OnMouseUp", function(_, mouseButton)
            if mouseButton == "RightButton" then return end
            press()
        end)
        W.Tip(felt, function()
            if ns.Backroom.Pending() > 0 then
                return { { "The felt", 0.94, 0.78, 0.33 },
                    { "Click the pot to take it, or use RIDE to stake it again.", 0.85, 0.82, 0.7 } }
            end
            if ns.Backroom.Sitting() then
                return { { "The felt", 0.94, 0.78, 0.33 },
                    { "Click anywhere on the felt to throw the die.", 0.85, 0.82, 0.7 } }
            end
            return { { "The felt", 0.94, 0.78, 0.33 },
                { "Nothing is staked. Pick a table below and sit down.", 0.85, 0.82, 0.7 } }
        end)

        ui.walkButton = W.Button(felt, "Sit out", 140, 40, function()
            if ns.Backroom.Pending() > 0 then
                local ok, staked = ns.Backroom.Ride()
                if not ok then
                    if ns.UI and ns.UI.Toast then ns.UI.Toast(tostring(staked or "Nothing to ride.")) end
                    return
                end
                if ns.Sound then ns.Sound.Play("dice") end
                if ns.UI and ns.UI.Toast then
                    ns.UI.Toast(string.format("Your %s gc rides on the next hand.", U.comma(staked or 0)))
                end
                if ns.UI and ns.UI.Refresh then ns.UI.Refresh() end
                return
            end
            local ok, why = ns.Backroom.Walk()
            if not ok then
                if ns.UI and ns.UI.Toast then ns.UI.Toast(why or "The dice are already rolling.") end
                return
            end
            local rung = ns.Backroom.Rungs()[ui.selected]
            local beforeThrow = ns.Backroom.CanWalk()
            if ns.Sound then ns.Sound.Play("walk") end
            ui.lastLine = ns.Backroom.Line(beforeThrow and "sitout" or "walk",
                { name = (rung and rung.name) or "The house" })
            if ns.UI and ns.UI.Toast then ns.UI.Toast(ui.lastLine) end
            if ns.UI and ns.UI.Refresh then ns.UI.Refresh() end
        end, "neutral")
        ui.walkButton:SetPoint("BOTTOMLEFT", 220, 8)

        -------------------------------------------------------------------
        -- Footer: the rules next to the throws already made
        -------------------------------------------------------------------
        local footer = W.Panel(parent, "panel")
        footer:SetPoint("TOPLEFT", 0, -372)
        footer:SetPoint("TOPRIGHT", 0, -372)
        footer:SetHeight(136)

        local rulesLabel = W.Text(footer, "HOUSE RULES", 9, T.colors.goldDim)
        rulesLabel:SetPoint("TOPLEFT", 12, -7)

        ui.rules = W.Text(footer, rulesText(tonumber(ns.Data.Backroom.opening) or 100, RAKE_PERCENT),
            9, T.colors.dim)
        ui.rules:SetPoint("TOPLEFT", 12, -21)
        ui.rules:SetWidth(360)
        ui.rules:SetWordWrap(true)
        ui.rules:SetHeight(78)

        local logLabel = W.Text(footer, "LAST THROWS", 9, T.colors.goldDim)
        logLabel:SetPoint("TOPLEFT", 392, -7)

        ui.transcript = W.Text(footer, "", 11, T.colors.parchment)
        ui.transcript:SetPoint("TOPLEFT", 392, -23)
        ui.transcript:SetPoint("TOPRIGHT", -12, -23)
        ui.transcript:SetWordWrap(true)
        ui.transcript:SetHeight(70)

        ui.session = W.Text(footer, "", 9, T.colors.muted)
        ui.session:SetPoint("BOTTOMLEFT", 392, 8)
        ui.session:SetPoint("BOTTOMRIGHT", -12, 8)
        ui.session:SetWordWrap(true)

        -------------------------------------------------------------------
        -- Refresh
        -------------------------------------------------------------------
        local function currentRungIndex()
            local sitting = ns.Backroom.Sitting()
            if sitting then return sitting.rung or 1 end
            return ui.selected
        end

        local function dieColor(text)
            local value = tonumber(text)
            if value == nil then return T.colors.dim end
            if value == 1 then return T.colors.red end
            return T.colors.parchment
        end

        function ui.Refresh()
            -- Always the live table: Core/Persist can hand over the character's
            -- SavedVariables after the window exists and swap ns.db for a new
            -- one, so a captured reference would show the stale shop forever.
            local db = DB.Get()
            local unlocked = ns.Backroom.Unlocked()
            local sitting = ns.Backroom.Sitting()
            local rungs = ns.Backroom.Rungs()
            local index = currentRungIndex()
            local rung = rungs[index] or rungs[1]
            local state = db.backroom or {}

            ui.opponent:SetText(rung and rung.name or "The table")
            ui.opponentTitle:SetText(rung and rung.title or "")

            local record = ns.Backroom.Record()
            if record.hands > 0 then
                ui.record:SetText(string.format("%d won / %d lost\nbest hand +%s gc",
                    record.wins, record.losses, U.comma(record.best)))
                ui.standing:SetText(string.format("%d hands at this table - %s", record.played, record.rank))
            else
                ui.record:SetText("no hands played")
                ui.standing:SetText("no standing yet")
            end

            if not unlocked then
                local paid = math.max(0, math.floor(tonumber(db.campaign and db.campaign.paid) or 0))
                ui.roomText:SetText(string.format(
                    "%s\n|cff9c8a5aThe Deed has had %d of 2 payments. The button below takes you there.|r",
                    (ns.Data.Backroom.lines.locked or {})[1] or "The room is locked.", math.min(paid, 2)))
            elseif sitting then
                ui.roomText:SetText(string.format(
                    "%s holds %s of your coin on the felt.",
                    rung and rung.name or "The house", U.comma(sitting.stake or 0)))
            else
                local odds = ns.Backroom.Odds(rung and rung.stake or 0)
                ui.roomText:SetText(string.format(
                    "%s will sit with you for %s gc. A won hand pays %s after the house's cut.",
                    rung and rung.name or "The table", U.comma(odds.stake), U.comma(odds.payout)))
            end

            local spoken = ui.lastLine
            if not spoken or spoken == "" then
                spoken = "|cff9c8a5aAn honest coin and a dishonest room.|r"
            end
            ui.talk:SetText(spoken)

            -- Stake ladder
            for position, button in ipairs(ui.stakeButtons) do
                local entry = rungs[position]
                if entry then
                    local affordable = (tonumber(db.credits) or 0) >= entry.stake
                    local enabled = unlocked and not sitting and entry.allowed and affordable
                    button:SetLabel(U.comma(entry.stake) .. " gc")
                    button:SetTone(position == index and "gold" or "neutral")
                    button:SetState(enabled)
                    button:Show()
                else
                    button:Hide()
                end
            end

            -- The ceiling and its bar. The bar is the remaining range against a
            -- fresh opening, so a shrinking ceiling is something you can see.
            -- The opening belongs to the table, not the room: Gristle and the
            -- Baron deal shorter hands than the dock tables.
            local opening = math.max(2, math.floor(tonumber(sitting and sitting.open)
                or (rung and rung.opening) or ns.Data.Backroom.opening or 100))
            local ceiling = sitting and math.max(2, math.floor(tonumber(sitting.max) or 0)) or opening
            -- The rules only change when the table does; the tab refreshes once a
            -- second, so do not rebuild the same string 60 times a minute.
            if ui.__rulesOpening ~= opening then
                ui.__rulesOpening = opening
                ui.rules:SetText(rulesText(opening, RAKE_PERCENT))
            end
            ui.ceiling:SetText(tostring(ceiling))
            ui.ceilingCaption:SetText(string.format("ROLLING 1-%d", ceiling))
            ui.ceiling:SetTextColor(sitting and T.colors.gold[1] or T.colors.gold[1],
                sitting and T.colors.gold[2] or T.colors.gold[2],
                sitting and T.colors.gold[3] or T.colors.gold[3])
            ui.rangeBar:SetValue(ceiling, opening)
            ui.rangeBar:SetColor(ceiling <= 10 and T.colors.red
                or (ceiling <= 35 and T.colors.gold or T.colors.green))
            ui.rangeCaption:SetText(string.format("ceiling %d of %d", ceiling, opening))

            local pending = ns.Backroom.Pending()
            local odds = ns.Backroom.Odds(sitting and sitting.stake or (rung and rung.stake) or 0)
            if pending > 0 then
                local rideOdds = ns.Backroom.Odds(pending)
                ui.turn:SetText("the pot is on the felt - take it or ride it")
                ui.rollButton:SetLabel(string.format("TAKE %s gc", U.comma(pending)))
                ui.rollButton:SetState(true)
                -- A ride chain multiplies the pot by 1.84 a win; past the cap the
                -- table refuses. Say that on the button instead of letting it
                -- look live and then answer with a chat line.
                local canRide = ns.Backroom.CanRide()
                ui.walkButton:SetLabel(canRide
                    and string.format("RIDE %s gc", U.comma(pending))
                    or string.format("RIDE - too big for the table"))
                ui.walkButton:SetState(canRide or false)
                ui.walkButton:SetTone(canRide and "danger" or "neutral")
                if canRide then
                    ui.odds:SetText(string.format(
                        "Riding pays %s gc if the next hand holds (pot %s less %s house); lose and the felt takes it all.",
                        U.comma(rideOdds.payout), U.comma(rideOdds.gross), U.comma(rideOdds.rake)))
                else
                    ui.odds:SetText(string.format(
                        "The pot is past the %s gc the house will cover. Take it - that is the whole point of getting this far.",
                        U.comma(ns.Backroom.RideCap())))
                    -- Say it once per pot, not once per second.
                    if ui.__capPot ~= pending then
                        ui.__capPot = pending
                        ui.lastLine = ns.Backroom.Line("cap", { name = (rung and rung.name) or "The house" })
                    end
                end
            elseif sitting then
                ui.turn:SetText("the die is yours - throw it")
                ui.rollButton:SetLabel("ROLL")
                ui.rollButton:SetState(true)
                ui.walkButton:SetLabel(ns.Backroom.CanWalk() and "Sit out" or "Forfeit")
                ui.walkButton:SetState(true)
                ui.walkButton:SetTone("neutral")
                ui.odds:SetText(string.format(
                    "On the felt: %s gc. A won hand pays %s gc (pot %s less %s house).",
                    U.comma(odds.stake), U.comma(odds.payout), U.comma(odds.gross), U.comma(odds.rake)))
            else
                ui.turn:SetText(unlocked and "pick a stake, then sit down" or "the curtain is shut")
                ui.rollButton:SetLabel(unlocked and "Sit down" or "See The Deed")
                ui.rollButton:SetState(unlocked and rung ~= nil and rung.allowed
                    and (tonumber(db.credits) or 0) >= (rung and rung.stake or 0))
                if not unlocked then ui.rollButton:SetState(true) end
                ui.walkButton:SetLabel("Sit out")
                ui.walkButton:SetState(false)
                ui.walkButton:SetTone("neutral")
                ui.odds:SetText(string.format(
                    "Stake %s gc - a won hand pays %s gc (pot %s less %s house).",
                    U.comma(odds.stake), U.comma(odds.payout), U.comma(odds.gross), U.comma(odds.rake)))
            end

            -- Last throw of each side, the transcript strip and this session
            local rolls = state.rolls or {}
            local yourRoll, baronRoll = "-", "-"
            local parts = {}
            for _, entry in ipairs(rolls) do
                if entry.who == "you" then yourRoll = tostring(entry.v) else baronRoll = tostring(entry.v) end
                parts[#parts + 1] = string.format("%s |cffd8c88a%d|r",
                    entry.who == "you" and "you" or "them", entry.v or 0)
            end

            local previousYou, previousBaron = ui.yourRoll.__shown, ui.baronRoll.__shown
            ui.yourRoll:SetText(yourRoll)
            ui.baronRoll:SetText(baronRoll)
            ui.yourRoll.__shown, ui.baronRoll.__shown = yourRoll, baronRoll
            local yourColor, baronColor = dieColor(yourRoll), dieColor(baronRoll)
            ui.yourRoll:SetTextColor(yourColor[1], yourColor[2], yourColor[3])
            ui.baronRoll:SetTextColor(baronColor[1], baronColor[2], baronColor[3])
            if ns.Anim and ns.Anim.Pulse then
                if previousYou and previousYou ~= yourRoll then ns.Anim.Pulse(ui.yourRoll, 1.35, 0.22) end
                if previousBaron and previousBaron ~= baronRoll then
                    ns.Anim.Pulse(ui.baronRoll, 1.35, 0.22)
                end
            end
            ui.transcript:SetText(#parts > 0 and table.concat(parts, "   ")
                or "|cff9c8a5aNothing thrown yet.|r")
            local entries = state.log or {}
            if #entries > 0 then
                local parts2 = {}
                for index = 1, #entries do
                    local entry = entries[index]
                    parts2[#parts2 + 1] = string.format("%s%s",
                        entry.won and "|cff7bd66bW " or "|cffff5555L ",
                        U.comma(entry.stake or 0))
                end
                local tail = record.run > 1 and string.format("   |cffffd700%d in a row|r", record.run) or ""
                ui.session:SetText("LAST HANDS   " .. table.concat(parts2, "|cff9c8a5a  ·  |r") .. tail)
            else
                ui.session:SetText("")
            end

            if pending > 0 then
                ui.result:SetText(string.format("|cffffd700%s gc sits on the felt.|r\n|cff9c8a5aTake it, or ride it for a bigger pot.|r",
                    U.comma(pending)))
                ui.result:SetTextColor(T.colors.gold[1], T.colors.gold[2], T.colors.gold[3])
            elseif state.result == "win" then
                ui.result:SetText(string.format("|cff7bd66bYou took the pot: +%s gc|r",
                    U.comma(state.payout or 0)))
                ui.result:SetTextColor(T.colors.green[1], T.colors.green[2], T.colors.green[3])
            elseif state.result == "lose" then
                ui.result:SetText(string.format("|cffff5555The die came up one. -%s gc|r",
                    U.comma(state.lastStake or odds.stake or 0)))
                ui.result:SetTextColor(T.colors.red[1], T.colors.red[2], T.colors.red[3])
            elseif state.result == "walk" then
                ui.result:SetText(string.format("|cff9c8a5aYou stood up with your %s gc.|r",
                    U.comma(state.lastStake or 0)))
                ui.result:SetTextColor(T.colors.muted[1], T.colors.muted[2], T.colors.muted[3])
            else
                ui.result:SetText(sitting and "|cffffd700The die is in your hand.|r"
                    or "|cff9c8a5aThe house never hurries.|r")
                ui.result:SetTextColor(T.colors.gold[1], T.colors.gold[2], T.colors.gold[3])
            end

            -- The room noticing you is worth one line, on the same label the
            -- hand's outcome already uses. It lives until the next action at the
            -- table, because that is when the outcome text is replaced too.
            if ui.rankNote then
                ui.result:SetText(string.format("%s\n|cffffd700The room has you down as %s now.|r",
                    ui.result:GetText() or "", ui.rankNote))
            end
        end

        return ui
    end,
}

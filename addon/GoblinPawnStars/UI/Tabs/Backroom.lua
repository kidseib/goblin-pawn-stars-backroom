--[[ Goblin Pawn Stars -------------------------------------------------------
    UI/Tabs/Backroom.lua
    The back room: a deathroll table on green felt, one throw per click.
--------------------------------------------------------------------------- ]]

local ADDON, ns = ...
local U = ns.Util
local DB = ns.DB
local T = ns.Theme
local W = ns.Widgets

local DICE = "Interface\\Icons\\INV_Misc_Dice_02"
local RULES = "|cff9c8a5aThe ceiling starts at %d. Whoever rolls a 1 loses the hand; any "
    .. "other number becomes the other side's ceiling. The pot is the doubled stake "
    .. "less the house's %d%%, and the stake is on the felt the moment you sit down.|r"

ns.UI.Tabs.backroom = {
    title = "Back Room",
    icon = DICE,
    Create = function(parent)
        local ui = { selected = 1, stakeButtons = {}, lastFilled = 0 }

        -------------------------------------------------------------------
        -- The table's host
        -------------------------------------------------------------------
        local room = W.Panel(parent, "parchment")
        room:SetPoint("TOPLEFT", 0, 0)
        room:SetPoint("TOPRIGHT", 0, 0)
        room:SetHeight(112)

        local seal = W.Icon(room, 40, DICE)
        seal:SetPoint("TOPLEFT", 12, -12)

        local heading = W.Text(room, "THE BACK ROOM", 9, T.colors.goldDim)
        heading:SetPoint("TOPLEFT", 62, -10)

        ui.opponent = W.Text(room, "", 18, T.colors.gold)
        ui.opponent:SetPoint("TOPLEFT", 62, -22)
        ui.opponent:SetPoint("TOPRIGHT", -170, -22)

        ui.opponentTitle = W.Text(room, "", 10, T.colors.muted)
        ui.opponentTitle:SetPoint("TOPLEFT", 62, -44)
        ui.opponentTitle:SetPoint("TOPRIGHT", -170, -44)

        ui.record = W.Text(room, "", 10, T.colors.parchment)
        ui.record:SetPoint("TOPRIGHT", -12, -12)
        ui.record:SetJustifyH("RIGHT")

        ui.roomText = W.Text(room, "", 10, T.colors.parchment)
        ui.roomText:SetPoint("TOPLEFT", 62, -62)
        ui.roomText:SetPoint("TOPRIGHT", -12, -62)
        ui.roomText:SetHeight(40)
        ui.roomText:SetWordWrap(true)
        ui.roomText:SetSpacing(2)

        -------------------------------------------------------------------
        -- The felt
        -------------------------------------------------------------------
        local felt = W.Panel(parent, "panel")
        felt:SetPoint("TOPLEFT", 0, -120)
        felt:SetPoint("TOPRIGHT", 0, -120)
        felt:SetHeight(206)

        local feltLabel = W.Text(felt, "THE FELT", 9, T.colors.goldDim)
        feltLabel:SetPoint("TOPLEFT", 12, -8)

        ui.ceilingCaption = W.Text(felt, "ROLLING 1-100", 9, T.colors.dim)
        ui.ceilingCaption:SetPoint("TOPLEFT", 12, -26)

        ui.ceiling = W.Number(felt, "100", 30, T.colors.gold)
        ui.ceiling:SetPoint("TOPLEFT", 12, -38)

        ui.turn = W.Text(felt, "", 10, T.colors.muted)
        ui.turn:SetPoint("LEFT", 96, -34)

        ui.yourRollCaption = W.Text(felt, "YOU", 9, T.colors.dim)
        ui.yourRollCaption:SetPoint("TOPLEFT", 12, -84)
        ui.yourRoll = W.Number(felt, "-", 26, T.colors.parchment)
        ui.yourRoll:SetPoint("TOPLEFT", 12, -94)

        ui.baronRollCaption = W.Text(felt, "THEM", 9, T.colors.dim)
        ui.baronRollCaption:SetPoint("TOPLEFT", 96, -84)
        ui.baronRoll = W.Number(felt, "-", 26, T.colors.parchment)
        ui.baronRoll:SetPoint("TOPLEFT", 96, -94)

        ui.result = W.Text(felt, "", 11, T.colors.gold)
        ui.result:SetPoint("TOPRIGHT", -12, -84)
        ui.result:SetWidth(210)
        ui.result:SetJustifyH("RIGHT")
        ui.result:SetWordWrap(true)
        ui.result:SetHeight(40)

        -- Stake ladder. One button per rung; a rung the shop is too small for
        -- stays visible but disabled, so the player can see what is coming.
        for index = 1, 4 do
            local button = W.Button(felt, "", 104, 24, function()
                ui.selected = index
                if ns.UI and ns.UI.Refresh then ns.UI.Refresh() end
            end, "neutral")
            button:SetPoint("BOTTOMLEFT", 12 + (index - 1) * 110, 52)
            ui.stakeButtons[index] = button
        end

        ui.rollButton = W.Button(felt, "Sit down", 190, 38, function()
            local live = ns.Backroom.Sitting()
            if live then
                local round = ns.Backroom.Roll()
                if ns.Sound then ns.Sound.Play("dice") end
                if round and round.won ~= nil then
                    local rung = ns.Backroom.Rungs()[round.rung or live.rung or 1]
                    local name = (rung and rung.name) or "the house"
                    local odds = ns.Backroom.Odds(round.stake or 0)
                    local vars = { name = name, pot = U.comma(odds.payout), stake = U.comma(odds.stake) }
                    local line = ns.Backroom.Line(round.won and "win" or "lose", vars)
                    if ns.UI and ns.UI.Toast then
                        ns.UI.Toast(line ~= "" and line
                            or (round.won and "The pot is yours." or "The die found the one."))
                    end
                    if ns.Sound then ns.Sound.Play(round.won and "coin" or "loss") end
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
            if ns.UI and ns.UI.Toast and rung then
                ns.UI.Toast(ns.Backroom.Line("open", { name = rung.name, pot = "" }))
            end
            if ns.UI and ns.UI.Refresh then ns.UI.Refresh() end
        end, "gold")
        ui.rollButton:SetPoint("BOTTOMLEFT", 12, 10)

        ui.walkButton = W.Button(felt, "Sit out", 130, 38, function()
            local ok, why = ns.Backroom.Walk()
            if not ok then
                if ns.UI and ns.UI.Toast then ns.UI.Toast(why or "The dice are already rolling.") end
                return
            end
            local rung = ns.Backroom.Rungs()[ui.selected]
            if ns.Sound then ns.Sound.Play("walk") end
            if ns.UI and ns.UI.Toast then
                ns.UI.Toast(ns.Backroom.Line("walk", { name = (rung and rung.name) or "The house" }))
            end
            if ns.UI and ns.UI.Refresh then ns.UI.Refresh() end
        end, "neutral")
        ui.walkButton:SetPoint("BOTTOMLEFT", 208, 10)

        -------------------------------------------------------------------
        -- The transcript
        -------------------------------------------------------------------
        local log = W.Panel(parent, "panel")
        log:SetPoint("TOPLEFT", 0, -334)
        log:SetPoint("TOPRIGHT", 0, -334)
        log:SetHeight(92)

        local logLabel = W.Text(log, "LAST THROWS", 9, T.colors.goldDim)
        logLabel:SetPoint("TOPLEFT", 12, -8)

        ui.transcript = W.Text(log, "", 11, T.colors.parchment)
        ui.transcript:SetPoint("TOPLEFT", 12, -24)
        ui.transcript:SetPoint("TOPRIGHT", -12, -24)
        ui.transcript:SetWordWrap(true)
        ui.transcript:SetHeight(38)

        ui.rules = W.Text(log, string.format(RULES,
            tonumber(ns.Data.Backroom.opening) or 100,
            math.floor((tonumber(ns.Data.Backroom.rake) or 0) * 100 + 0.5)),
            9, T.colors.dim)
        ui.rules:SetPoint("BOTTOMLEFT", 12, 8)
        ui.rules:SetPoint("BOTTOMRIGHT", -12, 8)
        ui.rules:SetWordWrap(true)
        ui.rules:SetHeight(28)

        -------------------------------------------------------------------
        -- Refresh
        -------------------------------------------------------------------
        local function currentRungIndex()
            local sitting = ns.Backroom.Sitting()
            if sitting then return sitting.rung or 1 end
            return ui.selected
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

            ui.opponent:SetText(rung and rung.name or "The table")
            ui.opponentTitle:SetText(rung and rung.title or "")

            local record = ns.Backroom.Record()
            if record.hands > 0 then
                ui.record:SetText(string.format("%d won / %d lost\nbest hand %s gc",
                    record.wins, record.losses, U.comma(record.best)))
            else
                ui.record:SetText("no hands played")
            end

            if not unlocked then
                ui.roomText:SetText((ns.Data.Backroom.lines.locked or {})[1]
                    .. "\n|cff9c8a5aSettle the second cartel payment and the curtain opens.|r")
            elseif sitting then
                ui.roomText:SetText(string.format(
                    "%s has %s of your coin on the felt. There is no walking away from a thrown die.",
                    rung and rung.name or "The house", U.comma(sitting.stake or 0)))
            else
                local odds = ns.Backroom.Odds(rung and rung.stake or 0)
                ui.roomText:SetText(string.format(
                    "%s will sit with you for %s gc. Win and the pot pays %s after the house's cut.",
                    rung and rung.name or "The table", U.comma(odds.stake), U.comma(odds.payout)))
            end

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

            -- The felt
            local odds = ns.Backroom.Odds(sitting and sitting.stake or (rung and rung.stake) or 0)
            local ceiling = sitting and math.max(2, math.floor(tonumber(sitting.max) or 0))
                or (tonumber(ns.Data.Backroom.opening) or 100)
            ui.ceiling:SetText(tostring(ceiling))
            ui.ceilingCaption:SetText(string.format("ROLLING 1-%d", ceiling))

            if sitting then
                ui.turn:SetText("the die is yours - throw it")
                ui.rollButton:SetLabel("ROLL")
                ui.rollButton:SetState(true)
                ui.walkButton:SetLabel(ns.Backroom.CanWalk() and "Sit out" or "Forfeit")
                ui.walkButton:SetState(true)
            else
                ui.turn:SetText(unlocked and "pick a stake, then sit down" or "the curtain is shut")
                ui.rollButton:SetLabel(unlocked and "Sit down" or "Locked")
                ui.rollButton:SetState(unlocked and rung ~= nil and rung.allowed
                    and (tonumber(db.credits) or 0) >= (rung and rung.stake or 0))
                ui.walkButton:SetLabel("Sit out")
                ui.walkButton:SetState(false)
            end

            -- Last throw of each side and the transcript strip
            local state = db.backroom or {}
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
            if ns.Anim and ns.Anim.Pulse then
                if previousYou and previousYou ~= yourRoll then ns.Anim.Pulse(ui.yourRoll, 1.35, 0.22) end
                if previousBaron and previousBaron ~= baronRoll then ns.Anim.Pulse(ui.baronRoll, 1.35, 0.22) end
            end
            ui.yourRoll:SetTextColor(tonumber(yourRoll) == 1 and T.colors.red[1] or T.colors.parchment[1],
                tonumber(yourRoll) == 1 and T.colors.red[2] or T.colors.parchment[2],
                tonumber(yourRoll) == 1 and T.colors.red[3] or T.colors.parchment[3])
            ui.baronRoll:SetTextColor(tonumber(baronRoll) == 1 and T.colors.red[1] or T.colors.parchment[1],
                tonumber(baronRoll) == 1 and T.colors.red[2] or T.colors.parchment[2],
                tonumber(baronRoll) == 1 and T.colors.red[3] or T.colors.parchment[3])
            ui.transcript:SetText(#parts > 0 and table.concat(parts, "   ")
                or "|cff9c8a5aNothing thrown yet.|r")

            if state.result == "win" then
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
                    or "|cff9c8a5aAn honest coin and a dishonest room.|r")
                ui.result:SetTextColor(T.colors.gold[1], T.colors.gold[2], T.colors.gold[3])
            end
        end

        return ui
    end,
}

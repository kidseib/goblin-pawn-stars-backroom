--[[ Goblin Pawn Stars -------------------------------------------------------
    UI/Tabs/History.lua
    The ledger: sales, purchases, expenses, market events and achievements.
--------------------------------------------------------------------------- ]]

local ADDON, ns = ...
local U = ns.Util
local T = ns.Theme
local W = ns.Widgets

-- A filter that hides everything still has to say what it is hiding. "Nothing
-- in the ledger" under the Sales button reads as a bug; the reason reads as an
-- empty shop.
local EMPTY = {
    all = "Nothing in the ledger yet. Sell something, or buy something shiny.",
    sale = "No sales yet. A sale is logged when a customer actually buys.",
    purchase = "No purchases yet. Stock arrives through the market or the wholesaler.",
    expense = "No expenses yet. Rent, wages and fines have not come due.",
    market = "No market events yet. Prices start moving once the shop has been open a while.",
    achievement = "No achievements yet. The Achievements tab lists what is still out there.",
    backroom = "No back-room hands yet. A hand worth 200 credits or more is written here.",
}

local KIND_LABEL = {
    sale = { one = "sale", many = "sales" },
    purchase = { one = "purchase", many = "purchases" },
    expense = { one = "expense", many = "expenses" },
    market = { one = "market event", many = "market events" },
    achievement = { one = "achievement", many = "achievements" },
    backroom = { one = "back-room hand", many = "back-room hands" },
}
local KIND_ORDER = { "sale", "purchase", "expense", "market", "achievement", "backroom" }

-- One signed-credit renderer for both views, so a day total and an entry amount
-- cannot disagree about what green and red mean.
local function showAmount(region, value, showZero)
    if not region then return end
    if value and value ~= 0 then
        local positive = value > 0
        region:SetText((positive and "+" or "") .. U.comma(value))
        region:SetTextColor(positive and T.colors.green[1] or T.colors.red[1],
            positive and T.colors.green[2] or T.colors.red[2],
            positive and T.colors.green[3] or T.colors.red[3])
    elseif showZero then
        region:SetText("0")
        region:SetTextColor(T.colors.muted[1], T.colors.muted[2], T.colors.muted[3])
    else
        region:SetText("")
    end
end

local function entriesWord(count)
    return count == 1 and "entry" or "entries"
end

local FILTERS = {
    { key = "all", label = "All" },
    { key = "sale", label = "Sales" },
    { key = "purchase", label = "Purchases" },
    { key = "expense", label = "Expenses" },
    { key = "market", label = "Market" },
    { key = "achievement", label = "Achievements" },
    { key = "backroom", label = "Back room" },
}

ns.UI.Tabs.history = {
    title = "History",
    icon = "Interface\\Icons\\INV_Misc_Note_01",
    Create = function(parent)
        local ui = { rows = {}, filter = "all", page = 1, mode = "entry" }

        local filterButtons = {}
        local offset = 0
        for _, filter in ipairs(FILTERS) do
            local button = W.Button(parent, filter.label, 96, 24, function(_, self)
                ui.filter = filter.key
                ui.page = 1
                for key, other in pairs(filterButtons) do
                    other:SetTone(key == filter.key and "gold" or "neutral")
                end
                ui.Refresh()
            end, filter.key == "all" and "gold" or "neutral")
            button:SetPoint("TOPLEFT", offset, 0)
            filterButtons[filter.key] = button
            offset = offset + 102
        end

        ui.filters = filterButtons

        -- The folded days are real data, so they get a real view rather than a
        -- three-line tooltip: one toggle swaps the same rows between the newest
        -- entries and the day totals those entries aged into. The filter row keeps
        -- working in both, because a day bucket remembers what happened in it.
        ui.modeButton = W.Button(parent, "By day", 96, 24, function(_, self)
            ui.mode = (ui.mode == "entry") and "day" or "entry"
            ui.page = 1
            self:SetLabel(ui.mode == "day" and "By entry" or "By day")
            self:SetTone(ui.mode == "day" and "gold" or "neutral")
            ui.Refresh()
        end, "neutral")
        -- Seven filters no longer share a line with the view toggle, so the toggle
        -- takes the row below, beside the lifetime line, rather than squeezing the
        -- filter captions until they clip.
        ui.modeButton:SetPoint("TOPLEFT", 0, -30)
        W.Tip(ui.modeButton, {
            { "Two ways to read the ledger", 0.94, 0.78, 0.33 },
            { "By entry is the newest 250 transactions, one row each.", 0.91, 0.85, 0.69 },
            { "By day is what older entries became: a count, a credit total and what "
                .. "happened, one row per day. The filter buttons narrow both views.", 0.62, 0.58, 0.47 },
        })

        ui.summary = W.Text(parent, "", 10, T.colors.muted)
        ui.summary:SetPoint("TOPRIGHT", 0, -37)
        ui.summary:SetJustifyH("RIGHT")

        -- The tooltip states the retention rule in the same breath as the totals,
        -- and shows the daily totals the detail list cannot: that is the whole
        -- promise the save can keep, so the copy must not imply more.
        W.Tip(ui.summary, function()
            local db = ns.DB.Get()
            local cap = ns.History.Limits()
            local lines = {
                { "Lifetime ledger", 0.94, 0.78, 0.33 },
                { string.format("Earned %s credits from sales and windfalls.",
                    U.comma(db.stats.earned or 0)), 0.91, 0.85, 0.69 },
                { string.format("Spent %s credits on stock and upgrades.",
                    U.comma(db.stats.spent or 0)), 0.91, 0.85, 0.69 },
                { string.format("Expenses %s credits: rent, wages, theft and fines.",
                    U.comma(db.stats.expenses or 0)), 0.91, 0.85, 0.69 },
                { string.format("The newest %d entries are kept in full. Older days survive as "
                    .. "daily totals, not as entries.", cap), 0.62, 0.58, 0.47 },
            }
            for _, day in ipairs(ns.History.Days(3)) do
                lines[#lines + 1] = { string.format("%s · %d entries · %s credits",
                    day.day, day.count, (day.net >= 0 and "+" or "") .. U.comma(day.net)),
                    0.85, 0.82, 0.7 }
            end
            if #lines == 5 then
                lines[#lines + 1] = { "No day totals yet: nothing has been folded out of the list.",
                    0.62, 0.58, 0.47 }
            end
            return lines
        end)

        -- Seven days above the list, drawn from the same DayPage the pager reads,
        -- so the week reads before the scrolling starts and the strip can never
        -- disagree with the page under it. Nothing here is new saved state.
        local strip = W.Create(parent, "Frame")
        strip:SetPoint("TOPLEFT", 0, -56)
        strip:SetPoint("TOPRIGHT", 0, -56)
        strip:SetHeight(20)
        ui.strip = { frame = strip, chips = {} }
        for index = 1, 7 do
            local chip = W.Create(strip, "Frame")
            chip:SetSize(102, 18)
            chip:SetPoint("LEFT", (index - 1) * 106, 0)
            local bg = chip:CreateTexture(nil, "BACKGROUND")
            bg:SetAllPoints()
            T.Fill(bg, 0.12, 0.10, 0.06, 0.55)
            local label = W.Text(chip, "", 9, T.colors.muted)
            label:SetPoint("LEFT", 6, 0)
            label:SetWidth(90)
            -- The week boundary is a texture on the chip, not a new frame or a
            -- column: nothing moves, and a strip with no boundary in it looks
            -- exactly as it did before.
            local mark = chip:CreateTexture(nil, "ARTWORK")
            mark:SetSize(2, 16)
            mark:SetPoint("LEFT", 0, 0)
            T.Fill(mark, 0.94, 0.78, 0.33, 0.85)
            mark:Hide()
            chip.bg = bg
            chip.label = label
            chip.mark = mark
            chip.dayRow = nil
            W.Tip(chip, function()
                local day = chip.dayRow
                if not day then return nil end
                local lines = {
                    { day.day, 0.94, 0.78, 0.33 },
                    { string.format("%d of %d %s aged out of the list",
                        day.count, day.totalCount, entriesWord(day.totalCount)), 0.91, 0.85, 0.69 },
                    { string.format("Net %s%s credits across the whole day",
                        day.net >= 0 and "+" or "", U.comma(day.net)),
                        day.net >= 0 and 0.37 or 0.82, day.net >= 0 and 0.84 or 0.42, 0.31 },
                }
                if day.weekStart then
                    lines[#lines + 1] = { "Starts a new week in the ledger.",
                        0.94, 0.78, 0.33 }
                end
                lines[#lines + 1] = { "Seven newest days with entries; the By day view pages "
                    .. "the rest.", 0.62, 0.58, 0.47 }
                return lines
            end)
            chip:Hide()
            ui.strip.chips[index] = chip
        end

        local list = W.Panel(parent, "panel")
        list:SetPoint("TOPLEFT", 0, -82)
        list:SetPoint("BOTTOMRIGHT", 0, 26)

        local scroll, content = W.Scroll(list)
        scroll:SetPoint("TOPLEFT", 6, -8)
        scroll:SetPoint("BOTTOMRIGHT", -6, 6)
        ui.scroll = scroll

        -- The ledger keeps 250 entries and a page holds sixty. A footer that counts
        -- and pages them is the difference between "the ledger is short" and "there
        -- is more ledger"; the player should never have to guess which they are seeing.
        local footer = W.Create(parent, "Frame")
        footer:SetPoint("BOTTOMLEFT", 0, 2)
        footer:SetPoint("BOTTOMRIGHT", 0, 2)
        footer:SetHeight(24)
        ui.footer = footer

        ui.newer = W.Button(footer, "< Newer", 76, 20, function()
            if ui.page <= 1 then return end
            ui.page = ui.page - 1
            ui.Refresh()
        end, "neutral")
        ui.newer:SetPoint("LEFT", 0, 0)

        ui.older = W.Button(footer, "Older >", 76, 20, function()
            ui.page = ui.page + 1
            ui.Refresh()
        end, "neutral")
        ui.older:SetPoint("RIGHT", 0, 0)

        ui.pageLabel = W.Text(footer, "", 10, T.colors.muted)
        ui.pageLabel:SetPoint("CENTER", 0, 0)
        ui.pageLabel:SetWidth(190)
        ui.pageLabel:SetJustifyH("CENTER")

        -- The ledger has two bounds and a player deserves to see both: 250 entries
        -- of detail, 90 days of folded totals. Saying so is cheaper than letting a
        -- two-year save look like a broken pager.
        ui.retention = W.Text(footer, "", 9, T.colors.dim)
        ui.retention:SetPoint("RIGHT", -8, 0)
        ui.retention:SetWidth(186)
        ui.retention:SetJustifyH("RIGHT")
        W.Tip(ui.retention, function()
            local now = ns.History.Retention()
            return {
                { "What the ledger keeps", 0.94, 0.78, 0.33 },
                { string.format("Newest %d entries stay listed; the rest fold into that day's total.",
                    now.entries), 0.91, 0.85, 0.69 },
                { string.format("%d days of totals are kept, then the oldest day goes.",
                    now.days), 0.91, 0.85, 0.69 },
                { now.oldest and ("Oldest day on the books: " .. now.oldest) or "No day has folded yet.",
                    0.62, 0.58, 0.47 },
            }
        end)
        ui.retention:Hide()

        local pageTip = {
            { "Ledger pages", 0.94, 0.78, 0.33 },
            { "Sixty entries fit a page; Newer and Older walk the rest.", 0.91, 0.85, 0.69 },
            { "Older detail is folded into daily totals when the ledger fills, so no day "
                .. "is forgotten. Hover the lifetime line to see them.", 0.62, 0.58, 0.47 },
        }
        W.Tip(ui.newer, pageTip)
        W.Tip(ui.older, pageTip)

        local ROW_HEIGHT = 38
        local PAGE = 60
        for index = 1, PAGE do
            local row = W.Create(content, "Frame")
            row:SetHeight(ROW_HEIGHT - 4)
            row:SetPoint("TOPLEFT", 0, -(index - 1) * ROW_HEIGHT)
            row:SetPoint("TOPRIGHT", 0, -(index - 1) * ROW_HEIGHT)
            row:Hide()

            local bg = row:CreateTexture(nil, "BACKGROUND")
            bg:SetAllPoints()
            T.Fill(bg, 0.09, 0.075, 0.045, index % 2 == 0 and 0.45 or 0.2)

            local icon = W.Icon(row, 24, "Interface\\Icons\\INV_Misc_Note_01")
            icon:SetPoint("LEFT", 6, 0)

            local when = W.Text(row, "", 9, T.colors.dim)
            when:SetPoint("LEFT", 38, 0)
            when:SetWidth(64)

            local text = W.Text(row, "", 10, T.colors.parchment)
            text:SetPoint("TOPLEFT", 104, -5)
            text:SetPoint("TOPRIGHT", -120, -5)

            local detail = W.Text(row, "", 9, T.colors.muted)
            detail:SetPoint("TOPLEFT", 104, -19)
            detail:SetPoint("TOPRIGHT", -120, -19)

            local amount = W.Number(row, "", 11, T.colors.gold)
            amount:SetPoint("RIGHT", -10, 0)
            amount:SetJustifyH("RIGHT")
            amount:SetWidth(100)

            row.icon = icon
            row.when = when
            row.text = text
            row.detail = detail
            row.amount = amount

            -- The row is a summary of a transaction the player may not remember;
            -- the tooltip is the transaction. In particular it is the only place
            -- the ledger shows the full date rather than just the clock time.
            W.Tip(row, function()
                if row.dayRow then
                    local day = row.dayRow
                    local lines = {
                        { day.day, 0.94, 0.78, 0.33 },
                        { string.format("%d %s aged out of the ledger that day",
                            day.count, entriesWord(day.count)), 0.91, 0.85, 0.69 },
                        { string.format("Net %s%s credits across the whole day",
                            day.net >= 0 and "+" or "", U.comma(day.net)),
                            day.net >= 0 and 0.37 or 0.82, day.net >= 0 and 0.84 or 0.42, 0.31 },
                    }
                    local parts = {}
                    for _, key in ipairs(KIND_ORDER) do
                        local count = tonumber(day[key]) or 0
                        if count > 0 then
                            parts[#parts + 1] = string.format("%d %s", count,
                                count == 1 and KIND_LABEL[key].one or KIND_LABEL[key].many)
                        end
                    end
                    if #parts > 0 then
                        lines[#lines + 1] = { table.concat(parts, " · "), 0.85, 0.82, 0.7 }
                    end
                    lines[#lines + 1] = { "Entries still inside the newest 250 are counted in "
                        .. "the By entry view, not here. Credits are the day's whole net, "
                        .. "not just the filtered kind.", 0.62, 0.58, 0.47 }
                    return lines
                end

                local entry = row.entry
                if not entry then return nil end
                local stamp = "unknown time"
                if entry.at and type(date) == "function" then
                    local ok, formatted = pcall(date, "%Y-%m-%d %H:%M", entry.at)
                    if ok and formatted then stamp = formatted end
                end
                local kind = tostring(entry.kind or "entry")
                kind = kind:sub(1, 1):upper() .. kind:sub(2)
                local lines = {
                    { entry.text or "Transaction", 0.94, 0.78, 0.33 },
                    { string.format("%s · %s", kind, stamp), 0.91, 0.85, 0.69 },
                }
                if entry.detail and entry.detail ~= "" then
                    lines[#lines + 1] = { entry.detail, 0.78, 0.74, 0.63 }
                end
                if entry.amount and entry.amount ~= 0 then
                    local positive = entry.amount > 0
                    lines[#lines + 1] = { string.format("%s%s credits", positive and "+" or "",
                        U.comma(entry.amount)), positive and 0.37 or 0.82, positive and 0.84 or 0.42,
                        positive and 0.31 or 0.31 }
                end
                return lines
            end)

            ui.rows[index] = row
        end

        ui.empty = W.Text(list, "Nothing in the ledger yet. Sell something, or buy something shiny.",
            11, T.colors.dim)
        ui.empty:SetPoint("CENTER", 0, 0)
        ui.empty:SetPoint("LEFT", 30, 0)
        ui.empty:SetPoint("RIGHT", -30, 0)
        ui.empty:SetWordWrap(true)

        function ui.Refresh()
            local byDay = ui.mode == "day"
            local total = byDay and ns.History.DayTotal(ui.filter) or ns.History.Count(ui.filter)
            local pages = math.max(1, math.ceil(total / PAGE))
            if ui.page > pages then ui.page = pages end
            if ui.page < 1 then ui.page = 1 end
            local offset = (ui.page - 1) * PAGE
            local entries = byDay
                and ns.History.DayPage(ui.filter, PAGE, offset)
                or ns.History.List(ui.filter, PAGE, offset)
            local db = ns.DB.Get()
            ui.summary:SetText(string.format("Lifetime: %s earned · %s spent · %s expenses",
                U.comma(db.stats.earned or 0), U.comma(db.stats.spent or 0), U.comma(db.stats.expenses or 0)))

            local shown = 0
            for index, row in ipairs(ui.rows) do
                local entry = entries[index]
                if entry then
                    shown = index
                    row:Show()
                    if byDay then
                        row.entry = nil
                        row.dayRow = entry
                        row.icon:SetIcon(ns.History.KindIcon(ui.filter ~= "all" and ui.filter or nil))
                        row.when:SetText(entry.day)
                        if entry.count < entry.totalCount then
                            row.text:SetText(string.format("%d of %d %s aged out of the list",
                                entry.count, entry.totalCount, entriesWord(entry.count)))
                        else
                            row.text:SetText(string.format("%d %s aged out of the list",
                                entry.count, entriesWord(entry.count)))
                        end
                        local parts = {}
                        for _, key in ipairs(KIND_ORDER) do
                            local count = tonumber(entry[key]) or 0
                            if count > 0 then
                                parts[#parts + 1] = string.format("%d %s", count,
                                    count == 1 and KIND_LABEL[key].one or KIND_LABEL[key].many)
                            end
                        end
                        row.detail:SetText(table.concat(parts, " · "))
                        showAmount(row.amount, entry.net, true)
                    else
                        row.dayRow = nil
                        row.entry = entry
                        row.icon:SetIcon(ns.History.KindIcon(entry.kind))
                        local stamp = "—"
                        if entry.at and type(date) == "function" then
                            stamp = date("%H:%M", entry.at)
                        end
                        row.when:SetText(stamp)
                        row.text:SetText(entry.text or "Transaction")
                        -- Back-room hands wear the same gold the deathroll table
                        -- uses, so a page of mixed rows scans by shape and colour.
                        if entry.kind == "backroom" then
                            row.text:SetTextColor(T.colors.gold[1], T.colors.gold[2], T.colors.gold[3])
                        else
                            row.text:SetTextColor(T.colors.parchment[1], T.colors.parchment[2],
                                T.colors.parchment[3])
                        end
                        row.detail:SetText(entry.detail or entry.kind or "")
                        showAmount(row.amount, entry.amount, false)
                    end
                else
                    row:Hide()
                end
            end

            -- The strip is the first page of days again, seven wide: same data,
            -- same filter, no extra rule to keep in sync.
            if byDay then
                local week = ns.History.WeekStrip(ui.filter)
                for index, chip in ipairs(ui.strip.chips) do
                    local day = week[index]
                    if day then
                        chip.dayRow = day
                        chip:Show()
                        local stamp = tostring(day.day)
                        if #stamp >= 10 then stamp = stamp:sub(6) end
                        chip.label:SetText(stamp .. "  " .. (day.net >= 0 and "+" or "") .. U.comma(day.net))
                        chip.mark:SetShown(day.weekStart and true or false)
                        local positive = day.net >= 0
                        chip.label:SetTextColor(positive and T.colors.green[1] or T.colors.red[1],
                            positive and T.colors.green[2] or T.colors.red[2],
                            positive and T.colors.green[3] or T.colors.red[3])
                        if positive then
                            T.Fill(chip.bg, 0.10, 0.12, 0.08, 0.55)
                        else
                            T.Fill(chip.bg, 0.14, 0.09, 0.08, 0.6)
                        end
                    else
                        chip.dayRow = nil
                        chip:Hide()
                    end
                end
                ui.strip.frame:SetShown(#week > 0)
            else
                ui.strip.frame:Hide()
            end

            ui.empty:SetShown(total == 0)
            if byDay then
                if total == 0 and ui.filter ~= "all" then
                    ui.empty:SetText(string.format(
                        "No folded day held a %s yet. By entry still lists the live ones.",
                        KIND_LABEL[ui.filter] and KIND_LABEL[ui.filter].one or "entry"))
                else
                    local cap = ns.History.Limits()
                    ui.empty:SetText(string.format("Nothing has aged out of the ledger yet: "
                        .. "the newest %d entries are all still in the list.", cap))
                end
            else
                ui.empty:SetText(EMPTY[ui.filter] or EMPTY.all)
            end
            scroll:SetContentHeight(math.max(shown * ROW_HEIGHT + 8, 40))

            if total == 0 then
                ui.pageLabel:SetText(byDay and "No days" or "No entries")
            elseif byDay then
                ui.pageLabel:SetText(string.format("%d-%d of %d days",
                    offset + 1, offset + shown, total))
            else
                ui.pageLabel:SetText(string.format("%d-%d of %d",
                    offset + 1, offset + shown, total))
            end
            ui.newer:SetState(ui.page > 1)
            ui.older:SetState(ui.page < pages)

            if byDay then
                local now = ns.History.Retention()
                ui.retention:SetText(string.format("Kept: %d listed, %d of %d days folded",
                    now.listed, now.foldedDays, now.days))
                ui.retention:Show()
            else
                ui.retention:Hide()
            end
        end

        return ui
    end,
}

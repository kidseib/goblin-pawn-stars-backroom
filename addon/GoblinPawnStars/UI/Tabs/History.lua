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
}

local FILTERS = {
    { key = "all", label = "All" },
    { key = "sale", label = "Sales" },
    { key = "purchase", label = "Purchases" },
    { key = "expense", label = "Expenses" },
    { key = "market", label = "Market" },
    { key = "achievement", label = "Achievements" },
}

ns.UI.Tabs.history = {
    title = "History",
    icon = "Interface\\Icons\\INV_Misc_Note_01",
    Create = function(parent)
        local ui = { rows = {}, filter = "all", page = 1 }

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

        ui.summary = W.Text(parent, "", 10, T.colors.muted)
        ui.summary:SetPoint("TOPRIGHT", 0, -7)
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

        local list = W.Panel(parent, "panel")
        list:SetPoint("TOPLEFT", 0, -32)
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
            local total = ns.History.Count(ui.filter)
            local pages = math.max(1, math.ceil(total / PAGE))
            if ui.page > pages then ui.page = pages end
            if ui.page < 1 then ui.page = 1 end
            local offset = (ui.page - 1) * PAGE
            local entries = ns.History.List(ui.filter, PAGE, offset)
            local db = ns.DB.Get()
            ui.summary:SetText(string.format("Lifetime: %s earned · %s spent · %s expenses",
                U.comma(db.stats.earned or 0), U.comma(db.stats.spent or 0), U.comma(db.stats.expenses or 0)))

            local shown = 0
            for index, row in ipairs(ui.rows) do
                local entry = entries[index]
                if entry then
                    shown = index
                    row.entry = entry
                    row:Show()
                    row.icon:SetIcon(entry.icon or "Interface\\Icons\\INV_Misc_Note_01")
                    local stamp = "—"
                    if entry.at and type(date) == "function" then
                        stamp = date("%H:%M", entry.at)
                    end
                    row.when:SetText(stamp)
                    row.text:SetText(entry.text or "Transaction")
                    row.detail:SetText(entry.detail or entry.kind or "")

                    if entry.amount and entry.amount ~= 0 then
                        local positive = entry.amount > 0
                        row.amount:SetText((positive and "+" or "") .. U.comma(entry.amount))
                        row.amount:SetTextColor(positive and T.colors.green[1] or T.colors.red[1],
                            positive and T.colors.green[2] or T.colors.red[2],
                            positive and T.colors.green[3] or T.colors.red[3])
                    else
                        row.amount:SetText("")
                    end
                else
                    row:Hide()
                end
            end

            ui.empty:SetShown(total == 0)
            ui.empty:SetText(EMPTY[ui.filter] or EMPTY.all)
            scroll:SetContentHeight(math.max(shown * ROW_HEIGHT + 8, 40))

            if total == 0 then
                ui.pageLabel:SetText("No entries")
            else
                ui.pageLabel:SetText(string.format("%d-%d of %d",
                    offset + 1, offset + shown, total))
            end
            ui.newer:SetState(ui.page > 1)
            ui.older:SetState(ui.page < pages)
        end

        return ui
    end,
}

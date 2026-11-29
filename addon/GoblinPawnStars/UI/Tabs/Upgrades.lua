--[[ Goblin Pawn Stars -------------------------------------------------------
    UI/Tabs/Upgrades.lua
    Shop tiers and the permanent upgrades that make the business run better.
--------------------------------------------------------------------------- ]]

local ADDON, ns = ...
local U = ns.Util
local T = ns.Theme
local W = ns.Widgets

ns.UI.Tabs.upgrades = {
    title = "Upgrades",
    icon = "Interface\\Icons\\INV_Misc_Bag_14",
    Create = function(parent)
        local ui = { rows = {} }

        local tierPanel = W.Panel(parent, "parchment")
        tierPanel:SetPoint("TOPLEFT", 0, 0)
        tierPanel:SetPoint("TOPRIGHT", 0, 0)
        tierPanel:SetHeight(104)

        local tierIcon = W.Icon(tierPanel, 54, T.tierIcons[1])
        tierIcon:SetPoint("LEFT", 14, 0)

        ui.tierName = W.Text(tierPanel, "", 18, T.colors.gold)
        ui.tierName:SetPoint("TOPLEFT", 82, -12)
        ui.tierName:SetPoint("TOPRIGHT", -230, -12)

        ui.tierBlurb = W.Text(tierPanel, "", 10, T.colors.muted)
        ui.tierBlurb:SetPoint("TOPLEFT", 82, -36)
        ui.tierBlurb:SetPoint("TOPRIGHT", -230, -36)
        ui.tierBlurb:SetWordWrap(true)

        ui.tierStats = W.Text(tierPanel, "", 10, T.colors.text)
        ui.tierStats:SetPoint("BOTTOMLEFT", 82, 12)
        ui.tierStats:SetPoint("BOTTOMRIGHT", -16, 12)

        ui.tierButton = W.Button(tierPanel, "Upgrade Shop", 200, 34, function()
            local ok, result = ns.Shop.UpgradeTier()
            if not ok then
                ns.UI.Toast(result)
                return
            end
            ns.UI.Toast("Welcome to " .. result.name .. "!")
            ns.UI.Refresh()
        end, "primary")
        ui.tierButton:SetPoint("TOPRIGHT", -14, -18)

        ui.tierButtonNote = W.Text(tierPanel, "", 9, T.colors.muted)
        ui.tierButtonNote:SetPoint("TOPRIGHT", -14, -58)
        ui.tierButtonNote:SetWidth(190)
        ui.tierButtonNote:SetJustifyH("RIGHT")

        -- The tier card states five numbers and never says what they mean. The
        -- icon answers "what does this tier give me", the stats line answers
        -- "what is each of those numbers", and the button answers "what does the
        -- next one cost and what do I get for it" — including when it is dark.
        W.Tip(tierIcon, function()
            local db = ns.DB.Get()
            local tier = ns.Shop.TierInfo()
            return {
                { tier.name, 0.94, 0.78, 0.33 },
                { string.format("Tier %d of %d", db.tier or 1, #ns.Data.Tiers), 0.91, 0.85, 0.69 },
                { tier.blurb or "", 0.78, 0.74, 0.63 },
                { string.format("%s gc to reach this tier", U.comma(tier.cost or 0)), 0.62, 0.58, 0.47 },
            }
        end)

        W.Tip(ui.tierStats, function()
            local tier = ns.Shop.TierInfo()
            return {
                { "What the numbers mean", 0.94, 0.78, 0.33 },
                { string.format("Storage %d — shelf space for the pieces you own. Full shelves turn buyers away.",
                    ns.Inventory.Capacity()), 0.91, 0.85, 0.69 },
                { string.format("Customer every %ds — how often someone walks in. The Painted Shop Sign shortens it.",
                    ns.Shop.ArrivalInterval()), 0.91, 0.85, 0.69 },
                { string.format("Budget %s gc — the most a customer at this tier will consider spending.",
                    U.comma(tier.budget)), 0.91, 0.85, 0.69 },
                { string.format("Appraisal %d%% — how often you see an item's true worth. Below 100%% there is guessing involved.",
                    ns.Shop.Appraisal()), 0.91, 0.85, 0.69 },
                { string.format("Employees %d — hired hands who mind the counter while you are away.",
                    tier.employees or 0), 0.91, 0.85, 0.69 },
            }
        end)

        W.Tip(ui.tierButton, function()
            local db = ns.DB.Get()
            local nextTier = ns.Shop.NextTier()
            if not nextTier then
                return {
                    { "Top tier", 0.94, 0.78, 0.33 },
                    { "There is nothing left to buy above you. The council sends its grudging respect.",
                        0.78, 0.74, 0.63 },
                }
            end
            local rows = {
                { nextTier.name, 0.94, 0.78, 0.33 },
                { string.format("Costs %s gc · you have %s gc", U.comma(nextTier.cost),
                    U.comma(math.floor(db.credits or 0))), 0.91, 0.85, 0.69 },
                { nextTier.blurb or "", 0.78, 0.74, 0.63 },
                { string.format("Unlocks %d storage, %d staff slot%s, %s gc budgets and %d%% appraisal.",
                    nextTier.storage, nextTier.employees or 0, (nextTier.employees or 0) == 1 and "" or "s",
                    U.comma(nextTier.budget), nextTier.appraisal), 0.85, 0.82, 0.7 },
                { string.format("Wealthier customers: rare finds rise from %d%% to %d%%.",
                    math.floor((ns.Shop.TierInfo().rareChance or 0) * 100 + 0.5),
                    math.floor((nextTier.rareChance or 0) * 100 + 0.5)), 0.85, 0.82, 0.7 },
            }
            if (db.credits or 0) < nextTier.cost then
                rows[#rows + 1] = { string.format("You are %s gc short.",
                    U.comma(math.ceil(nextTier.cost - (db.credits or 0)))), 0.82, 0.42, 0.31 }
            end
            return rows
        end)

        local list = W.Panel(parent, "panel")
        list:SetPoint("TOPLEFT", 0, -112)
        list:SetPoint("BOTTOMRIGHT", 0, 0)

        local scroll, content = W.Scroll(list)
        scroll:SetPoint("TOPLEFT", 6, -8)
        scroll:SetPoint("BOTTOMRIGHT", -6, 6)
        ui.scroll = scroll

        local ROW_HEIGHT = 66
        for index, def in ipairs(ns.Data.Upgrades) do
            local row = W.Create(content, "Frame")
            row:SetHeight(ROW_HEIGHT - 6)
            row:SetPoint("TOPLEFT", 0, -(index - 1) * ROW_HEIGHT)
            row:SetPoint("TOPRIGHT", 0, -(index - 1) * ROW_HEIGHT)

            local bg = row:CreateTexture(nil, "BACKGROUND")
            bg:SetAllPoints()
            T.Fill(bg, 0.09, 0.075, 0.045, index % 2 == 0 and 0.5 or 0.25)

            local icon = W.Icon(row, 34, def.icon)
            icon:SetPoint("LEFT", 8, 0)

            local name = W.Text(row, def.name, 12, T.colors.parchment)
            name:SetPoint("TOPLEFT", 52, -8)
            name:SetPoint("TOPRIGHT", -150, -8)

            local level = W.Text(row, "", 9, T.colors.goldDim)
            level:SetPoint("TOPLEFT", 52, -25)

            local fx = W.Text(row, def.fxText or "", 9, T.colors.green)
            fx:SetPoint("TOPLEFT", 180, -25)

            local desc = W.Text(row, def.description or "", 9, T.colors.muted)
            desc:SetPoint("TOPLEFT", 52, -38)
            desc:SetPoint("TOPRIGHT", -150, -38)

            local buy = W.Button(row, "Buy", 120, 26, function()
                local ok, result = ns.Shop.BuyUpgrade(def.key)
                if not ok then
                    ns.UI.Toast(result)
                    return
                end
                ns.UI.Toast(def.name .. " improved.")
                ns.UI.Refresh()
            end, "gold")
            buy:SetPoint("RIGHT", -10, 0)

            -- One builder for the row and its button, so a dark button always has
            -- its reason in the same place a lit one states its price.
            local function upgradeTip()
                local db = ns.DB.Get()
                local owned = db.upgrades[def.key] or 0
                local maxLevel = def.maxLevel or 1
                local rows = {
                    { def.name, 0.94, 0.78, 0.33 },
                    { string.format("Level %d of %d · each level adds %s", owned, maxLevel,
                        def.fxText or "nothing stated"), 0.91, 0.85, 0.69 },
                    { def.description or "", 0.78, 0.74, 0.63 },
                }
                if owned >= maxLevel then
                    rows[#rows + 1] = { "Fully upgraded.", 0.37, 0.84, 0.31 }
                    return rows
                end
                rows[#rows + 1] = { string.format("Next level: %s gc (you have %s)",
                    U.comma(ns.Data.UpgradeCost(def, owned)), U.comma(math.floor(db.credits or 0))),
                    0.91, 0.85, 0.69 }
                local minTier = def.minTier or 1
                if (db.tier or 1) < minTier then
                    rows[#rows + 1] = { string.format("Locked until %s.", ns.Data.Tier(minTier).name),
                        0.82, 0.42, 0.31 }
                end
                return rows
            end
            W.Tip(row, upgradeTip)
            W.Tip(buy, upgradeTip)

            row.icon = icon
            row.name = name
            row.level = level
            row.fx = fx
            row.desc = desc
            row.buy = buy
            row.def = def
            ui.rows[index] = row
        end

        function ui.Refresh()
            local db = ns.DB.Get()
            local tier = ns.Shop.TierInfo()
            local nextTier = ns.Shop.NextTier()

            tierIcon:SetIcon(T.tierIcons[db.tier] or T.tierIcons[1])
            ui.tierName:SetText(tier.name)
            ui.tierBlurb:SetText(tier.blurb or "")
            ui.tierStats:SetText(string.format(
                "Storage %d  ·  New customer every %ds  ·  Budget %s gc  ·  Appraisal %d%%  ·  Employees %d",
                ns.Inventory.Capacity(), ns.Shop.ArrivalInterval(), U.comma(tier.budget),
                ns.Shop.Appraisal(), tier.employees or 0))

            if nextTier then
                if db.credits >= nextTier.cost then
                    ui.tierButton:SetLabel("Upgrade — " .. U.comma(nextTier.cost) .. " gc")
                    ui.tierButton:SetState(true)
                    ui.tierButtonNote:SetText("Unlocks: " .. tostring(nextTier.storage) .. " storage, " ..
                        tostring(nextTier.employees) .. " staff slots, wealthier customers")
                else
                    ui.tierButton:SetLabel(U.comma(nextTier.cost) .. " gc needed")
                    ui.tierButton:SetState(false)
                    ui.tierButtonNote:SetText("Keep trading, or sell a few rare pieces.")
                end
            else
                ui.tierButton:SetLabel("Top tier reached")
                ui.tierButton:SetState(false)
                ui.tierButtonNote:SetText("The council sends its grudging respect.")
            end

            for _, row in ipairs(ui.rows) do
                local def = row.def
                local level = db.upgrades[def.key] or 0
                local unlocked = ns.Data.UpgradeUnlocked(def, db.tier)
                local cost = ns.Data.UpgradeCost(def, level)
                row.level:SetText(string.format("Level %d / %d", level, def.maxLevel or 1))

                if not unlocked then
                    row.buy:SetLabel("Requires tier " .. tostring(def.minTier))
                    row.buy:SetState(false)
                    row.name:SetTextColor(0.55, 0.5, 0.4)
                elseif level >= (def.maxLevel or 1) then
                    row.buy:SetLabel("Maxed")
                    row.buy:SetState(false)
                    row.name:SetTextColor(T.colors.parchment[1], T.colors.parchment[2], T.colors.parchment[3])
                else
                    row.buy:SetLabel(U.comma(cost) .. " gc")
                    row.buy:SetState(db.credits >= cost)
                    row.name:SetTextColor(T.colors.parchment[1], T.colors.parchment[2], T.colors.parchment[3])
                end
            end

            scroll:SetContentHeight(#ns.Data.Upgrades * 66 + 8)
        end

        return ui
    end,
}

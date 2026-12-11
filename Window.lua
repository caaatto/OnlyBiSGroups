local addonName, G = ...
local HB = OnlyBiS
local L = G.L

local GetItemInfo = C_Item and C_Item.GetItemInfo or GetItemInfo
local GetItemIcon = C_Item and C_Item.GetItemIconByID or GetItemIcon

local Window = {}
G.Window = Window

local WIDTH, HEIGHT, LEFT = 860, 560, 220
local PANE = WIDTH - LEFT - 56
local ROW = 20
local ICON = "Interface\\Icons\\INV_Misc_GroupLooking"
local LIST_ICON = "Interface\\Icons\\INV_10_Specialization_ProfessionBook_Tailoring_Color2"
local UNKNOWN_ICON = "Interface\\Icons\\INV_Misc_QuestionMark"
local PLUS, MINUS = "Interface\\Buttons\\UI-PlusButton-Up", "Interface\\Buttons\\UI-MinusButton-Up"
local TAB_TOP, TAB_STEP = 28, 46
local ROLE_LETTER = { TANK = "|cff6699ffT|r", HEAL = "|cff66ff66H|r", DPS = "|cffff6666D|r" }
local ROLE_ATLAS = { TANK = "roleicon-tiny-tank", HEAL = "roleicon-tiny-healer", DPS = "roleicon-tiny-dps" }
local RANK_HEX = { "ff8000", "a335ee", "0070dd", "9d9d9d" }
local BG_TITLE = { 1, 0.82, 0, 0.14 }
local BG_SECTION = { 1, 1, 1, 0.07 }
local BG_CONTESTED = { 1, 0.15, 0.15, 0.13 }
local VIEWS = { "groups", "dungeons", "group", "team" }
local VIEW_LABEL = { groups = "Groups", dungeons = "Dungeons", group = "My group", team = "Team" }
local READY, WAITING, NOT_READY = "Interface\\RaidFrame\\ReadyCheck-Ready", "Interface\\RaidFrame\\ReadyCheck-Waiting", "Interface\\RaidFrame\\ReadyCheck-NotReady"
local frame, showShared, view
local open, roleMarkup, rowPool = {}, {}, {}

local function sideTab(parent, index, icon, text, checked, onClick)
    local ok, b = pcall(CreateFrame, "Button", nil, parent, "LargeSideTabButtonTemplate")
    if not ok or not b then
        b = CreateFrame("Button", nil, parent)
        b:SetSize(40, 40)
        b.Icon = b:CreateTexture(nil, "ARTWORK")
        b.Icon:SetAllPoints()
        b:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetText(text)
            GameTooltip:Show()
        end)
        b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    end
    b:SetPoint("TOPLEFT", parent, "TOPRIGHT", 0, -TAB_TOP - (index - 1) * TAB_STEP)
    b.tooltipText = text
    if b.SetFillToInterior then b:SetFillToInterior(true, 50) end
    if b.Icon then
        b.Icon:SetTexture(icon)
        b.Icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    end
    if b.SetChecked then b:SetChecked(checked) end
    b:SetScript("OnClick", function(self)
        if self.SetChecked then self:SetChecked(checked) end
        if onClick then onClick() end
    end)
    return b
end

local function moveTo(target, source)
    local left, top = source:GetLeft(), source:GetTop()
    if not left or not top then return end
    target:ClearAllPoints()
    target:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", left, top)
end

local function button(parent, label, onClick)
    local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    b:SetText(label)
    b:SetHeight(22)
    local fs = b:GetFontString()
    b:SetWidth(math.max(70, (fs and fs:GetStringWidth() or 50) + 24))
    b:SetScript("OnClick", onClick)
    return b
end

local function mark(b, on)
    if on then b:LockHighlight() else b:UnlockHighlight() end
    local fs = b:GetFontString()
    if fs then fs:SetTextColor(1, on and 1 or 0.82, on and 1 or 0) end
end

local function fit(b, label)
    b:SetText(label)
    local fs = b:GetFontString()
    b:SetWidth(math.max(70, (fs and fs:GetStringWidth() or 50) + 24))
end

local function scrollArea(parent, width)
    local scroll = CreateFrame("ScrollFrame", nil, parent, "ScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 6, -6)
    scroll:SetPoint("BOTTOMRIGHT", -28, 6)
    local content = CreateFrame("Frame", nil, scroll)
    content:SetSize(width, 10)
    scroll:SetScrollChild(content)
    return content
end

local function scrollText(parent, width)
    local content = scrollArea(parent, width)
    local fs = content:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    fs:SetPoint("TOPLEFT", 2, -2)
    fs:SetWidth(width - 4)
    fs:SetJustifyH("LEFT")
    fs:SetJustifyV("TOP")
    fs:SetSpacing(3)
    content.text = fs
    return content
end

local function setText(content, lines)
    content.text:SetText(table.concat(lines, "\n"))
    content:SetHeight(math.max(10, (content.text:GetStringHeight() or 10) + 4))
end

local function roleIcon(role)
    local markup = roleMarkup[role]
    if markup then return markup end
    local atlas = ROLE_ATLAS[role]
    if atlas and CreateAtlasMarkup and C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo(atlas) then
        markup = CreateAtlasMarkup(atlas, 14, 14)
    else
        markup = ROLE_LETTER[role] or "?"
    end
    roleMarkup[role] = markup
    return markup
end

local function classColor(p)
    local c = RAID_CLASS_COLORS and RAID_CLASS_COLORS[p.class or ""]
    if c and c.colorStr then return "|c" .. c.colorStr end
    return "|cffffffff"
end

local function firstName(name)
    return name and name:match("^(%S+)") or name
end

local function playerName(p)
    local name = classColor(p) .. p.name .. "|r"
    if p.me then name = name .. " |cff808080(" .. L["you"] .. ")|r" end
    return name
end

local function shortName(p)
    return classColor(p) .. firstName(p.name) .. "|r"
end

local function place(name)
    return HB.L and HB.L[name] or name
end

local function itemText(id, rank)
    local name, link = GetItemInfo(id)
    link = HB.Plain(link)
    if not link then
        if C_Item and C_Item.RequestLoadItemDataByID then C_Item.RequestLoadItemDataByID(id) end
        Window.waiting = true
        link = "|cffffffff[" .. (HB.Plain(name) or ("item:" .. id)) .. "]|r"
    end
    local label = HB.RANK_NAMES and HB.RANK_NAMES[rank]
    if not label then return link end
    return link .. "  |cff" .. (RANK_HEX[rank] or RANK_HEX[4]) .. (HB.L and HB.L[label] or label) .. "|r"
end

local function filtered(players)
    if not (G.db and G.db.bisOnly) then return players end
    local out = {}
    for i, p in ipairs(players) do
        local copy, items = {}, {}
        local flagged = false
        for k, v in pairs(p) do copy[k] = v end
        for _, it in ipairs(p.items or {}) do
            if it.top then flagged = true end
        end
        for _, it in ipairs(p.items or {}) do
            if it.top or (not flagged and it.rank == 1) then items[#items + 1] = it end
        end
        copy.items = items
        out[i] = copy
    end
    return out
end

local function isOpen(key, default)
    if open[key] ~= nil then return open[key] end
    return default
end

local function add(rows, row)
    rows[#rows + 1] = row
    return row
end

local function hint(rows, text)
    add(rows, { kind = "text", left = text, wrap = true, indent = 2 })
end

local function lineup(rows, members, indent)
    local names = {}
    for i, p in ipairs(members) do names[i] = roleIcon(p.slot == "FLEX" and "DPS" or p.slot or p.role) .. " " .. playerName(p) end
    add(rows, { kind = "lineup", left = table.concat(names, "   "), wrap = true, indent = indent or 4 })
end

local function itemRow(rows, item, indent)
    local who = {}
    for i = 1, math.min(4, #item.players) do who[i] = shortName(item.players[i].player) end
    if #item.players > 4 then who[#who + 1] = "+" .. (#item.players - 4) end
    add(rows, {
        kind = "item", item = item.id, indent = indent, icon = GetItemIcon and GetItemIcon(item.id) or UNKNOWN_ICON, crop = true,
        left = itemText(item.id, item.rank), right = table.concat(who, ", "), rightWidth = 190,
        bg = #item.players > 1 and BG_CONTESTED or nil,
    })
end

local function bossRows(rows, d, indent)
    for _, boss in ipairs(d.bosses) do
        add(rows, { kind = "boss", left = "|cffd0d0d0" .. place(boss.name) .. "|r", font = "GameFontNormalSmall", indent = indent, height = 18 })
        for _, item in ipairs(boss.items) do itemRow(rows, item, indent + 8) end
    end
end

local function section(rows, d, key, default, indent)
    local shown = isOpen(key, default)
    local right = L["%d players"]:format(d.players) .. ", " .. L["%d items"]:format(d.items)
    if d.contested > 0 then right = right .. "  |cffff5050" .. L["%d contested"]:format(d.contested) .. "|r" end
    add(rows, {
        kind = "section", key = key, shown = shown, indent = indent or 0, icon = shown and MINUS or PLUS,
        left = place(d.name), right = right, rightWidth = 230, font = "GameFontNormal", bg = BG_SECTION, height = 22,
    })
    return shown
end

local function groupRows(rows, index, group, title)
    add(rows, { kind = "title", left = title or L["Group %d"]:format(index), right = L["%d players"]:format(#group.members), rightWidth = 120, font = "GameFontNormalLarge", bg = BG_TITLE, height = 26 })
    lineup(rows, group.members)
    local notes = {}
    if group.missing then
        if group.missing.TANK then notes[#notes + 1] = L["No tank"] end
        if group.missing.HEAL then notes[#notes + 1] = L["No healer"] end
        if group.missing.DPS > 0 then notes[#notes + 1] = L["%d free damage spots"]:format(group.missing.DPS) end
    end
    for _, p in ipairs(group.members) do
        if p.flex then notes[#notes + 1] = p.name .. " " .. L["plays outside the usual role"] end
    end
    for _, name in ipairs(group.unknown or {}) do notes[#notes + 1] = L["%s is not in your pool"]:format(name) end
    if #notes > 0 then add(rows, { kind = "note", left = "|cffff9900" .. table.concat(notes, ", ") .. "|r", wrap = true, indent = 4 }) end
    if #group.conflicts == 0 then
        add(rows, { kind = "note", left = "|cff40ff40" .. L["No shared loot wishes"] .. "|r", indent = 4 })
    else
        local minor, listed = 0, false
        for _, item in ipairs(group.conflicts) do
            if item.rank <= 2 then
                if not listed then
                    add(rows, { kind = "boss", left = "|cffff5050" .. L["Wanted by more than one"] .. "|r", font = "GameFontNormalSmall", indent = 4, height = 18 })
                    listed = true
                end
                itemRow(rows, item, 12)
            else
                minor = minor + 1
            end
        end
        if minor > 0 then add(rows, { kind = "note", left = "|cffff9900" .. L["%d more shared wishes of lower rank"]:format(minor) .. "|r", indent = 4 }) end
    end
    for i = 1, math.min(8, #group.dungeons) do
        local d = group.dungeons[i]
        if section(rows, d, "g" .. index .. d.name, false, 4) then bossRows(rows, d, 26) end
    end
    add(rows, { kind = "space", height = 10 })
end

local function planRows(plan)
    local rows = {}
    if plan.players < 2 then
        hint(rows, L["Join the guild pool or invite players by whisper."])
        return rows
    end
    for i, group in ipairs(plan.groups) do groupRows(rows, i, group) end
    if #plan.bench > 0 then
        add(rows, { kind = "title", left = L["Without a group"], font = "GameFontNormalLarge", bg = BG_TITLE, height = 26 })
        lineup(rows, plan.bench)
    end
    if #rows == 0 then hint(rows, L["Nobody in the pool needs a dungeon drop."]) end
    return rows
end

local function sharedMembers(players, group)
    local me = players[1]
    local byName, found, unknown = {}, {}, {}
    for _, p in ipairs(players) do byName[p.name] = p end
    for _, m in ipairs(group.members) do
        local p = byName[m.name] or (firstName(m.name) == me.name and me) or nil
        if p then found[#found + 1] = p else unknown[#unknown + 1] = m.name end
    end
    return found, unknown
end

local function sharedRows(players, shared)
    local rows = {}
    add(rows, { kind = "note", left = "|cff808080" .. L["Plan from %s"]:format(shared.from) .. "|r", indent = 2 })
    for i, group in ipairs(shared.groups) do
        local found, unknown = sharedMembers(players, group)
        local plan = G.Plan.Group(found)
        local conflicts = {}
        for _, d in ipairs(plan.dungeons) do
            for _, boss in ipairs(d.bosses) do
                for _, item in ipairs(boss.items) do
                    if #item.players > 1 then conflicts[#conflicts + 1] = item end
                end
            end
        end
        table.sort(conflicts, function(a, b)
            if a.rank ~= b.rank then return a.rank < b.rank end
            return a.id < b.id
        end)
        groupRows(rows, i, { members = plan.members, dungeons = plan.dungeons, conflicts = conflicts, unknown = unknown })
    end
    return rows
end

local function dungeonRows(plan)
    local rows = {}
    if plan.players < 2 then
        hint(rows, L["Join the guild pool or invite players by whisper."])
        return rows
    end
    if #plan.dungeons == 0 then
        hint(rows, L["No dungeon is needed by more than one player."])
        return rows
    end
    for i = 1, math.min(15, #plan.dungeons) do
        local d = plan.dungeons[i]
        if section(rows, d, "d" .. d.name, i == 1) then
            lineup(rows, d.lineup, 24)
            local notes = {}
            if d.missing.TANK then notes[#notes + 1] = L["Any tank"] end
            if d.missing.HEAL then notes[#notes + 1] = L["Any healer"] end
            if d.missing.DPS > 0 then notes[#notes + 1] = L["%d free damage spots"]:format(d.missing.DPS) end
            if #notes > 0 then add(rows, { kind = "note", left = "|cff808080" .. table.concat(notes, ", ") .. "|r", indent = 24 }) end
            bossRows(rows, d, 24)
            if #d.others > 0 then
                local names = {}
                for j, p in ipairs(d.others) do names[j] = playerName(p) end
                add(rows, { kind = "note", left = "|cff808080" .. L["Also need something here:"] .. "|r " .. table.concat(names, ", "), wrap = true, indent = 24 })
            end
            add(rows, { kind = "space", height = 8 })
        end
    end
    return rows
end

local function partyMembers(players)
    if not (IsInGroup and IsInGroup()) or (IsInRaid and IsInRaid()) then return end
    local names, found = {}, { players[1] }
    for i = 1, 4 do
        local name = HB.Plain(UnitName("party" .. i))
        if name then names[firstName(name)] = true end
    end
    for i = 2, #players do
        if names[firstName(players[i].name)] then found[#found + 1] = players[i] end
    end
    if #found > 1 then return found end
end

local function plannedMembers(players, shared)
    if shared then
        for _, group in ipairs(shared.groups) do
            local found = sharedMembers(players, group)
            for _, p in ipairs(found) do
                if p.me then return found end
            end
        end
    end
    for _, group in ipairs(G.Plan.Build(players).groups) do
        for _, p in ipairs(group.members) do
            if p.me then
                local keys, found = {}, {}
                for _, m in ipairs(group.members) do keys[m.key] = true end
                for _, q in ipairs(players) do
                    if keys[q.key] then found[#found + 1] = q end
                end
                return found
            end
        end
    end
end

local function myRows(players, shared)
    local rows = {}
    if #players < 2 then
        hint(rows, L["Join the guild pool or invite players by whisper."])
        return rows
    end
    local members = partyMembers(players)
    local source = L["Your current party"]
    if not members then
        members = plannedMembers(players, shared)
        source = shared and L["Plan from %s"]:format(shared.from) or L["Your own plan"]
    end
    if not members or #members < 2 then
        hint(rows, L["You are not in a group yet."])
        return rows
    end
    local plan = G.Plan.Group(members)
    add(rows, { kind = "title", left = L["My group"], right = "|cff808080" .. source .. "|r", rightWidth = 220, font = "GameFontNormalLarge", bg = BG_TITLE, height = 26 })
    lineup(rows, plan.members)
    if #plan.dungeons == 0 then
        hint(rows, L["Nobody in the pool needs a dungeon drop."])
        return rows
    end
    for i, d in ipairs(plan.dungeons) do
        if section(rows, d, "m" .. d.name, i <= 3) then
            bossRows(rows, d, 22)
            add(rows, { kind = "space", height = 8 })
        end
    end
    return rows
end

local function teamRows()
    local rows = {}
    local list = filtered(G:TeamList())
    local online, playing = 0, {}
    for _, p in ipairs(list) do
        if p.live then online = online + 1 end
        if p.plays then playing[#playing + 1] = p end
    end
    add(rows, { kind = "title", left = L["Team"], right = L["%d members, %d online"]:format(#list, online), rightWidth = 220, font = "GameFontNormalLarge", bg = BG_TITLE, height = 26 })
    if #list < 2 then
        hint(rows, L["Your team is empty."])
    end
    for _, p in ipairs(list) do
        local state = p.live and "|cff40ff40" .. L["online"] .. "|r" or "|cff808080" .. L["offline"] .. "|r"
        add(rows, {
            kind = "member", member = not p.me and p.key or nil, indent = 4,
            icon = p.plays and READY or (p.live and NOT_READY or WAITING),
            left = roleIcon(p.role) .. " " .. playerName(p) .. "  |cff808080" .. (HB.L and HB.L[p.spec] or p.spec) .. "|r",
            right = L["%d wishes"]:format(#p.items) .. "   " .. state, rightWidth = 170,
        })
    end
    add(rows, { kind = "space", height = 6 })
    local poolSize = 0
    for _, p in ipairs(G:Players()) do
        if not p.me and not G:InTeam(p.key) then poolSize = poolSize + 1 end
    end
    if poolSize > 0 then add(rows, { kind = "action", action = "add", icon = PLUS, indent = 4, left = "|cffffd200" .. L["Add the %d players from the pool to the team"]:format(poolSize) .. "|r" }) end
    if #list > 1 then
        add(rows, { kind = "action", action = "ping", icon = WAITING, indent = 4, left = "|cffffd200" .. L["Check who is online"] .. "|r" })
        add(rows, { kind = "action", action = "leave", icon = NOT_READY, indent = 4, left = "|cffffd200" .. L["Leave team"] .. "|r" })
        add(rows, { kind = "space", height = 10 })
    end
    if #playing < 2 then
        if #list > 1 then hint(rows, L["Nobody else from the team plays right now."]) end
        return rows
    end
    if #playing > 5 then
        local plan = G.Plan.Build(playing)
        for i, group in ipairs(plan.groups) do groupRows(rows, "t" .. i, group, L["Group %d"]:format(i)) end
        return rows
    end
    local plan = G.Plan.Group(playing)
    add(rows, { kind = "title", left = L["Plays today"], right = L["%d players"]:format(#playing), rightWidth = 120, font = "GameFontNormalLarge", bg = BG_TITLE, height = 26 })
    lineup(rows, plan.members)
    if #plan.dungeons == 0 then
        hint(rows, L["Nobody in the pool needs a dungeon drop."])
        return rows
    end
    for i, d in ipairs(plan.dungeons) do
        if section(rows, d, "t" .. d.name, i <= 3) then
            bossRows(rows, d, 22)
            add(rows, { kind = "space", height = 8 })
        end
    end
    return rows
end

local function rowEnter(self)
    local m = self.model
    if not m then return end
    if m.member then
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(L["Click: plays today or sits out. Right click: remove from the team."], 1, 1, 1, 1, true)
        GameTooltip:Show()
        return
    end
    if not m.item then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetItemByID(m.item)
    GameTooltip:Show()
end

local function rowLeave()
    GameTooltip:Hide()
end

local function rowClick(self, mouse)
    local m = self.model
    if not m then return end
    if m.member then
        if mouse == "RightButton" then G:TeamRemove(m.member) else G:TeamToggle(m.member) end
    elseif m.action == "add" then
        G:TeamAddPool()
    elseif m.action == "ping" then
        G:TeamPing(true)
    elseif m.action == "leave" then
        G:TeamLeave()
    elseif m.key then
        open[m.key] = not m.shown
        Window:Refresh()
    elseif m.item and HandleModifiedItemClick then
        local _, link = GetItemInfo(m.item)
        link = HB.Plain(link)
        if link then HandleModifiedItemClick(link) end
    end
end

local function newRow(parent)
    local r = CreateFrame("Button", nil, parent)
    r.bg = r:CreateTexture(nil, "BACKGROUND")
    r.bg:SetAllPoints()
    r.icon = r:CreateTexture(nil, "ARTWORK")
    r.icon:SetSize(16, 16)
    r.left = r:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    r.left:SetJustifyH("LEFT")
    r.left:SetJustifyV("TOP")
    r.left:SetSpacing(3)
    r.right = r:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    r.right:SetPoint("RIGHT", -6, 0)
    r.right:SetJustifyH("RIGHT")
    r.right:SetWordWrap(false)
    r:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    r:SetScript("OnEnter", rowEnter)
    r:SetScript("OnLeave", rowLeave)
    r:SetScript("OnClick", rowClick)
    return r
end

local function render(content, rows)
    local y = 0
    for i, m in ipairs(rows) do
        local r = rowPool[i]
        if not r then
            r = newRow(content)
            rowPool[i] = r
        end
        local x = 4 + (m.indent or 0)
        r:ClearAllPoints()
        r:SetPoint("TOPLEFT", 0, -y)
        r:SetWidth(PANE)
        r.icon:ClearAllPoints()
        if m.icon then
            r.icon:SetTexture(m.icon)
            if m.crop then r.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92) else r.icon:SetTexCoord(0, 1, 0, 1) end
            r.icon:SetPoint("LEFT", x, 0)
            r.icon:Show()
            x = x + 21
        else
            r.icon:Hide()
        end
        local rightWidth = m.right and (m.rightWidth or 200) or 0
        r.right:SetWidth(math.max(1, rightWidth))
        r.right:SetText(m.right or "")
        r.left:SetFontObject(m.font or "GameFontHighlight")
        r.left:ClearAllPoints()
        if m.wrap then r.left:SetPoint("TOPLEFT", x, -4) else r.left:SetPoint("LEFT", x, 0) end
        r.left:SetWidth(PANE - x - rightWidth - 12)
        r.left:SetWordWrap(m.wrap and true or false)
        r.left:SetText(m.left or "")
        local h = m.height or ROW
        if m.wrap then h = math.max(ROW, (r.left:GetStringHeight() or 12) + 8) end
        r:SetHeight(h)
        if m.bg then
            r.bg:SetColorTexture(m.bg[1], m.bg[2], m.bg[3], m.bg[4])
            r.bg:Show()
        else
            r.bg:Hide()
        end
        r.model = m
        r:EnableMouse(m.key ~= nil or m.item ~= nil or m.member ~= nil or m.action ~= nil)
        r:Show()
        y = y + h
    end
    for i = #rows + 1, #rowPool do rowPool[i]:Hide() end
    content:SetHeight(math.max(10, y))
    Window.model = rows
end

local function poolLines(players)
    local lines = { "|cffffd200" .. L["Pool"] .. "|r  " .. L["%d players"]:format(#players), "" }
    for _, p in ipairs(players) do
        lines[#lines + 1] = roleIcon(p.role) .. " " .. playerName(p)
        lines[#lines + 1] = "     |cff808080" .. (HB.L and HB.L[p.spec] or p.spec) .. ", " .. L["%d wishes"]:format(#p.items) .. (p.offline and ", " .. L["offline"] or "") .. "|r"
    end
    return lines
end

local function specMenu(_, root)
    local active = HB.SPEC and HB.SPEC.title or "?"
    root:CreateRadio(L["Automatic"] .. ": " .. (HB.L and HB.L[active] or active), function() return not select(2, G:Spec()) end, function() G:SetSpec(nil) end)
    for _, title in ipairs(G:Specs()) do
        root:CreateRadio(HB.L and HB.L[title] or title, function()
            local current, chosen = G:Spec()
            return chosen and current == title
        end, function() G:SetSpec(title) end)
    end
end

local function specDropdown(parent)
    local ok, dd = pcall(CreateFrame, "DropdownButton", nil, parent, "WowStyle1DropdownTemplate")
    if ok and dd and dd.SetupMenu then
        dd:SetupMenu(specMenu)
        return dd
    end
    return button(parent, L["My list"], function(owner)
        if MenuUtil and MenuUtil.CreateContextMenu then MenuUtil.CreateContextMenu(owner, specMenu) end
    end)
end

local function roleLabel()
    local forced = G.db and G.db.role
    local name = L[G.ROLE_NAMES[G:Role()]]
    if not forced then name = name .. " (" .. L["Automatic"] .. ")" end
    return L["Role: %s"]:format(name)
end

local function nextRole()
    local forced = G.db.role
    if not forced then return G.ROLES[1] end
    for i, role in ipairs(G.ROLES) do
        if role == forced then return G.ROLES[i + 1] end
    end
end

local function build()
    frame = CreateFrame("Frame", addonName .. "Frame", UIParent, "ButtonFrameTemplate")
    frame:Hide()
    frame:SetSize(WIDTH, HEIGHT)
    frame:SetPoint("CENTER")
    frame:SetFrameStrata("HIGH")
    frame:SetToplevel(true)
    frame:SetClampedToScreen(true)
    frame:SetMovable(true)
    frame:EnableMouse(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", frame.StartMoving)
    frame:SetScript("OnDragStop", frame.StopMovingOrSizing)
    if ButtonFrameTemplate_HideButtonBar then ButtonFrameTemplate_HideButtonBar(frame) end
    if frame.Inset then frame.Inset:Hide() end
    if frame.SetTitle then frame:SetTitle(L["Only BiS Groups"]) end
    if frame.SetPortraitToAsset then frame:SetPortraitToAsset(ICON) end
    frame.listTab = sideTab(frame, 1, LIST_ICON, "Only BiS", false, function()
        HB.Window:Show()
        local list = HB.Window:Frame()
        if list then moveTo(list, frame) end
        frame:Hide()
    end)
    frame.groupsTab = sideTab(frame, 2, ICON, L["Only BiS Groups"], true)
    tinsert(UISpecialFrames, addonName .. "Frame")

    frame.guild = button(frame, L["Join guild pool"], function()
        if G.guild then G:LeaveGuild() else G:JoinGuild() end
    end)
    frame.guild:SetPoint("TOPLEFT", frame, "TOPLEFT", 66, -29)
    frame.role = button(frame, roleLabel(), function() G:SetRole(nextRole()) end)
    frame.role:SetPoint("LEFT", frame.guild, "RIGHT", 6, 0)
    frame.share = button(frame, L["Share plan"], function() G:Share(filtered(G:Players())) end)
    frame.share:SetPoint("LEFT", frame.role, "RIGHT", 6, 0)
    frame.leave = button(frame, L["Leave all"], function() G:LeaveAll() end)
    frame.leave:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -12, -29)
    frame.mine = button(frame, L["Show my plan"], function()
        showShared = false
        Window:Refresh()
    end)
    frame.mine:SetPoint("RIGHT", frame.leave, "LEFT", -6, 0)

    local left = CreateFrame("Frame", nil, frame, "InsetFrameTemplate")
    left:SetPoint("TOPLEFT", frame, "TOPLEFT", 8, -86)
    left:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 8, 36)
    left:SetWidth(LEFT)
    frame.specLabel = frame:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
    frame.specLabel:SetPoint("TOPLEFT", frame, "TOPLEFT", 12, -66)
    frame.specLabel:SetText(L["My list"] .. ":")
    if #G:Specs() > 1 then
        frame.spec = specDropdown(frame)
        frame.spec:SetPoint("LEFT", frame.specLabel, "RIGHT", 6, 0)
        frame.spec:SetWidth(LEFT - 12 - (frame.specLabel:GetStringWidth() or 50))
    else
        frame.specName = frame:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
        frame.specName:SetPoint("LEFT", frame.specLabel, "RIGHT", 6, 0)
    end
    frame.pool = scrollText(left, LEFT - 38)

    frame.views = {}
    local previous
    for _, id in ipairs(VIEWS) do
        local b = button(frame, L[VIEW_LABEL[id]], function()
            view = id
            Window:Refresh()
        end)
        if previous then b:SetPoint("LEFT", previous, "RIGHT", 4, 0) else b:SetPoint("TOPLEFT", left, "TOPRIGHT", 6, 26) end
        frame.views[id] = b
        previous = b
    end

    frame.bisOnly = button(frame, L["Only BiS"], function()
        G.db.bisOnly = true
        Window:Refresh()
    end)
    frame.bisOnly:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -10, -60)
    frame.allItems = button(frame, L["All upgrades"], function()
        G.db.bisOnly = nil
        Window:Refresh()
    end)
    frame.allItems:SetPoint("RIGHT", frame.bisOnly, "LEFT", -4, 0)
    frame.filterLabel = frame:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
    frame.filterLabel:SetPoint("RIGHT", frame.allItems, "LEFT", -6, 0)
    frame.filterLabel:SetText(L["Show:"])

    local right = CreateFrame("Frame", nil, frame, "InsetFrameTemplate")
    right:SetPoint("TOPLEFT", left, "TOPRIGHT", 4, 0)
    right:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -8, 8)
    frame.plan = scrollArea(right, PANE)

    local edit = CreateFrame("EditBox", nil, frame, "InputBoxTemplate")
    edit:SetSize(LEFT - 86, 20)
    edit:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 18, 10)
    edit:SetAutoFocus(false)
    edit:SetMaxLetters(40)
    edit:SetScript("OnEnterPressed", function(self)
        G:Invite(self:GetText())
        self:SetText("")
        self:ClearFocus()
    end)
    edit:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    edit:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText(L["Name to invite by whisper"])
        GameTooltip:Show()
    end)
    edit:SetScript("OnLeave", function() GameTooltip:Hide() end)
    frame.edit = edit
    frame.invite = button(frame, L["Invite"], function()
        G:Invite(edit:GetText())
        edit:SetText("")
        edit:ClearFocus()
    end)
    frame.invite:SetPoint("LEFT", edit, "RIGHT", 4, 0)

    frame:SetScript("OnShow", function() Window:Refresh() end)
    frame:RegisterEvent("GET_ITEM_INFO_RECEIVED")
    frame:RegisterEvent("GROUP_ROSTER_UPDATE")
    frame:RegisterEvent("FRIENDLIST_UPDATE")
    frame:SetScript("OnEvent", function(_, event)
        if Window.pending or not frame:IsVisible() then return end
        if event == "GET_ITEM_INFO_RECEIVED" and not Window.waiting then return end
        if event == "GROUP_ROSTER_UPDATE" and view ~= "group" then return end
        if event == "FRIENDLIST_UPDATE" and view ~= "team" then return end
        Window.pending = true
        C_Timer.After(0.5, function()
            Window.pending = false
            Window:Refresh()
        end)
    end)
end

function Window:Refresh()
    if not frame or not frame:IsVisible() then return end
    Window.waiting = false
    local players = filtered(G:Players())
    setText(frame.pool, poolLines(players))
    local shared = showShared ~= false and G.shared or nil
    local current = view or "groups"
    if current == "team" then
        render(frame.plan, teamRows())
    elseif current == "group" then
        render(frame.plan, myRows(players, shared))
    elseif current == "dungeons" then
        render(frame.plan, dungeonRows(G.Plan.Dungeons(players)))
    elseif shared then
        render(frame.plan, sharedRows(players, shared))
    else
        render(frame.plan, planRows(G.Plan.Build(players)))
    end
    frame.mine:SetShown(current == "groups" and shared ~= nil)
    frame.share:SetShown(#players > 1)
    for id, b in pairs(frame.views) do mark(b, id == current) end
    local bisOnly = G.db and G.db.bisOnly and true or false
    mark(frame.bisOnly, bisOnly)
    mark(frame.allItems, not bisOnly)
    frame.leave:SetShown(G:Active())
    fit(frame.guild, G.guild and L["Leave guild pool"] or L["Join guild pool"])
    frame.guild:SetEnabled(G.guild or (IsInGuild and IsInGuild()) and true or false)
    fit(frame.role, roleLabel())
    if frame.spec then
        if frame.spec.GenerateMenu then
            frame.spec:GenerateMenu()
        else
            local title, chosen = G:Spec()
            frame.spec:SetText((HB.L and HB.L[title] or title) .. (chosen and "" or " (" .. L["Automatic"] .. ")"))
        end
    elseif frame.specName then
        local title = G:Spec()
        frame.specName:SetText(HB.L and HB.L[title] or title)
    end
end

function Window:ShowShared()
    showShared = nil
end

function Window:Toggle()
    if not frame then build() end
    if frame:IsShown() then
        frame:Hide()
    else
        showShared = nil
        frame:Show()
        G:Broadcast()
        Window:Refresh()
    end
end

function Window:Frame()
    if not frame then build() end
    return frame
end

function Window:Open(from)
    if not frame then build() end
    if from then
        moveTo(frame, from)
        from:Hide()
    end
    if frame:IsShown() then return end
    showShared = nil
    frame:Show()
    G:Broadcast()
    Window:Refresh()
end

local function attach()
    local list = HB.Window:Frame()
    if not list or list.groupsTab then return end
    list.listTab = sideTab(list, 1, LIST_ICON, "Only BiS", true)
    list.groupsTab = sideTab(list, 2, ICON, L["Only BiS Groups"], false, function() Window:Open(list) end)
end

local showList = HB.Window.Show
function HB.Window:Show(...)
    showList(self, ...)
    attach()
end

if AddonCompartmentFrame and AddonCompartmentFrame.RegisterAddon then
    AddonCompartmentFrame:RegisterAddon({
        text = L["Only BiS Groups"],
        icon = ICON,
        notCheckable = true,
        func = function() Window:Toggle() end,
    })
end

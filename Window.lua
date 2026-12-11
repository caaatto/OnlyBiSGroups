local addonName, G = ...
local HB = OnlyBiS
local L = G.L

local GetItemInfo = C_Item and C_Item.GetItemInfo or GetItemInfo

local Window = {}
G.Window = Window

local WIDTH, HEIGHT, LEFT = 780, 520, 230
local ROLE_ICON = { TANK = "|cff6699ffT|r", HEAL = "|cff66ff66H|r", DPS = "|cffff6666D|r" }
local RANK_COLOR = { "|cffff8000", "|cffa335ee", "|cff0070dd", "|cff9d9d9d" }
local frame, showShared, view

local ICON = "Interface\\Icons\\INV_Misc_GroupLooking"
local LIST_ICON = "Interface\\Icons\\INV_10_Specialization_ProfessionBook_Tailoring_Color2"
local TAB_TOP, TAB_STEP = 28, 46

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

local function fit(b, label)
    b:SetText(label)
    local fs = b:GetFontString()
    b:SetWidth(math.max(70, (fs and fs:GetStringWidth() or 50) + 24))
end

local function scrollText(parent, width)
    local scroll = CreateFrame("ScrollFrame", nil, parent, "ScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 8, -8)
    scroll:SetPoint("BOTTOMRIGHT", -28, 8)
    local content = CreateFrame("Frame", nil, scroll)
    content:SetSize(width, 10)
    scroll:SetScrollChild(content)
    local fs = content:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    fs:SetPoint("TOPLEFT")
    fs:SetWidth(width)
    fs:SetJustifyH("LEFT")
    fs:SetJustifyV("TOP")
    fs:SetSpacing(3)
    content.text = fs
    if content.SetHyperlinksEnabled then
        content:SetHyperlinksEnabled(true)
        content:SetScript("OnHyperlinkEnter", function(self, link)
            GameTooltip:SetOwner(self, "ANCHOR_CURSOR")
            GameTooltip:SetHyperlink(link)
            GameTooltip:Show()
        end)
        content:SetScript("OnHyperlinkLeave", function() GameTooltip:Hide() end)
    end
    return content
end

local function setText(content, lines)
    content.text:SetText(table.concat(lines, "\n"))
    content:SetHeight(math.max(10, content.text:GetStringHeight() or 10))
end

local function classColor(p)
    local c = RAID_CLASS_COLORS and RAID_CLASS_COLORS[p.class or ""]
    if c and c.colorStr then return "|c" .. c.colorStr end
    return "|cffffffff"
end

local function playerName(p)
    local name = classColor(p) .. p.name .. "|r"
    if p.me then name = name .. " |cff808080(" .. L["you"] .. ")|r" end
    return name
end

local function itemText(id, rank)
    local name, link = GetItemInfo(id)
    link = HB.Plain(link)
    if link then return link end
    if C_Item and C_Item.RequestLoadItemDataByID then C_Item.RequestLoadItemDataByID(id) end
    Window.waiting = true
    return (RANK_COLOR[rank] or "|cffffffff") .. "|Hitem:" .. id .. "|h[" .. (HB.Plain(name) or ("item:" .. id)) .. "]|h|r"
end

local function poolLines(players)
    local lines = { "|cffffd200" .. L["Pool"] .. "|r  " .. L["%d players"]:format(#players), "" }
    for _, p in ipairs(players) do
        lines[#lines + 1] = (ROLE_ICON[p.role] or "?") .. " " .. playerName(p)
        lines[#lines + 1] = "    |cff808080" .. (HB.L and HB.L[p.spec] or p.spec) .. ", " .. L["%d wishes"]:format(#p.items) .. "|r"
    end
    return lines
end

local function planLines(plan)
    local lines = {}
    if plan.players < 2 then
        lines[1] = L["Join the guild pool or invite players by whisper. Only players who join share their open items."]
        return lines
    end
    for i, group in ipairs(plan.groups) do
        local names = {}
        for j, p in ipairs(group.members) do names[j] = (ROLE_ICON[p.slot == "FLEX" and "DPS" or p.slot] or "?") .. " " .. playerName(p) end
        lines[#lines + 1] = "|cffffd200" .. L["Group %d"]:format(i) .. "|r   " .. table.concat(names, "  ")
        local notes = {}
        if group.missing.TANK then notes[#notes + 1] = L["No tank"] end
        if group.missing.HEAL then notes[#notes + 1] = L["No healer"] end
        if group.missing.DPS > 0 then notes[#notes + 1] = L["%d free damage spots"]:format(group.missing.DPS) end
        for _, p in ipairs(group.members) do
            if p.flex then notes[#notes + 1] = p.name .. " " .. L["plays outside the usual role"] end
        end
        if #notes > 0 then lines[#lines + 1] = "   |cffff9900" .. table.concat(notes, ", ") .. "|r" end
        if #group.conflicts == 0 then
            lines[#lines + 1] = "   |cff40ff40" .. L["No shared loot wishes"] .. "|r"
        else
            local minor = 0
            for _, wish in ipairs(group.conflicts) do
                local who, rank = {}, 4
                for j, p in ipairs(wish.players) do
                    who[j] = p.name
                    rank = math.min(rank, p.want[wish.id].rank)
                end
                if rank <= 2 then
                    lines[#lines + 1] = "   |cffff4040" .. L["Both want:"] .. "|r " .. itemText(wish.id, rank) .. " |cffff4040(" .. table.concat(who, ", ") .. ")|r"
                else
                    minor = minor + 1
                end
            end
            if minor > 0 then lines[#lines + 1] = "   |cffff9900" .. L["%d more shared wishes of lower rank"]:format(minor) .. "|r" end
        end
        for j = 1, math.min(6, #group.dungeons) do
            local d = group.dungeons[j]
            lines[#lines + 1] = "   |cffffffff" .. (HB.L and HB.L[d.name] or d.name) .. "|r  |cff808080" .. L["%d players"]:format(d.players) .. ", " .. L["%d items"]:format(d.items) .. "|r"
            for _, row in ipairs(d.rows) do
                local items = {}
                for k = 1, math.min(5, #row.items) do items[k] = itemText(row.items[k].id, row.items[k].rank) end
                if #row.items > 5 then items[#items + 1] = "+" .. (#row.items - 5) end
                lines[#lines + 1] = "      " .. classColor(row.player) .. row.player.name .. "|r: " .. table.concat(items, " ")
            end
        end
        lines[#lines + 1] = ""
    end
    if #plan.bench > 0 then
        local names = {}
        for i, p in ipairs(plan.bench) do names[i] = playerName(p) end
        lines[#lines + 1] = "|cffffd200" .. L["Without a group"] .. "|r   " .. table.concat(names, ", ")
    end
    if #lines == 0 then lines[1] = L["Nobody in the pool needs a dungeon drop."] end
    return lines
end

local function dungeonLines(plan)
    local lines = {}
    if plan.players < 2 then
        lines[1] = L["Join the guild pool or invite players by whisper. Only players who join share their open items."]
        return lines
    end
    if #plan.dungeons == 0 then
        lines[1] = L["No dungeon is needed by more than one player."]
        return lines
    end
    lines[1] = "|cff808080" .. L["Best run per dungeon with everyone in the pool. Shared loot wishes are shown here, not avoided."] .. "|r"
    lines[2] = ""
    for i = 1, math.min(15, #plan.dungeons) do
        local d = plan.dungeons[i]
        lines[#lines + 1] = "|cffffd200" .. (HB.L and HB.L[d.name] or d.name) .. "|r  |cff808080" .. L["%d players"]:format(d.players) .. ", " .. L["%d items"]:format(d.items) .. "|r"
        for _, row in ipairs(d.rows) do
            local items = {}
            for k = 1, math.min(5, #row.items) do items[k] = itemText(row.items[k].id, row.items[k].rank) end
            if #row.items > 5 then items[#items + 1] = "+" .. (#row.items - 5) end
            lines[#lines + 1] = "   " .. (ROLE_ICON[row.player.role] or "?") .. " " .. playerName(row.player) .. ": " .. table.concat(items, " ")
        end
        local notes = {}
        if d.missing.TANK then notes[#notes + 1] = L["Any tank"] end
        if d.missing.HEAL then notes[#notes + 1] = L["Any healer"] end
        if d.missing.DPS > 0 then notes[#notes + 1] = L["%d free damage spots"]:format(d.missing.DPS) end
        if #notes > 0 then lines[#lines + 1] = "   |cff808080" .. table.concat(notes, ", ") .. "|r" end
        local minor = 0
        for _, wish in ipairs(d.contested) do
            if wish.rank <= 2 then
                local who = {}
                for j, p in ipairs(wish.players) do who[j] = p.name end
                lines[#lines + 1] = "   |cffff4040" .. L["Several want:"] .. "|r " .. itemText(wish.id, wish.rank) .. " |cffff4040(" .. table.concat(who, ", ") .. ")|r"
            else
                minor = minor + 1
            end
        end
        if minor > 0 then lines[#lines + 1] = "   |cffff9900" .. L["%d more shared wishes of lower rank"]:format(minor) .. "|r" end
        if #d.others > 0 then
            local names = {}
            for j, p in ipairs(d.others) do names[j] = playerName(p) end
            lines[#lines + 1] = "   |cff808080" .. L["Also need something here:"] .. "|r " .. table.concat(names, ", ")
        end
        lines[#lines + 1] = ""
    end
    return lines
end

local function firstName(name)
    return name and name:match("^(%S+)") or name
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
    local me = players[1]
    if shared then
        for _, group in ipairs(shared.groups) do
            local mine, names = false, {}
            for _, m in ipairs(group.members) do
                names[m.name] = true
                if m.name == me.name or firstName(m.name) == me.name then mine = true end
            end
            if mine then
                local found = { me }
                for i = 2, #players do
                    if names[players[i].name] then found[#found + 1] = players[i] end
                end
                return found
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

local function groupLines(players, shared)
    local lines = {}
    if #players < 2 then
        lines[1] = L["Join the guild pool or invite players by whisper. Only players who join share their open items."]
        return lines
    end
    local members = partyMembers(players)
    local source = L["Your current party"]
    if not members then
        members = plannedMembers(players, shared)
        source = shared and L["Plan from %s"]:format(shared.from) or L["Your own plan"]
    end
    if not members or #members < 2 then
        lines[1] = L["You are not in a group yet."]
        return lines
    end
    local plan = G.Plan.Group(members)
    local names = {}
    for i, p in ipairs(plan.members) do names[i] = (ROLE_ICON[p.role] or "?") .. " " .. playerName(p) end
    lines[1] = "|cffffd200" .. L["My group"] .. "|r  |cff808080" .. source .. "|r"
    lines[2] = table.concat(names, "  ")
    lines[3] = ""
    if #plan.dungeons == 0 then
        lines[4] = L["Nobody in the pool needs a dungeon drop."]
        return lines
    end
    for _, d in ipairs(plan.dungeons) do
        lines[#lines + 1] = "|cffffd200" .. (HB.L and HB.L[d.name] or d.name) .. "|r  |cff808080" .. L["%d players"]:format(d.players) .. ", " .. L["%d items"]:format(d.items) .. "|r"
        for _, boss in ipairs(d.bosses) do
            lines[#lines + 1] = "   |cffffffff" .. (HB.L and HB.L[boss.name] or boss.name) .. "|r"
            for _, item in ipairs(boss.items) do
                local who = {}
                for j, w in ipairs(item.players) do who[j] = classColor(w.player) .. w.player.name .. "|r" end
                local mark = #item.players > 1 and "  |cffff4040" .. L["%d want it"]:format(#item.players) .. "|r" or ""
                lines[#lines + 1] = "      " .. itemText(item.id, item.rank) .. "  " .. table.concat(who, ", ") .. mark
            end
        end
        lines[#lines + 1] = ""
    end
    return lines
end

local VIEW_NEXT = { groups = "dungeons", dungeons = "group", group = "groups" }
local VIEW_LABEL = { groups = "Groups", dungeons = "Dungeons", group = "My group" }

local function sharedLines(shared)
    local lines = { "|cffffd200" .. L["Plan from %s"]:format(shared.from) .. "|r", "" }
    for i, group in ipairs(shared.groups) do
        local names = {}
        for j, p in ipairs(group.members) do names[j] = (ROLE_ICON[p.role] or "?") .. " " .. p.name end
        lines[#lines + 1] = "|cffffd200" .. L["Group %d"]:format(i) .. "|r   " .. table.concat(names, "  ")
        for _, d in ipairs(group.dungeons) do
            lines[#lines + 1] = "   " .. (HB.L and HB.L[d.name] or d.name) .. "  |cff808080" .. L["%d players"]:format(d.players) .. "|r"
        end
        lines[#lines + 1] = ""
    end
    return lines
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
    frame.share = button(frame, L["Share plan"], function() G:Share() end)
    frame.share:SetPoint("LEFT", frame.role, "RIGHT", 6, 0)
    frame.view = button(frame, L["Dungeons"], function()
        view = VIEW_NEXT[view or "groups"]
        Window:Refresh()
    end)
    frame.view:SetPoint("LEFT", frame.share, "RIGHT", 6, 0)
    frame.leave = button(frame, L["Leave all"], function() G:LeaveAll() end)
    frame.leave:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -12, -29)
    frame.mine = button(frame, L["Show my plan"], function()
        showShared = false
        Window:Refresh()
    end)
    frame.mine:SetPoint("RIGHT", frame.leave, "LEFT", -6, 0)

    local left = CreateFrame("Frame", nil, frame, "InsetFrameTemplate")
    left:SetPoint("TOPLEFT", frame, "TOPLEFT", 8, -60)
    left:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 8, 36)
    left:SetWidth(LEFT)
    frame.pool = scrollText(left, LEFT - 40)

    local right = CreateFrame("Frame", nil, frame, "InsetFrameTemplate")
    right:SetPoint("TOPLEFT", left, "TOPRIGHT", 4, 0)
    right:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -8, 8)
    frame.plan = scrollText(right, WIDTH - LEFT - 64)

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
    frame:SetScript("OnEvent", function()
        if not Window.waiting or Window.pending or not frame:IsVisible() then return end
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
    local players = G:Players()
    setText(frame.pool, poolLines(players))
    local shared = G.shared
    local dungeons = view == "dungeons" or view == "group"
    if view == "group" then
        setText(frame.plan, groupLines(players, showShared ~= false and shared or nil))
    elseif dungeons then
        setText(frame.plan, dungeonLines(G.Plan.Dungeons(players)))
    elseif shared and showShared ~= false then
        setText(frame.plan, sharedLines(shared))
    else
        setText(frame.plan, planLines(G.Plan.Build(players)))
    end
    frame.mine:SetShown(not dungeons and shared ~= nil and showShared ~= false)
    frame.share:SetShown(#players > 1)
    fit(frame.view, L[VIEW_LABEL[VIEW_NEXT[view or "groups"]]])
    frame.view:ClearAllPoints()
    frame.view:SetPoint("LEFT", frame.share:IsShown() and frame.share or frame.role, "RIGHT", 6, 0)
    frame.leave:SetShown(G:Active())
    fit(frame.guild, G.guild and L["Leave guild pool"] or L["Join guild pool"])
    frame.guild:SetEnabled(G.guild or (IsInGuild and IsInGuild()) and true or false)
    fit(frame.role, roleLabel())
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

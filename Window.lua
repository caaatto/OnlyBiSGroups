local addonName, G = ...
local HB = OnlyBiS
local L = G.L

local GetItemInfo = C_Item and C_Item.GetItemInfo or GetItemInfo

local Window = {}
G.Window = Window

local WIDTH, HEIGHT, LEFT = 780, 520, 230
local ROLE_ICON = { TANK = "|cff6699ffT|r", HEAL = "|cff66ff66H|r", DPS = "|cffff6666D|r" }
local RANK_COLOR = { "|cffff8000", "|cffa335ee", "|cff0070dd", "|cff9d9d9d" }
local frame, showShared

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
    if frame.SetPortraitToAsset then frame:SetPortraitToAsset("Interface\\Icons\\INV_Misc_GroupLooking") end
    tinsert(UISpecialFrames, addonName .. "Frame")

    frame.guild = button(frame, L["Join guild pool"], function()
        if G.guild then G:LeaveGuild() else G:JoinGuild() end
    end)
    frame.guild:SetPoint("TOPLEFT", frame, "TOPLEFT", 66, -29)
    frame.role = button(frame, roleLabel(), function() G:SetRole(nextRole()) end)
    frame.role:SetPoint("LEFT", frame.guild, "RIGHT", 6, 0)
    frame.share = button(frame, L["Share plan"], function() G:Share() end)
    frame.share:SetPoint("LEFT", frame.role, "RIGHT", 6, 0)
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
    if shared and showShared ~= false then
        setText(frame.plan, sharedLines(shared))
    else
        setText(frame.plan, planLines(G.Plan.Build(players)))
    end
    frame.mine:SetShown(shared ~= nil and showShared ~= false)
    frame.share:SetShown(#players > 1)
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

if AddonCompartmentFrame and AddonCompartmentFrame.RegisterAddon then
    AddonCompartmentFrame:RegisterAddon({
        text = L["Only BiS Groups"],
        icon = "Interface\\Icons\\INV_Misc_GroupLooking",
        notCheckable = true,
        func = function() Window:Toggle() end,
    })
end

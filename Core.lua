local addonName, G = ...
local HB = OnlyBiS
local L = G.L

_G[addonName] = G

G.PREFIX = "OnlyBiSG"
G.ROLES = { "TANK", "HEAL", "DPS" }
G.ROLE_NAMES = { TANK = "Tank", HEAL = "Healer", DPS = "Damage" }

local STALE = 900
local RESEND = 300
local MAX_ITEMS = 60
local ME = "*"

local pool, parts, peers, invited, asked = {}, {}, {}, {}, {}
G.pool = pool
G.peers = peers

local token = tostring(math.random(100000, 999999)) .. tostring(time() % 100000)
local lastSignature, lastSent, lastReply = nil, 0, 0
local index

local function plain(v)
    return HB.Plain(v)
end

local function keyOf(name)
    if Ambiguate then name = Ambiguate(name, "none") or name end
    return name:lower()
end

function G.Print(text)
    DEFAULT_CHAT_FRAME:AddMessage("|cffffd200" .. L["Only BiS Groups"] .. "|r: " .. text)
end

function G:Source(id)
    if not index then
        index = {}
        for _, spec in ipairs(HB.SPECS or {}) do
            for _, e in ipairs(spec.items or {}) do
                if e.kind == "drop" and e.dungeon and e.boss then
                    local s = { e.dungeon, e.boss }
                    index[e.id] = index[e.id] or s
                    if e.horde then index[e.horde] = index[e.horde] or s end
                end
            end
        end
    end
    local s = index[id]
    if s then return s[1], s[2] end
end

function G:Role()
    local forced = self.db and self.db.role
    if forced then return forced end
    local title = HB.SPEC and HB.SPEC.title or ""
    if title:find("Protection") or title:find("Bear") then return "TANK" end
    if title:find("Holy") or title:find("Restoration") or title:find("Discipline") then return "HEAL" end
    return "DPS"
end

function G:OwnItems()
    local out, seen = {}, {}
    if HB.off or not HB.Items then return out end
    for _, e in ipairs(HB.Items) do
        local id = HB:ItemID(e)
        if e.kind == "drop" and not seen[id] and #out < MAX_ITEMS and self:Source(id) and HB:Wanted(id) then
            seen[id] = true
            out[#out + 1] = { id = id, rank = (HB:Rank(e)) }
        end
    end
    return out
end

function G:Me()
    local _, class = UnitClass("player")
    local me = pool[ME] or { key = ME, me = true }
    me.name = plain(UnitName("player")) or "?"
    me.class = class or "?"
    me.spec = HB.SPEC and HB.SPEC.title or "?"
    me.role = self:Role()
    me.items = self:OwnItems()
    me.at = time()
    pool[ME] = me
    return me
end

function G:Active()
    return self.guild or next(peers) ~= nil
end

local function send(text, channel, target)
    if not C_ChatInfo or not C_ChatInfo.SendAddonMessage then return end
    pcall(C_ChatInfo.SendAddonMessage, G.PREFIX, text, channel, target)
end

local function sendAll(text)
    if G.guild then send(text, "GUILD") end
    for _, name in pairs(peers) do send(text, "WHISPER", name) end
end

local function chunked(kind, head, body)
    local chunks, at = {}, 1
    repeat
        chunks[#chunks + 1] = body:sub(at, at + 179)
        at = at + 180
    until at > #body
    local out = {}
    for i, c in ipairs(chunks) do
        out[i] = kind .. ";" .. token .. ";" .. head .. i .. ";" .. #chunks .. ";" .. c
    end
    return out
end

function G:NeedMessages()
    local me = self:Me()
    local list = {}
    for i, it in ipairs(me.items) do list[i] = it.id .. "." .. it.rank end
    local body = table.concat(list, ",")
    return chunked("N", me.role .. ";" .. me.class .. ";" .. me.spec .. ";", body), body .. me.role .. me.spec
end

function G:Broadcast(force)
    if not self:Active() then return end
    local messages, signature = self:NeedMessages()
    local now = time()
    if not force and signature == lastSignature and now - lastSent < RESEND then return end
    lastSignature, lastSent = signature, now
    for _, text in ipairs(messages) do sendAll(text) end
end

function G:SendTo(name)
    for _, text in ipairs((self:NeedMessages())) do send(text, "WHISPER", name) end
end

function G:JoinGuild()
    if self.guild or not IsInGuild or not IsInGuild() then return end
    self.guild = true
    send("H;" .. token, "GUILD")
    self:Broadcast(true)
    self:Start()
    self:Changed()
end

function G:LeaveGuild()
    if not self.guild then return end
    send("B;" .. token, "GUILD")
    self.guild = false
    for key, p in pairs(pool) do
        if p.via == "GUILD" then pool[key] = nil end
    end
    self:Changed()
end

function G:LeaveAll()
    for _, name in pairs(peers) do send("B;" .. token, "WHISPER", name) end
    for key in pairs(peers) do
        peers[key] = nil
        pool[key] = nil
    end
    wipe(invited)
    self:LeaveGuild()
    self.shared = nil
    self:Changed()
end

function G:Invite(name)
    name = name and name:match("^%s*(.-)%s*$") or ""
    if name == "" then return end
    local key = keyOf(name)
    if peers[key] then return end
    invited[key] = time()
    send("I;" .. token, "WHISPER", name)
    self:Start()
    G.Print(L["Invited %s."]:format(name))
end

function G:Accept(sender)
    local key = keyOf(sender)
    peers[key] = sender
    self:SendTo(sender)
    self:Start()
    self:Changed()
end

function G:Players()
    local list = {}
    self:Me()
    for _, p in pairs(pool) do list[#list + 1] = p end
    table.sort(list, function(a, b)
        if a.me ~= b.me then return a.me == true end
        return a.name < b.name
    end)
    return list
end

function G:ShareText(plan)
    local groups = {}
    for i, group in ipairs(plan.groups) do
        local members, dungeons = {}, {}
        for j, p in ipairs(group.members) do members[j] = p.name .. "~" .. p.role end
        for j = 1, math.min(4, #group.dungeons) do
            dungeons[j] = group.dungeons[j].name .. "~" .. group.dungeons[j].players
        end
        groups[i] = table.concat(members, ",") .. "#" .. table.concat(dungeons, ",")
    end
    return table.concat(groups, "|")
end

function G:Share()
    local plan = self.Plan.Build(self:Players())
    local count = 0
    for _ in pairs(pool) do count = count + 1 end
    for _, text in ipairs(chunked("S", "", self:ShareText(plan))) do sendAll(text) end
    G.Print(L["Plan shared with %d players."]:format(count - 1))
end

local function parseShared(body)
    local groups = {}
    for chunk in body:gmatch("[^|]+") do
        local members, dungeons = chunk:match("^(.-)#(.*)$")
        local group = { members = {}, dungeons = {} }
        for name, role in (members or ""):gmatch("([^,~]+)~(%u+)") do
            group.members[#group.members + 1] = { name = name, role = role }
        end
        for name, count in (dungeons or ""):gmatch("([^,~]+)~(%d+)") do
            group.dungeons[#group.dungeons + 1] = { name = name, players = tonumber(count) }
        end
        if #group.members > 0 and #groups < 12 then groups[#groups + 1] = group end
    end
    return groups
end

local function assemble(key, kind, part, total, body)
    part, total = tonumber(part), tonumber(total)
    if not part or not total or total < 1 or total > 8 or part < 1 or part > total then return nil end
    local id = key .. kind
    local buf = parts[id]
    if not buf or buf.total ~= total or part == 1 then
        buf = { total = total, got = {}, at = time() }
        parts[id] = buf
    end
    buf.got[part] = body
    for i = 1, total do
        if not buf.got[i] then return nil end
    end
    parts[id] = nil
    return table.concat(buf.got)
end

local function allowed(key, channel)
    if channel == "GUILD" then return G.guild end
    if channel == "WHISPER" then return peers[key] ~= nil or invited[key] ~= nil end
    return false
end

local handlers = {}

function handlers.H(key, sender, channel)
    if channel ~= "GUILD" or not G.guild then return end
    local now = time()
    if now - lastReply < 20 then return end
    lastReply = now
    C_Timer.After(1 + math.random() * 3, function() G:Broadcast(true) end)
end

function handlers.B(key)
    if not pool[key] and not peers[key] then return end
    pool[key] = nil
    peers[key] = nil
    G:Changed()
end

function handlers.I(key, sender, channel)
    if channel ~= "WHISPER" then return end
    if peers[key] then
        G:SendTo(sender)
        return
    end
    local now = time()
    if asked[key] and now - asked[key] < 60 then return end
    asked[key] = now
    StaticPopup_Show("ONLYBIS_GROUPS_INVITE", sender, sender, sender)
end

function handlers.N(key, sender, channel, role, class, spec, part, total, body)
    if not allowed(key, channel) or not G.ROLE_NAMES[role or ""] then return end
    local text = assemble(key, "N", part, total, body or "")
    if not text then return end
    if channel == "WHISPER" and not peers[key] then
        peers[key] = sender
        invited[key] = nil
        G:SendTo(sender)
    end
    local items = {}
    for id, rank in text:gmatch("(%d+)%.(%d)") do
        id, rank = tonumber(id), tonumber(rank)
        if #items < MAX_ITEMS and G:Source(id) then items[#items + 1] = { id = id, rank = rank } end
    end
    local known = pool[key]
    if known and known.via == "WHISPER" and channel == "GUILD" then channel = "WHISPER" end
    pool[key] = { key = key, name = sender, role = role, class = (class or "?"):sub(1, 12), spec = (spec or "?"):sub(1, 40), items = items, at = time(), via = channel }
    G:Changed()
end

function handlers.S(key, sender, channel, part, total, body)
    if not allowed(key, channel) then return end
    local text = assemble(key, "S", part, total, body or "")
    if not text then return end
    local groups = parseShared(text)
    if #groups == 0 then return end
    G.shared = { from = sender, groups = groups, at = time() }
    if G.Window.ShowShared then G.Window:ShowShared() end
    G.Print(L["%s shared a group plan. Type /bisgroups to see it."]:format(sender))
    G:Changed()
end

local function onMessage(prefix, text, channel, sender)
    prefix, text, channel, sender = plain(prefix), plain(text), plain(channel), plain(sender)
    if prefix ~= G.PREFIX or type(text) ~= "string" or type(sender) ~= "string" or #text > 255 then return end
    local fields = {}
    for field in (text .. ";"):gmatch("(.-);") do fields[#fields + 1] = field end
    local handler = handlers[fields[1] or ""]
    if not handler or fields[2] == token or not fields[2] then return end
    handler(keyOf(sender), sender, channel, unpack(fields, 3))
end

function G:Prune()
    local now, changed = time(), false
    for key, p in pairs(pool) do
        if not p.me and now - p.at > STALE then
            pool[key] = nil
            changed = true
        end
    end
    for key, at in pairs(invited) do
        if now - at > STALE then invited[key] = nil end
    end
    for id, buf in pairs(parts) do
        if now - buf.at > 120 then parts[id] = nil end
    end
    if changed then self:Changed() end
end

function G:Start()
    if self.ticker then return end
    self.ticker = C_Timer.NewTicker(60, function()
        G:Prune()
        if G:Active() then
            G:Broadcast()
        elseif not next(invited) then
            G.ticker:Cancel()
            G.ticker = nil
        end
    end)
end

function G:Changed()
    if self.Window and self.Window.Refresh then self.Window:Refresh() end
end

function G:SetRole(role)
    self.db.role = role
    self:Broadcast(true)
    self:Changed()
end

StaticPopupDialogs["ONLYBIS_GROUPS_INVITE"] = {
    text = L["%s wants to plan dungeon groups with you. Share your open Only BiS items with %s?"],
    button1 = L["Yes"],
    button2 = L["No"],
    OnAccept = function(self, data) G:Accept(data or self.data) end,
    timeout = 60,
    whileDead = true,
    hideOnEscape = true,
}

local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_LOGIN")
events:RegisterEvent("CHAT_MSG_ADDON")
events:RegisterEvent("PLAYER_LOGOUT")
events:SetScript("OnEvent", function(_, event, ...)
    if event == "CHAT_MSG_ADDON" then
        onMessage(...)
    elseif event == "PLAYER_LOGIN" then
        OnlyBiSGroupsDB = OnlyBiSGroupsDB or {}
        G.db = OnlyBiSGroupsDB
        if C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix then C_ChatInfo.RegisterAddonMessagePrefix(G.PREFIX) end
    elseif event == "PLAYER_LOGOUT" then
        if G:Active() then sendAll("B;" .. token) end
    end
end)

SLASH_ONLYBISGROUPS1 = "/bisgroups"
SLASH_ONLYBISGROUPS2 = "/bisgroup"
SlashCmdList["ONLYBISGROUPS"] = function()
    G.Window:Toggle()
end

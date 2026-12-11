local addonName, G = ...
local HB = OnlyBiS
local L = G.L

_G[addonName] = G

G.PREFIX = "OnlyBiSG"
G.ROLES = { "TANK", "HEAL", "DPS" }
G.ROLE_NAMES = { TANK = "Tank", HEAL = "Healer", DPS = "Damage" }

local STALE = 900
local RESUME = 600
local RESEND = 300
local MAX_ITEMS = 60
local MAX_TEAM = 19
local ME = "*"

local pool, parts, peers, invited, asked, owed, offered = {}, {}, {}, {}, {}, {}, {}
G.pool = pool
G.peers = peers

local token = tostring(math.random(100000, 999999)) .. tostring(time() % 100000)
local lastSignature, lastSent, lastReply = nil, 0, 0
local index, cached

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

function G:Specs()
    local list = {}
    if not HB.WithList then return list end
    for _, spec in ipairs(HB.ClassSpecs or {}) do list[#list + 1] = spec.title end
    return list
end

function G:Spec()
    local chosen = self.db and self.db.spec
    if chosen and HB.WithList then
        for _, spec in ipairs(HB.ClassSpecs or {}) do
            if spec.title == chosen then return chosen, true end
        end
    end
    return HB.SPEC and HB.SPEC.title or "?", false
end

function G:SetSpec(title)
    self.db.spec = title
    cached = nil
    self:Broadcast(true)
    self:Changed()
end

function G:Role()
    local forced = self.db and self.db.role
    if forced then return forced end
    local title = self:Spec()
    if title:find("Protection") or title:find("Bear") then return "TANK" end
    if title:find("Holy") or title:find("Restoration") or title:find("Discipline") then return "HEAL" end
    return "DPS"
end

local function byRank(a, b)
    if a.rank ~= b.rank then return a.rank < b.rank end
    return a.id < b.id
end

local function collect()
    local out, seen, bySlot = {}, {}, {}
    for _, e in ipairs(HB.Items) do
        local id = HB:ItemID(e)
        if e.kind == "drop" and not seen[id] and #out < MAX_ITEMS and G:Source(id) and HB:Wanted(id) then
            seen[id] = true
            local it = { id = id, rank = (HB:Rank(e)) }
            out[#out + 1] = it
            local key = e.slot or "?"
            bySlot[key] = bySlot[key] or {}
            bySlot[key][#bySlot[key] + 1] = it
        end
    end
    for key, list in pairs(bySlot) do
        table.sort(list, byRank)
        local slot = HB.slotByKey and HB.slotByKey[key]
        local count = slot and slot.inv and #slot.inv or 1
        local last
        for i, it in ipairs(list) do
            if i > count and it.rank ~= last then break end
            it.top = true
            last = it.rank
        end
    end
    return out
end

function G:OwnItems()
    if HB.off or not HB.Items then return {} end
    local title, chosen = self:Spec()
    if not chosen then return collect() end
    local now = GetTime and GetTime() or 0
    if cached and cached.title == title and now - cached.at < 2 then return cached.items end
    cached = { title = title, at = now, items = HB:WithList(title, collect) }
    return cached.items
end

function G:Me()
    local _, class = UnitClass("player")
    local me = pool[ME] or { key = ME, me = true }
    me.name = plain(UnitName("player")) or "?"
    me.class = class or "?"
    me.spec = (self:Spec())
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
    for i, it in ipairs(me.items) do list[i] = it.id .. "." .. it.rank .. (it.top and "b" or "") end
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
    for key, saved in pairs(self:Team().members) do
        if not pool[key] then
            list[#list + 1] = { key = key, name = saved.name, role = saved.role, class = saved.class, spec = saved.spec, items = saved.items, at = saved.at, offline = true }
        end
    end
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

function G:Share(players)
    local plan = self.Plan.Build(players or self:Players())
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
    if channel == "WHISPER" then return peers[key] ~= nil or invited[key] ~= nil or G:InTeam(key) end
    return false
end

local function firstName(name)
    return name:match("^(%S+)") or name
end

function G:Team()
    local db = self.db
    if not db then return { members = {}, off = {} } end
    if type(db.team) ~= "table" or type(db.team.members) ~= "table" then db.team = { members = {}, off = {} } end
    if type(db.team.off) ~= "table" then db.team.off = {} end
    return db.team
end

function G:InTeam(key)
    local db = self.db
    return db ~= nil and type(db.team) == "table" and type(db.team.members) == "table" and db.team.members[key] ~= nil
end

function G:TeamSize()
    local n = 0
    for _ in pairs(self:Team().members) do n = n + 1 end
    return n
end

function G:Live(key)
    local p = pool[key]
    return p ~= nil and not p.me and time() - p.at < STALE
end

function G:Online(name)
    local key = keyOf(name)
    if self:Live(key) then return true end
    if C_FriendList and C_FriendList.GetFriendInfo then
        local info = C_FriendList.GetFriendInfo(name)
        local connected = info and plain(info.connected)
        if connected ~= nil then return connected and true or false end
    end
    if IsInGuild and IsInGuild() and GetNumGuildMembers and GetGuildRosterInfo then
        for i = 1, math.min(GetNumGuildMembers() or 0, 1000) do
            local member, _, _, _, _, _, _, _, online = GetGuildRosterInfo(i)
            member = plain(member)
            if member and keyOf(member) == key then return plain(online) and true or false end
        end
    end
    return nil
end

function G:TeamList()
    local team = self:Team()
    local me = self:Me()
    local list = { { key = me.key, name = me.name, role = me.role, class = me.class, spec = me.spec, items = me.items, me = true, live = true, plays = true } }
    for key, saved in pairs(team.members) do
        local live = self:Live(key)
        local p = live and pool[key] or saved
        local off = team.off[key]
        local plays = live
        if off ~= nil then plays = not off end
        list[#list + 1] = { key = key, name = p.name, role = p.role, class = p.class, spec = p.spec, items = p.items, live = live, plays = plays, at = p.at }
    end
    table.sort(list, function(a, b)
        if a.me ~= b.me then return a.me == true end
        if a.live ~= b.live then return a.live == true end
        return a.name < b.name
    end)
    return list
end

local function roster(skip)
    local chunks, names, size = {}, {}, 0
    for key, p in pairs(G:Team().members) do
        if key ~= skip then
            if size + #p.name + 1 > 200 then
                chunks[#chunks + 1] = table.concat(names, ",")
                names, size = {}, 0
            end
            names[#names + 1] = p.name
            size = size + #p.name + 1
        end
    end
    chunks[#chunks + 1] = table.concat(names, ",")
    return chunks
end

function G:TeamAnnounce()
    for key, p in pairs(self:Team().members) do
        if self:Live(key) then
            owed[key] = true
            for _, names in ipairs(roster(key)) do send("T;" .. token .. ";" .. names, "WHISPER", p.name) end
        end
    end
end

function G:TeamAdd(p)
    local team = self:Team()
    if not p or p.me or not p.key or team.members[p.key] or self:TeamSize() >= MAX_TEAM then return false end
    team.members[p.key] = { key = p.key, name = p.name, role = p.role, class = p.class, spec = p.spec, items = p.items, at = p.at }
    return true
end

function G:TeamAddPool()
    local added = 0
    for key, p in pairs(pool) do
        if not p.me and self:TeamAdd(p) then
            added = added + 1
            if not peers[key] then peers[key] = p.name end
        end
    end
    if added > 0 then
        self:TeamAnnounce()
        self:Start()
    end
    G.Print(L["Added %d players to the team."]:format(added))
    self:Changed()
end

function G:TeamMerge(sender, names)
    local team = self:Team()
    local mine = plain(UnitName("player"))
    local fresh = {}
    local list = { sender }
    for name in (names or ""):gmatch("[^,]+") do list[#list + 1] = name end
    for _, name in ipairs(list) do
        local key = keyOf(name)
        if #name <= 40 and not name:find("[|;~#]") and not team.members[key] and (name == sender or firstName(name) ~= mine) and self:TeamSize() < MAX_TEAM then
            local known = pool[key]
            team.members[key] = { key = key, name = name, role = known and known.role or "DPS", class = known and known.class or "?", spec = known and known.spec or "?", items = known and known.items or {}, at = known and known.at or 0 }
            fresh[#fresh + 1] = name
        end
    end
    for _, name in ipairs(fresh) do
        if name ~= sender and self:Online(name) then self:SendTo(name) end
    end
    self:Start()
    self:Changed()
end

function G:TeamJoin(sender, names)
    self:TeamMerge(sender, names)
    peers[keyOf(sender)] = sender
    self:SendTo(sender)
    self:Changed()
end

function G:TeamPing(manual)
    for key, p in pairs(self:Team().members) do
        if not self:Live(key) then
            local online = self:Online(p.name)
            if online or (manual and online == nil) then self:SendTo(p.name) end
        end
    end
    if manual then self:Start() end
end

function G:TeamRemove(key)
    local team = self:Team()
    local p = team.members[key]
    if not p then return end
    if self:Live(key) then send("X;" .. token, "WHISPER", p.name) end
    team.members[key] = nil
    team.off[key] = nil
    self:Changed()
end

function G:TeamLeave()
    for key in pairs(self:Team().members) do self:TeamRemove(key) end
    self.db.team = nil
    self:Changed()
end

function G:TeamToggle(key)
    local team = self:Team()
    if not team.members[key] then return end
    local plays = self:Live(key)
    if team.off[key] ~= nil then plays = not team.off[key] end
    team.off[key] = plays
    if team.off[key] == not self:Live(key) then team.off[key] = nil end
    self:Changed()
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

function handlers.T(key, sender, channel, names)
    if channel ~= "WHISPER" then return end
    if G:InTeam(key) then
        G:TeamMerge(sender, names)
        return
    end
    local now = time()
    local offer = offered[key]
    if not offer or now - offer.at > 120 then
        offer = { sender = sender, names = "", at = now }
        offered[key] = offer
    end
    if #offer.names < 1000 then offer.names = offer.names .. "," .. (names or "") end
    if asked[key] and now - asked[key] < 60 then return end
    asked[key] = now
    StaticPopup_Show("ONLYBIS_GROUPS_TEAM", sender, nil, offer)
end

function handlers.X(key, sender, channel)
    if channel ~= "WHISPER" or not G:InTeam(key) then return end
    local team = G:Team()
    team.members[key] = nil
    team.off[key] = nil
    G:Changed()
end

function handlers.N(key, sender, channel, role, class, spec, part, total, body)
    if not allowed(key, channel) or not G.ROLE_NAMES[role or ""] then return end
    local text = assemble(key, "N", part, total, body or "")
    if not text then return end
    if channel == "WHISPER" and (not peers[key] or owed[key]) then
        peers[key] = sender
        invited[key] = nil
        owed[key] = nil
        G:SendTo(sender)
    end
    local items = {}
    for id, rank, top in text:gmatch("(%d+)%.(%d)(b?)") do
        id, rank = tonumber(id), tonumber(rank)
        if #items < MAX_ITEMS and G:Source(id) then items[#items + 1] = { id = id, rank = rank, top = top == "b" or nil } end
    end
    local known = pool[key]
    if known and known.via == "WHISPER" and channel == "GUILD" then channel = "WHISPER" end
    pool[key] = { key = key, name = sender, role = role, class = (class or "?"):sub(1, 12), spec = (spec or "?"):sub(1, 40), items = items, at = time(), via = channel }
    if G:InTeam(key) then
        local p = pool[key]
        G:Team().members[key] = { key = key, name = p.name, role = p.role, class = p.class, spec = p.spec, items = p.items, at = p.at }
    end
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
    for key in pairs(peers) do
        if not pool[key] and not invited[key] then
            peers[key] = nil
            changed = true
        end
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
        G:TeamPing()
        if G:Active() then
            G:Broadcast()
        elseif not next(invited) and G:TeamSize() == 0 then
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

function G:Save()
    if not self.db then return end
    self.db.session = nil
    if not self:Active() then return end
    local saved = { at = time(), guild = self.guild or nil, peers = {}, pool = {}, shared = self.shared }
    for key, name in pairs(peers) do saved.peers[key] = name end
    for key, p in pairs(pool) do
        if not p.me then saved.pool[key] = p end
    end
    self.db.session = saved
end

function G:Resume()
    local saved = self.db and self.db.session
    if not saved then return false end
    self.db.session = nil
    if type(saved) ~= "table" or type(saved.at) ~= "number" or time() - saved.at > RESUME then return false end
    for key, name in pairs(type(saved.peers) == "table" and saved.peers or {}) do
        if type(key) == "string" and type(name) == "string" then peers[key] = name end
    end
    for key, p in pairs(type(saved.pool) == "table" and saved.pool or {}) do
        if type(p) == "table" and type(p.name) == "string" and type(p.items) == "table" and type(p.at) == "number" and G.ROLE_NAMES[p.role or ""] then
            pool[key] = p
        end
    end
    if type(saved.shared) == "table" and type(saved.shared.groups) == "table" and type(saved.shared.from) == "string" then self.shared = saved.shared end
    if saved.guild and IsInGuild and IsInGuild() then self.guild = true end
    if not self:Active() then
        wipe(pool)
        self.shared = nil
        return false
    end
    self:Prune()
    self:Start()
    C_Timer.After(4, function()
        if not G:Active() then return end
        if G.guild then send("H;" .. token, "GUILD") end
        G:Broadcast(true)
    end)
    self:Changed()
    return true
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

StaticPopupDialogs["ONLYBIS_GROUPS_TEAM"] = {
    text = L["%s invites you to a farm team. Team members share their open Only BiS items with each other whenever they are online, until you leave the team. Join?"],
    button1 = L["Yes"],
    button2 = L["No"],
    OnAccept = function(self, data)
        data = data or self.data
        G:TeamJoin(data.sender, data.names)
    end,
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
        G:Resume()
        if G:TeamSize() > 0 then
            G:Start()
            C_Timer.After(8, function() G:TeamPing() end)
        end
    elseif event == "PLAYER_LOGOUT" then
        G:Save()
        if G:Active() then sendAll("B;" .. token) end
    end
end)

SLASH_ONLYBISGROUPS1 = "/bisgroups"
SLASH_ONLYBISGROUPS2 = "/bisgroup"
SlashCmdList["ONLYBISGROUPS"] = function()
    G.Window:Toggle()
end

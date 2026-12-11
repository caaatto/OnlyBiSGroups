local _, G = ...

local Plan = {}
G.Plan = Plan

local WEIGHT = { 4, 2, 1, 1 }
local CAPACITY = { TANK = 1, HEAL = 1, DPS = 3 }
local ORDER = { TANK = 1, HEAL = 2, DPS = 3 }
local SIZE = 5

local function prepare(players)
    local list = {}
    for _, p in ipairs(players) do
        local q = { key = p.key, name = p.name, role = p.role, class = p.class, spec = p.spec, me = p.me, want = {}, dungeons = {}, count = 0 }
        for _, it in ipairs(p.items or {}) do
            local dungeon, boss = G:Source(it.id)
            if dungeon and not q.want[it.id] then
                q.want[it.id] = { rank = it.rank, dungeon = dungeon, boss = boss }
                q.dungeons[dungeon] = true
                q.count = q.count + 1
            end
        end
        list[#list + 1] = q
    end
    table.sort(list, function(a, b)
        if ORDER[a.role] ~= ORDER[b.role] then return ORDER[a.role] < ORDER[b.role] end
        if a.count ~= b.count then return a.count > b.count end
        return a.name < b.name
    end)
    for i, q in ipairs(list) do q.index = i end
    return list
end

local function pairCost(a, b)
    local conflict, shared = 0, 0
    for id, wa in pairs(a.want) do
        local wb = b.want[id]
        if wb then conflict = conflict + math.max(WEIGHT[wa.rank] or 1, WEIGHT[wb.rank] or 1) end
    end
    for dungeon in pairs(a.dungeons) do
        if b.dungeons[dungeon] then shared = shared + 1 end
    end
    return conflict * 10 - shared
end

local function matrix(list)
    local cost = {}
    for i = 1, #list do cost[i] = {} end
    for i = 1, #list do
        cost[i][i] = 0
        for j = i + 1, #list do
            local c = pairCost(list[i], list[j])
            cost[i][j], cost[j][i] = c, c
        end
    end
    return cost
end

local function delta(cost, p, group, skip)
    local sum = 0
    for _, m in ipairs(group.members) do
        if m ~= skip then sum = sum + cost[p.index][m.index] end
    end
    return sum
end

local function place(cost, groups, p, slot)
    local best, bestCost
    for _, group in ipairs(groups) do
        local free = slot and group.used[slot] < CAPACITY[slot] or not slot and #group.members < SIZE
        if free then
            local c = delta(cost, p, group)
            if not best or c < bestCost or (c == bestCost and #group.members < #best.members) then
                best, bestCost = group, c
            end
        end
    end
    if not best then return false end
    p.slot = slot or "FLEX"
    p.flex = slot == nil or nil
    best.members[#best.members + 1] = p
    if slot then best.used[slot] = best.used[slot] + 1 end
    return true
end

local function improve(cost, groups)
    for _ = 1, 30 do
        local swapped = false
        for i = 1, #groups do
            for j = i + 1, #groups do
                local a, b = groups[i], groups[j]
                for x, p in ipairs(a.members) do
                    for y, q in ipairs(b.members) do
                        if p.slot == q.slot then
                            local change = delta(cost, q, a, p) + delta(cost, p, b, q) - delta(cost, p, a, p) - delta(cost, q, b, q)
                            if change < 0 then
                                a.members[x], b.members[y] = q, p
                                p, swapped = q, true
                            end
                        end
                    end
                end
            end
        end
        if not swapped then return end
    end
end

local function describe(group)
    local wishes, dungeons, byName = {}, {}, {}
    for _, p in ipairs(group.members) do
        for id, w in pairs(p.want) do
            wishes[id] = wishes[id] or { id = id, players = {} }
            wishes[id].players[#wishes[id].players + 1] = p
            local d = byName[w.dungeon]
            if not d then
                d = { name = w.dungeon, players = 0, items = 0, rows = {}, seen = {} }
                byName[w.dungeon] = d
                dungeons[#dungeons + 1] = d
            end
            local row = d.seen[p]
            if not row then
                row = { player = p, items = {} }
                d.seen[p] = row
                d.rows[#d.rows + 1] = row
                d.players = d.players + 1
            end
            row.items[#row.items + 1] = { id = id, rank = w.rank, boss = w.boss }
            d.items = d.items + 1
        end
    end
    group.conflicts = {}
    for _, wish in pairs(wishes) do
        if #wish.players > 1 then group.conflicts[#group.conflicts + 1] = wish end
    end
    table.sort(group.conflicts, function(a, b) return a.id < b.id end)
    for _, d in ipairs(dungeons) do
        d.seen = nil
        table.sort(d.rows, function(a, b) return a.player.index < b.player.index end)
        for _, row in ipairs(d.rows) do
            table.sort(row.items, function(a, b)
                if a.rank ~= b.rank then return a.rank < b.rank end
                return a.id < b.id
            end)
        end
    end
    table.sort(dungeons, function(a, b)
        if a.players ~= b.players then return a.players > b.players end
        if a.items ~= b.items then return a.items > b.items end
        return a.name < b.name
    end)
    group.dungeons = dungeons
    table.sort(group.members, function(a, b) return a.index < b.index end)
    group.missing = { TANK = group.used.TANK == 0, HEAL = group.used.HEAL == 0, DPS = CAPACITY.DPS - group.used.DPS }
    for _, p in ipairs(group.members) do
        if p.flex then group.missing.DPS = math.max(0, group.missing.DPS - 1) end
    end
end

local function byRank(a, b)
    if a.rank ~= b.rank then return a.rank < b.rank end
    return a.id < b.id
end

function Plan.Dungeons(players)
    local list = prepare(players)
    local byName, all = {}, {}
    for _, p in ipairs(list) do
        for id, w in pairs(p.want) do
            local d = byName[w.dungeon]
            if not d then
                d = { name = w.dungeon, candidates = {}, seen = {} }
                byName[w.dungeon] = d
                all[#all + 1] = d
            end
            local row = d.seen[p]
            if not row then
                row = { player = p, items = {}, score = 0 }
                d.seen[p] = row
                d.candidates[#d.candidates + 1] = row
            end
            row.items[#row.items + 1] = { id = id, rank = w.rank, boss = w.boss }
            row.score = row.score + (WEIGHT[w.rank] or 1)
        end
    end
    local out = {}
    for _, d in ipairs(all) do
        table.sort(d.candidates, function(a, b)
            if a.score ~= b.score then return a.score > b.score end
            return a.player.index < b.player.index
        end)
        local used = { TANK = 0, HEAL = 0, DPS = 0 }
        local wishes = {}
        d.rows, d.others, d.items, d.score, d.contested = {}, {}, 0, 0, {}
        for _, row in ipairs(d.candidates) do
            local role = row.player.role
            if used[role] < CAPACITY[role] then
                used[role] = used[role] + 1
                d.rows[#d.rows + 1] = row
                d.items = d.items + #row.items
                d.score = d.score + row.score
                table.sort(row.items, byRank)
                for _, it in ipairs(row.items) do
                    local wish = wishes[it.id]
                    if not wish then
                        wish = { id = it.id, rank = it.rank, players = {} }
                        wishes[it.id] = wish
                    end
                    wish.rank = math.min(wish.rank, it.rank)
                    wish.players[#wish.players + 1] = row.player
                end
            else
                d.others[#d.others + 1] = row.player
            end
        end
        for _, wish in pairs(wishes) do
            if #wish.players > 1 then d.contested[#d.contested + 1] = wish end
        end
        table.sort(d.contested, byRank)
        table.sort(d.rows, function(a, b) return a.player.index < b.player.index end)
        table.sort(d.others, function(a, b) return a.index < b.index end)
        d.players = #d.candidates
        d.missing = { TANK = used.TANK == 0, HEAL = used.HEAL == 0, DPS = CAPACITY.DPS - used.DPS }
        d.candidates, d.seen = nil, nil
        if d.players > 1 then out[#out + 1] = d end
    end
    table.sort(out, function(a, b)
        if a.score ~= b.score then return a.score > b.score end
        if a.players ~= b.players then return a.players > b.players end
        return a.name < b.name
    end)
    return { dungeons = out, players = #list }
end

function Plan.Group(players)
    local list = prepare(players)
    local byName, dungeons = {}, {}
    for _, p in ipairs(list) do
        for id, w in pairs(p.want) do
            local d = byName[w.dungeon]
            if not d then
                d = { name = w.dungeon, bosses = {}, byBoss = {}, seen = {}, players = 0, items = 0, score = 0 }
                byName[w.dungeon] = d
                dungeons[#dungeons + 1] = d
            end
            if not d.seen[p] then
                d.seen[p] = true
                d.players = d.players + 1
            end
            local boss = d.byBoss[w.boss]
            if not boss then
                boss = { name = w.boss, items = {}, byID = {}, score = 0 }
                d.byBoss[w.boss] = boss
                d.bosses[#d.bosses + 1] = boss
            end
            local item = boss.byID[id]
            if not item then
                item = { id = id, rank = w.rank, players = {} }
                boss.byID[id] = item
                boss.items[#boss.items + 1] = item
                d.items = d.items + 1
            end
            item.rank = math.min(item.rank, w.rank)
            item.players[#item.players + 1] = { player = p, rank = w.rank }
            boss.score = boss.score + (WEIGHT[w.rank] or 1)
            d.score = d.score + (WEIGHT[w.rank] or 1)
        end
    end
    for _, d in ipairs(dungeons) do
        for _, boss in ipairs(d.bosses) do
            table.sort(boss.items, byRank)
            for _, item in ipairs(boss.items) do
                table.sort(item.players, function(a, b)
                    if a.rank ~= b.rank then return a.rank < b.rank end
                    return a.player.index < b.player.index
                end)
            end
            boss.byID = nil
        end
        table.sort(d.bosses, function(a, b)
            if a.score ~= b.score then return a.score > b.score end
            return a.name < b.name
        end)
        d.byBoss, d.seen = nil, nil
    end
    table.sort(dungeons, function(a, b)
        if a.players ~= b.players then return a.players > b.players end
        if a.score ~= b.score then return a.score > b.score end
        return a.name < b.name
    end)
    return { members = list, dungeons = dungeons }
end

function Plan.Build(players)
    local list = prepare(players)
    local cost = matrix(list)
    local groups, bench, left = {}, {}, {}
    for i = 1, math.max(1, math.ceil(#list / SIZE)) do
        groups[i] = { members = {}, used = { TANK = 0, HEAL = 0, DPS = 0 } }
    end
    for _, p in ipairs(list) do
        if not place(cost, groups, p, p.role) then left[#left + 1] = p end
    end
    for _, p in ipairs(left) do
        if not place(cost, groups, p, nil) then bench[#bench + 1] = p end
    end
    improve(cost, groups)
    local out = {}
    for _, group in ipairs(groups) do
        if #group.members > 0 then
            describe(group)
            out[#out + 1] = group
        end
    end
    return { groups = out, bench = bench, players = #list }
end

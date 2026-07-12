-- gp-phone server: assigns each player a phone number, stores contacts and
-- threaded messages as JSON, relays texts between players, and moves money via
-- gp-economy for bank transfers. No database — one JSON file, keyed by the same
-- stable identity the rest of the framework uses.

local SAVE_FILE = 'phones.json'

-- phones[ownerKey] = {
--   number  = "555-0142",
--   contacts = { { name = "Mike", number = "555-9931" }, ... },
--   threads  = { ["555-9931"] = { { out = true, text = "hi", t = 1720000000 }, ... } },
--   unread   = { ["555-9931"] = 2 },
-- }
local phones = json.decode(LoadResourceFile(GetCurrentResourceName(), SAVE_FILE) or '{}') or {}

-- Live lookup tables (rebuilt from `phones` + online players)
local numberOwner = {}   -- "555-0142" -> ownerKey        (every known number)
local numberToSrc = {}   -- "555-0142" -> src             (online only)
local srcToNumber = {}   -- src        -> "555-0142"       (online only)

for owner, rec in pairs(phones) do
    if type(rec) == 'table' and rec.number then
        numberOwner[rec.number] = owner
    end
end

-- ---------------------------------------------------------------------------
-- Identity (same scheme as gp-economy / gp-appearance)
-- ---------------------------------------------------------------------------

local function primaryIdOf(src)
    local ids = GetPlayerIdentifiers(src)
    for _, prefix in ipairs({ 'license:', 'fivem:', 'discord:' }) do
        for _, id in ipairs(ids) do
            if id:sub(1, #prefix) == prefix then return id end
        end
    end
    return 'name:' .. (GetPlayerName(src) or 'unknown')
end

local function keyFor(src)
    local primary = primaryIdOf(src)
    if phones[primary] == nil then
        local candidates = GetPlayerIdentifiers(src)
        candidates[#candidates + 1] = 'name:' .. (GetPlayerName(src) or 'unknown')
        for _, key in ipairs(candidates) do
            if phones[key] ~= nil then
                phones[primary], phones[key] = phones[key], nil
                if phones[primary].number then numberOwner[phones[primary].number] = primary end
                break
            end
        end
    end
    return primary
end

local function save()
    SaveResourceFile(GetCurrentResourceName(), SAVE_FILE, json.encode(phones), -1)
end

-- ---------------------------------------------------------------------------
-- Number assignment
-- ---------------------------------------------------------------------------

local function generateNumber()
    for _ = 1, 200 do
        local candidate = ('%s-%04d'):format(Config.NumberPrefix, math.random(0, 9999))
        if not numberOwner[candidate] then return candidate end
    end
    -- Absurdly unlucky (or the pool is full) — fall back to a longer number
    return ('%s-%06d'):format(Config.NumberPrefix, math.random(0, 999999))
end

-- Returns the player's record, creating it (with a fresh number) on first use.
local function recordFor(src)
    local key = keyFor(src)
    local rec = phones[key]
    if not rec then
        rec = { number = generateNumber(), contacts = {}, threads = {}, unread = {} }
        phones[key] = rec
        numberOwner[rec.number] = key
        save()
    end
    rec.contacts = rec.contacts or {}
    rec.threads  = rec.threads or {}
    rec.unread   = rec.unread or {}
    numberToSrc[rec.number] = src
    srcToNumber[src] = rec.number
    return rec, key
end

AddEventHandler('playerDropped', function()
    local src = source
    local number = srcToNumber[src]
    if number then numberToSrc[number] = nil end
    srcToNumber[src] = nil
end)

-- ---------------------------------------------------------------------------
-- Building payloads for the client
-- ---------------------------------------------------------------------------

local function nameForNumber(rec, number)
    for _, c in ipairs(rec.contacts) do
        if c.number == number then return c.name end
    end
    return number
end

-- Compact conversation list: newest first, with a preview and unread count.
local function threadSummaries(rec)
    local list = {}
    for other, msgs in pairs(rec.threads) do
        local last = msgs[#msgs]
        list[#list + 1] = {
            number  = other,
            name    = nameForNumber(rec, other),
            preview = last and last.text or '',
            t       = last and last.t or 0,
            unread  = rec.unread[other] or 0,
        }
    end
    table.sort(list, function(a, b) return a.t > b.t end)
    return list
end

local function pushData(src, rec)
    TriggerClientEvent('gp-phone:data', src, {
        number   = rec.number,
        contacts = rec.contacts,
        threads  = threadSummaries(rec),
    })
end

-- ---------------------------------------------------------------------------
-- Events
-- ---------------------------------------------------------------------------

RegisterNetEvent('gp-phone:sync', function()
    local src = source
    local rec = recordFor(src)
    pushData(src, rec)
end)

RegisterNetEvent('gp-phone:openThread', function(other)
    local src = source
    if type(other) ~= 'string' then return end
    local rec = recordFor(src)
    rec.unread[other] = nil                     -- opening a thread clears its badge
    save()
    TriggerClientEvent('gp-phone:thread', src, other, nameForNumber(rec, other), rec.threads[other] or {})
end)

RegisterNetEvent('gp-phone:send', function(other, text)
    local src = source
    if type(other) ~= 'string' or type(text) ~= 'string' then return end
    text = text:gsub('%s+$', ''):sub(1, 250)
    other = other:gsub('%s', '')
    if text == '' then return end

    local rec, key = recordFor(src)
    local targetOwner = numberOwner[other]
    if not targetOwner or other == rec.number then
        TriggerClientEvent('gp-phone:toast', src, '~r~No phone answers at ' .. other)
        return
    end

    local now = os.time()
    rec.threads[other] = rec.threads[other] or {}
    rec.threads[other][#rec.threads[other] + 1] = { out = true, text = text, t = now }

    local target = phones[targetOwner]
    target.threads = target.threads or {}
    target.unread  = target.unread or {}
    target.threads[rec.number] = target.threads[rec.number] or {}
    target.threads[rec.number][#target.threads[rec.number] + 1] = { out = false, text = text, t = now }
    target.unread[rec.number] = (target.unread[rec.number] or 0) + 1

    save()

    -- Update the sender's open thread
    TriggerClientEvent('gp-phone:thread', src, other, nameForNumber(rec, other), rec.threads[other])
    pushData(src, rec)

    -- Live-deliver to the recipient if they're online
    local targetSrc = numberToSrc[other]
    if targetSrc then
        TriggerClientEvent('gp-phone:incoming', targetSrc,
            nameForNumber(target, rec.number), rec.number, text)
        pushData(targetSrc, target)
    end
end)

RegisterNetEvent('gp-phone:addContact', function(name, number)
    local src = source
    if type(name) ~= 'string' or type(number) ~= 'string' then return end
    name = name:gsub('%s+$', ''):sub(1, 24)
    number = number:gsub('%s', ''):sub(1, 16)
    if name == '' or number == '' then return end

    local rec = recordFor(src)
    for _, c in ipairs(rec.contacts) do
        if c.number == number then c.name = name; save(); pushData(src, rec); return end
    end
    rec.contacts[#rec.contacts + 1] = { name = name, number = number }
    table.sort(rec.contacts, function(a, b) return a.name:lower() < b.name:lower() end)
    save()
    pushData(src, rec)
end)

RegisterNetEvent('gp-phone:delContact', function(number)
    local src = source
    if type(number) ~= 'string' then return end
    local rec = recordFor(src)
    for i, c in ipairs(rec.contacts) do
        if c.number == number then table.remove(rec.contacts, i); break end
    end
    save()
    pushData(src, rec)
end)

-- Bank transfer: move cash between two players via gp-economy. The recipient
-- must be online (economy balances are keyed to a live player source).
RegisterNetEvent('gp-phone:transfer', function(other, amount)
    local src = source
    other = type(other) == 'string' and other:gsub('%s', '') or ''
    amount = math.floor(tonumber(amount) or 0)
    if amount <= 0 then return end

    local rec = recordFor(src)
    if other == rec.number then
        TriggerClientEvent('gp-phone:toast', src, '~r~You can\'t send money to yourself.')
        return
    end

    local targetSrc = numberToSrc[other]
    if not targetSrc then
        TriggerClientEvent('gp-phone:toast', src, '~r~That person must be online to receive money.')
        return
    end

    local ok, balance = pcall(function() return exports['gp-economy']:GetBalance(src) end)
    if not ok or (balance or 0) < amount then
        TriggerClientEvent('gp-phone:toast', src, '~r~Not enough cash.')
        return
    end

    exports['gp-economy']:AddMoney(src, -amount, 'transfer')
    exports['gp-economy']:AddMoney(targetSrc, amount, 'from ' .. rec.number)
    TriggerClientEvent('gp-phone:toast', src, ('~g~Sent $%d to %s'):format(amount, other))
    TriggerClientEvent('gp-phone:toast', targetSrc, ('~g~Received $%d from %s'):format(amount, rec.number))
end)

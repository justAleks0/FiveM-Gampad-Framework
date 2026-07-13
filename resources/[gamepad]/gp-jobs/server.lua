-- gp-jobs server: employment registry + recurring paychecks.
-- Employed players earn their job's rate; everyone else gets flat state
-- support. Actual cash is handled by gp-economy — we only decide amounts.

local JOBS_FILE = 'jobs.json'
local jobs = json.decode(LoadResourceFile(GetCurrentResourceName(), JOBS_FILE) or '{}') or {}

-- Stable identity, matching gamepad-core / gp-economy: license/fivem/discord,
-- else the player NAME (never ip:, which changes between networks).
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
    if jobs[primary] == nil then
        local candidates = GetPlayerIdentifiers(src)
        candidates[#candidates + 1] = 'name:' .. (GetPlayerName(src) or 'unknown')
        for _, key in ipairs(candidates) do
            if jobs[key] ~= nil then
                jobs[primary], jobs[key] = jobs[key], nil
                break
            end
        end
    end
    return primary
end

local function save()
    SaveResourceFile(GetCurrentResourceName(), JOBS_FILE, json.encode(jobs), -1)
end

-- The job KEY a player holds, or nil if unemployed (or their job was removed
-- from Config.Jobs since it was assigned).
local function getJob(src)
    local key = jobs[keyFor(src)]
    if key and Config.Jobs[key] then return key end
    return nil
end

local function setJob(src, jobKey)
    if jobKey ~= nil and not Config.Jobs[jobKey] then
        print(('[gp-jobs] refused to set unknown job "%s"'):format(tostring(jobKey)))
        return false
    end
    jobs[keyFor(src)] = jobKey  -- nil clears the entry back to unemployed
    save()
    return true
end

exports('GetJob', getJob)
exports('SetJob', setJob)
exports('GetJobInfo', function(src)
    local key = getJob(src)
    return key and Config.Jobs[key] or nil
end)

-- One paycheck for one player: job rate if employed, state support otherwise.
local function payOne(src)
    local key = getJob(src)
    local amount, reason
    if key then
        local job = Config.Jobs[key]
        amount, reason = job.pay or 0, 'Paycheck: ' .. (job.label or key)
    else
        amount, reason = Config.Unemployment, 'State support'
    end
    if amount and amount > 0 then
        exports['gp-economy']:AddMoney(src, amount, reason)
    end
end

CreateThread(function()
    while true do
        Wait(Config.PaycheckInterval)
        for _, src in ipairs(GetPlayers()) do
            payOne(tonumber(src))
        end
    end
end)

-- Testing helper (server console only): setjob <playerId> <jobKey|clear>
RegisterCommand('setjob', function(source, args)
    if source ~= 0 then return end
    local target = tonumber(args[1])
    local jobKey = args[2]
    if not target then
        print('usage: setjob <playerId> <jobKey|clear>')
        return
    end
    if jobKey == nil or jobKey == 'clear' or jobKey == 'none' then
        setJob(target, nil)
        print(('[gp-jobs] player %d is now unemployed'):format(target))
    elseif setJob(target, jobKey) then
        print(('[gp-jobs] player %d is now %s'):format(target, jobKey))
    end
end, true)

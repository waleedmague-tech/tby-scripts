-- Server-only, resource-scoped, source-bound, expiring one-use tickets.
-- No network event exposes ticket creation/validation to clients.
local tickets, slots, sequence = {}, {}, 0

local function remove(token)
    local row = tickets[token]
    if not row then
        return false
    end
    if slots[row.resource] and slots[row.resource][row.slot] == token then
        slots[row.resource][row.slot] = nil
        if next(slots[row.resource]) == nil then
            slots[row.resource] = nil
        end
    end
    tickets[token] = nil
    return true
end

local function caller()
    local name = GetInvokingResource()
    assert(type(name) == "string" and name ~= "", "TBY ticket APIs are only available to server resources.")
    return name
end

exports("CreateTicket", function(src, purpose, lifetimeMs)
    local resource = caller()
    assert(type(src) == "number" and src > 0 and src % 1 == 0, "Invalid ticket player source.")
    assert(type(purpose) == "string" and #purpose > 0 and #purpose <= 80, "Invalid ticket purpose.")
    assert(
        type(lifetimeMs) == "number" and lifetimeMs >= 100 and lifetimeMs <= 120000,
        "Ticket lifetime must be 100..120000ms."
    )
    local slot = tostring(src) .. ":" .. purpose
    local previous = slots[resource] and slots[resource][slot]
    if previous then
        remove(previous)
    end
    sequence = sequence + 1
    local token = ("%x-%x-%x-%x"):format(
        GetGameTimer(),
        sequence,
        math.random(0, 0x7fffffff),
        math.random(0, 0x7fffffff)
    )
    tickets[token] = {
        resource = resource,
        source = src,
        purpose = purpose,
        slot = slot,
        created = GetGameTimer(),
        lifetime = lifetimeMs,
    }
    slots[resource] = slots[resource] or {}
    slots[resource][slot] = token
    return token
end)

exports("ConsumeTicket", function(src, token, purpose)
    local resource = caller()
    if type(token) ~= "string" then
        return false
    end
    local row = tickets[token]
    if not row or row.resource ~= resource or row.source ~= src or row.purpose ~= purpose then
        return false
    end
    local age = GetGameTimer() - row.created
    remove(token)
    return age >= 0 and age <= row.lifetime
end)

exports("RevokeTicket", function(token)
    local resource = caller()
    local row = type(token) == "string" and tickets[token]
    if not row or row.resource ~= resource then
        return false
    end
    return remove(token)
end)

AddEventHandler("playerDropped", function()
    local src = source
    for token, row in pairs(tickets) do
        if row.source == src then
            remove(token)
        end
    end
end)

AddEventHandler("onResourceStop", function(name)
    for token, row in pairs(tickets) do
        if row.resource == name then
            remove(token)
        end
    end
end)

CreateThread(function()
    while true do
        Wait(30000)
        local now = GetGameTimer()
        for token, row in pairs(tickets) do
            local age = now - row.created
            if age < 0 or age > row.lifetime then
                remove(token)
            end
        end
    end
end)

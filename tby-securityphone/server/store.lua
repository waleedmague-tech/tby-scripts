SecurityStore = {}
local S, L, C = SecurityStore, SecurityLogic, SecurityConfig
local locks = {}

function S.new()
    return {
        name = 'Executive Protection', level = 1, balance = C.initialBalance, reputation = 0,
        nextId = 0, guards = {}, fleet = {}, ledger = {}, reports = {}, saved = {},
        formation = 1, custom = { label = 'Custom', pattern = 'paired', width = 2.5, depth = 3.0 },
        settings = { motion = true, alerts = true }, upgrades = {}, nextContract = 0
    }
end

function S.report(agency, kind, label)
    L.record(agency.reports, { at = os.time(), kind = kind, label = label })
end

function S.refresh(agency, now)
    local changed = false
    for _, g in ipairs(agency.guards) do
        if g.trainingUntil and g.trainingUntil > 0 and g.trainingUntil <= now then
            g[g.course] = math.min(100, (g[g.course] or 0) + 8)
            g.trainingUntil, g.course = nil, nil
            g.xp = g.xp + 35
            S.report(agency, 'Training', g.name .. ' completed training.')
            changed = true
        end
    end
    return changed
end

function S.lock(citizen, fn)
    if locks[citizen] then return nil, 'Another agency operation is in progress.' end
    locks[citizen] = true
    local ok, result, reason = xpcall(fn, debug.traceback)
    locks[citizen] = nil
    if not ok then
        print(('[tby-securityphone] %s'):format(result))
        return nil, 'Agency storage is unavailable. Check the server log.'
    end
    return result, reason
end

function S.load(citizen)
    local row = MySQL.single.await('SELECT revision, agency FROM tby_security_agencies WHERE citizenid = ?', { citizen })
    if not row then
        MySQL.update.await('INSERT IGNORE INTO tby_security_agencies (citizenid, agency) VALUES (?, ?)',
            { citizen, json.encode(S.new()) })
        row = MySQL.single.await('SELECT revision, agency FROM tby_security_agencies WHERE citizenid = ?', { citizen })
    end
    assert(row, 'Could not initialize agency')
    local agency = json.decode(row.agency)
    assert(type(agency) == 'table', 'Invalid agency data')
    return agency, row.revision
end

function S.save(citizen, agency, revision)
    local count = MySQL.update.await(
        'UPDATE tby_security_agencies SET agency = ?, revision = revision + 1 WHERE citizenid = ? AND revision = ?',
        { json.encode(agency), citizen, revision })
    assert(count == 1, 'Agency revision conflict')
end

function S.guard(agency, id)
    if not L.index(id, 1000000000) then return end
    for _, g in ipairs(agency.guards) do if g.id == id and not g.dismissed then return g end end
end

function S.vehicle(agency, id)
    if not L.index(id, 1000000000) then return end
    for _, car in ipairs(agency.fleet) do if car.id == id then return car end end
end

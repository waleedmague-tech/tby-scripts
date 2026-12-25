local C, L, S, T = SecurityConfig, SecurityLogic, SecurityStore, SecurityTeams
local sessions, last, lastSnapshot, actions = {}, {}, {}, {}
local training = { combat = 'Defensive combat', driving = 'Driving', awareness = 'Awareness', discipline = 'Formation discipline' }
local upgrades = {
    medical = { label = 'Medical coverage', cost = 2500, min = 2 },
    training = { label = 'Training facilities', cost = 3500, min = 2 },
    dispatch = { label = 'Dispatch operations', cost = 2800, min = 2 },
    fleet = { label = 'Fleet maintenance', cost = 4300, min = 3 }
}

local function identity(source)
    local user = exports.qbx_core:GetPlayer(source)
    local data = user and user.PlayerData
    return data and data.citizenid, data
end

local function phone(source, slot, citizen, bind)
    if not L.index(slot, 65535) then return false end
    local item = exports.ox_inventory:GetSlot(source, slot)
    if not item or item.name ~= C.item or (item.count or 0) < 1 then return false end
    local metadata = item.metadata or {}
    if metadata.citizenid and metadata.citizenid ~= citizen then return false end
    if C.bindPhone and not metadata.citizenid then
        if not bind then return false end
        metadata.citizenid = citizen
        exports.ox_inventory:SetMetadata(source, slot, metadata)
    end
    return true
end

local function snapshot(source, agency)
    local now, team = os.time(), T.active[source]
    if team then team.fleet = agency.fleet end
    local data = {
        time = now, name = agency.name, level = agency.level, capacity = L.capacity(agency.level),
        balance = agency.balance, reputation = agency.reputation, personnel = {}, vehicles = {},
        ledger = agency.ledger, reports = agency.reports, settings = agency.settings, upgrades = agency.upgrades,
        upgradeCatalog = upgrades, levelPrice = C.upgradePrice[agency.level], saved = agency.saved,
        formation = agency.formation, custom = agency.custom, formations = C.formations,
        recruits = C.recruits, fleetCatalog = C.fleet, contracts = C.contracts, contract = agency.contract,
        nextContract = agency.nextContract, destinations = C.destinations, uniforms = C.uniforms, courses = training,
        depositAmounts = C.depositAmounts, recoveryPrice = C.recoveryPrice, trainingPrice = C.trainingPrice, specialties = C.specialties,
        deploymentFee = C.deploymentFee, fleetRepairPrice = C.fleetRepairPrice,
        reckless = team and team.reckless == true, prioritizeConvoy = team and team.prioritizeConvoy == true,
        active = team and #team.guards or 0, driver = team and team.driver, convoy = team and team.convoyCount or 0,
        status = team and team.status or 'Standby', dispatchAt = team and team.nextDispatch or 0,
        panicAt = team and team.panicUntil or 0,
        emergency = team and team.threat and team.threat.untilTime > now or false
    }
    for _, g in ipairs(agency.guards) do
        if not g.dismissed then
            local current = team and T.guard(team, g.id)
            local row = {}
            for k, v in pairs(g) do row[k] = v end
            local _, uniform, female = L.guardOutfit(g)
            row.uniform, row.female = uniform, female
            row.rank, row.level = L.rank(g.xp), math.min(10, 1 + math.floor(g.xp / 90))
            row.eligible = L.eligible(g, now)
            row.state = current and current.state or (g.deceased and 'Deceased')
                or ((g.recoveryUntil or 0) > now and 'Recovering')
                or ((g.trainingUntil or 0) > now and 'Training')
                or (g.offDuty and 'Off duty') or (g.unpaidSince and 'Unpaid') or 'Available'
            row.active = current ~= nil
            row.weaponReady = current and current.weaponReady == true or false
            row.health = current and DoesEntityExist(current.entity) and GetEntityHealth(current.entity) or nil
            row.armor = current and DoesEntityExist(current.entity) and GetPedArmour(current.entity) or nil
            data.personnel[#data.personnel + 1] = row
        end
    end
    for _, asset in ipairs(agency.fleet) do
        local spec = C.fleet[asset.spec]
        if spec then
            local row = { id = asset.id, label = spec.label, model = spec.model, condition = asset.condition }
            for _, entry in ipairs(team and team.cars or {}) do
                if entry.id == asset.id then
                    row.deployed = true
                    row.condition = DoesEntityExist(entry.entity) and math.floor(GetVehicleBodyHealth(entry.entity)) or 0
                end
            end
            data.vehicles[#data.vehicles + 1] = row
        end
    end
    return data
end

local function environment(ctx, source, citizen, agency, args)
    ctx.source, ctx.citizen, ctx.agency, ctx.args = source, citizen, agency, args
    ctx.team, ctx.now = T.active[source], os.time()
    ctx.guard = S.guard(agency, args.guard)
    ctx.active = ctx.guard and ctx.team and T.guard(ctx.team, ctx.guard.id)
    ctx.vehicle = S.vehicle(agency, args.vehicle)
    local ped = GetPlayerPed(source)
    ctx.ped = ped
    ctx.pos = GetEntityCoords(ped)
    return ctx
end

local function spend(ctx, price, label)
    if not L.spend(ctx.agency, price, label, ctx.now) then return nil, 'Agency balance is too low.' end
    return true
end

local function road(ctx)
    return T.road(ctx.source, ctx.pos, ctx.args.road)
end

function actions.recruit(ctx)
    local id = L.index(ctx.args.choice, #C.recruits)
    local spec = id and C.recruits[id]
    if not spec or ctx.agency.level < (spec.agency or 1) then return nil, 'Recruit unavailable.' end
    local employed = 0
    for _, guard in ipairs(ctx.agency.guards) do
        if not guard.dismissed and not guard.deceased then
            employed = employed + 1
            if guard.recruit == id then return nil, 'This recruit is already employed.' end
        end
    end
    if employed >= C.rosterLimit or #ctx.agency.guards >= 200 then return nil, 'Personnel capacity reached.' end
    local ok, err = spend(ctx, spec.price, 'Recruitment · ' .. spec.name)
    if not ok then return nil, err end
    local a = ctx.agency
    a.nextId = a.nextId + 1
    local g = { id = a.nextId, recruit = id, name = spec.name, model = spec.model, role = spec.role,
        trait = spec.trait, salary = spec.salary, combat = spec.combat, awareness = spec.awareness,
        discipline = spec.discipline, driving = spec.driving, xp = 0, loyalty = 50, hired = ctx.now,
        nextPay = ctx.now + C.salaryInterval, history = {} }
    a.guards[#a.guards + 1] = g
    S.report(a, 'Personnel', spec.name .. ' hired.')
    return true, spec.name .. ' hired.'
end

function actions.deploy(ctx)
    local candidates = {}
    local teamSize = ctx.team and #ctx.team.guards or 0
    local remaining = L.capacity(ctx.agency.level) - teamSize
    if remaining <= 0 then return nil, 'Active deployment capacity reached.' end
    if ctx.args.guard and not ctx.guard then return nil, 'Personnel record unavailable.' end
    for _, g in ipairs(ctx.agency.guards) do
        if #candidates < remaining and (not ctx.guard or ctx.guard.id == g.id)
            and L.eligible(g, ctx.now) and not (ctx.team and T.guard(ctx.team, g.id)) then
            candidates[#candidates + 1] = g
        end
    end
    if #candidates == 0 then return nil, 'No eligible guards to deploy.' end
    local price = ctx.agency.upgrades.dispatch and math.floor(C.deploymentFee * 0.75) or C.deploymentFee
    local ok, err = spend(ctx, price, 'Team deployment')
    if not ok then return nil, err end
    local destination = L.point(ctx.args.pickupPoint)
    if destination and L.distance(destination, ctx.pos) > 35 then destination = nil end
    local rollback, why, count = T.deploy(ctx.source, ctx.citizen, ctx.agency, candidates, road(ctx), destination,
        ctx.args.footPoints, ctx.args.dispatchPoints)
    if not rollback then return nil, why end
    ctx.rollback = rollback
    S.report(ctx.agency, 'Dispatch', ('%d guards dispatched.'):format(count))
    if count < #candidates then return true, ('Deployed %d of %d guards. The rest are still available.'):format(count, #candidates) end
    return true, 'Deployment requested.'
end

function actions.recall(ctx)
    if not ctx.team then return nil, 'No deployed team.' end
    if ctx.guard then
        if not ctx.active then return nil, 'Guard is already off duty.' end
        ctx.after = function() T.recall(ctx.team, ctx.guard.id) end
    elseif ctx.args.guard then
        return nil, 'Personnel record unavailable.'
    else
        ctx.after = function() T.clear(ctx.source) end
    end
    S.report(ctx.agency, 'Dispatch', ctx.guard and (ctx.guard.name .. ' recalled.') or 'Team recalled.')
    return true, 'Recall issued.'
end

function actions.dismiss(ctx)
    if not ctx.guard or ctx.active then return nil, 'Recall the guard before dismissal.' end
    ctx.guard.dismissed = ctx.now
    S.report(ctx.agency, 'Personnel', ctx.guard.name .. ' dismissed.')
    return true, 'Guard dismissed.'
end

function actions.duty(ctx)
    if not ctx.guard or ctx.active or ctx.guard.deceased then return nil, 'Recall the guard before changing duty.' end
    ctx.guard.offDuty = not ctx.guard.offDuty
    return true, ctx.guard.offDuty and 'Guard moved off duty.' or 'Guard returned to duty.'
end

local commands = { follow = true, hold = true, guard = true, protect = true, ready = true, board = true, holster = true, draw = true,
    nonlethal = true, standDown = true, regroup = true, leave = true, close = true, distance = true }
function actions.command(ctx)
    local mode = ctx.args.mode
    if type(mode) ~= 'string' or not commands[mode] or not ctx.team or #ctx.team.guards == 0
        or (ctx.args.guard and not ctx.active) then return nil, 'Command unavailable.' end
    local list = ctx.active and { ctx.active } or ctx.team.guards
    local protectedVehicle
    if mode == 'board' and GetVehiclePedIsIn(ctx.ped, false) == 0 then
        return nil, 'Get in your vehicle before asking guards to board.'
    end
    if mode == 'protect' then
        protectedVehicle = GetVehiclePedIsIn(ctx.ped, false)
        if protectedVehicle == 0 then return nil, 'Sit in the vehicle you want the team to protect.' end
    end
    local pickup, pickupReason
    local team = ctx.team
    if mode == 'follow' and GetVehiclePedIsIn(ctx.ped, false) == 0 then
        local pickupDriver = ctx.active or (team.driver and T.guard(team, team.driver))
        if pickupDriver then
            pickup, pickupReason = T.requestPickup(team, { pickupDriver }, ctx.pos, ctx.args.pickupPoint)
            if pickupReason and ctx.active then return nil, pickupReason end
        end
    end
    for _, g in ipairs(list) do
        if mode == 'draw' or mode == 'holster' then
            g.weaponReady = mode == 'draw'
            if mode == 'draw' and (g.mode == 'nonlethal' or g.mode == 'standDown') then g.mode = 'ready' end
        else
            g.mode = (mode == 'regroup' or mode == 'board') and 'follow' or mode
            if mode == 'standDown' or mode == 'nonlethal' then g.weaponReady = false end
            g.assignment, g.nextBoard = nil, 0
            g.protectedVehicle = protectedVehicle
            if mode == 'hold' then
                local at = GetVehiclePedIsIn(g.entity, false) == 0 and GetEntityCoords(g.entity)
                g.guardPoint = at and { x = at.x, y = at.y, z = at.z } or nil
            else
                g.guardPoint = mode == 'guard' and { x = ctx.pos.x, y = ctx.pos.y, z = ctx.pos.z } or nil
            end
        end
    end
    local interruptsRoute = mode == 'hold' or mode == 'leave' or mode == 'standDown' or mode == 'regroup'
    if interruptsRoute and (not ctx.active or team.driver == ctx.active.id) then
        team.order, team.pickup, team.arriving = nil, nil, nil
        team.departureEscort, team.departureUntil = nil, nil
        if mode == 'leave' or mode == 'standDown' then
            team.driver, team.chauffeurCar = nil, nil
        end
    end
    if not ctx.active then
        if mode == 'follow' or mode == 'board' or mode == 'ready' then team.arriving = nil end
        if interruptsRoute then
            team.dispatch = nil
            if mode == 'standDown' then team.threat = nil end
        end
        local status = { hold = 'Holding position', leave = 'Exiting vehicles', standDown = 'Standing down',
            regroup = 'Regrouping', follow = 'Following you', board = 'Boarding vehicles', ready = 'Ready to defend' }
        if status[mode] and not (team.dispatch or team.pickup or team.order) then team.status = status[mode] end
    end
    ctx.transient = true
    if pickup then return true, 'Pickup requested. Use a passenger door when the chauffeur stops.' end
    if mode == 'draw' then return true, 'Pistols authorized for this detail until holstered or recalled.' end
    if mode == 'holster' or mode == 'nonlethal' then return true, 'Pistols holstered. Guards will defend unarmed.' end
    if pickupReason then return true, 'Follow order sent. Move closer to a road for a pickup.' end
    return true, 'Order sent.'
end

function actions.formation(ctx)
    local id = L.index(ctx.args.choice, #C.formations + 1)
    if not id then return nil, 'Unknown formation.' end
    if id > #C.formations then
        local width, depth = ctx.args.width, ctx.args.depth
        if not L.index(width, 5) or not L.index(depth, 6) or depth < 2 then return nil, 'Invalid custom spacing.' end
        ctx.agency.custom.width, ctx.agency.custom.depth = width, depth
    end
    ctx.agency.formation = id
    ctx.after = function() if ctx.team then ctx.team.formation = C.formations[id] or ctx.agency.custom end end
    return true, 'Formation updated.'
end

function actions.uniform(ctx)
    local id = L.index(ctx.args.choice, #C.uniforms)
    if not ctx.guard or ctx.guard.deceased or not id then return nil, 'Uniform unavailable.' end
    local _, _, female = L.guardOutfit(ctx.guard)
    if female and not C.uniforms[id].femaleModel then return nil, 'This outfit is unavailable for this guard.' end
    ctx.guard.uniform = id
    return true, ctx.active and 'Outfit saved for the next deployment.' or 'Outfit saved.'
end

function actions.specialize(ctx)
    local index = L.index(ctx.args.choice, #C.specialties)
    local g = ctx.guard
    if not g or ctx.active or g.deceased or g.xp < 90 or not index then
        return nil, 'Recall a guard with at least 90 XP to assign a specialty.'
    end
    g.role = C.specialties[index]
    L.record(g.history, { at = ctx.now, label = 'Assigned to ' .. g.role })
    return true, 'Specialty assigned.'
end

function actions.chauffeur(ctx)
    if not ctx.team or (ctx.args.guard and not ctx.active) then return nil, 'Deploy the chauffeur first.' end
    local previous = ctx.team.driver and T.guard(ctx.team, ctx.team.driver)
    if previous and previous ~= ctx.active then
        previous.mode, previous.assignment = 'leave', nil
    end
    local occupied = false
    if ctx.active then
        local car = GetVehiclePedIsIn(ctx.ped, false)
        local occupant = car ~= 0 and GetPedInVehicleSeat(car, -1) or 0
        occupied = occupant ~= 0 and occupant ~= ctx.active.entity
        ctx.active.mode = 'follow'
        ctx.active.assignment, ctx.active.nextBoard = nil, 0
        if car == 0 then
            local current = GetVehiclePedIsIn(ctx.active.entity, false)
            for _, entry in ipairs(ctx.team.cars) do
                if entry.entity == current then car = current break end
            end
        end
        ctx.team.chauffeurCar = car ~= 0 and car or nil
        ctx.team.dispatch = nil
    else
        ctx.team.chauffeurCar = nil
    end
    ctx.team.driver, ctx.team.order, ctx.team.pickup = ctx.active and ctx.active.id, nil, nil
    ctx.team.departureEscort, ctx.team.departureUntil = nil, nil
    ctx.team.status = ctx.active and (occupied and 'Park and free the driver seat' or 'Chauffeur assigned') or 'Chauffeur released'
    ctx.transient = true
    return true, ctx.team.status
end

function actions.transportSettings(ctx)
    local team = ctx.team
    if not team or #team.guards == 0 then return nil, 'Deploy a guard first.' end
    if type(ctx.args.enabled) ~= 'boolean' then return nil, 'Invalid transport setting.' end
    local setting = ctx.args.setting
    if setting ~= 'reckless' and setting ~= 'prioritizeConvoy' then return nil, 'Unknown transport setting.' end
    team[setting] = ctx.args.enabled
    ctx.transient = true
    if setting == 'reckless' then
        return true, team.reckless and 'Reckless driving enabled.' or 'Normal driving enabled.'
    end
    return true, team.prioritizeConvoy and 'Convoy boarding prioritized. Park near your deployed fleet.'
        or 'Standard boarding restored.'
end

function actions.drive(ctx)
    local team = ctx.team
    local driver = team and team.driver and T.guard(team, team.driver)
    if not driver then return nil, 'Assign a deployed chauffeur.' end
    local car = GetVehiclePedIsIn(driver.entity, false)
    if car == 0 or GetPedInVehicleSeat(car, -1) ~= driver.entity or GetVehiclePedIsIn(ctx.ped, false) ~= car then
        return nil, 'Wait for the chauffeur, then take a passenger seat.'
    end
    local mode = ctx.args.mode
    local order = { mode = mode }
    if mode == 'navigate' or mode == 'pullOver' then
        local p = L.point(ctx.args.point)
        if not p or L.distance(p, ctx.pos) > C.maxTripDistance
            or (mode == 'pullOver' and L.distance(p, ctx.pos) > 85) then return nil, 'Invalid road destination.' end
        order.point = p
    elseif mode == 'saved' or mode == 'preset' then
        local points = mode == 'preset' and C.destinations or ctx.agency.saved
        local id = L.index(ctx.args.choice, #points)
        if not id or L.distance(points[id], ctx.pos) > C.maxTripDistance then return nil, 'Destination is unavailable.' end
        order = { mode = 'navigate', point = L.point(points[id]) }
    elseif mode == 'escort' then
        local id = L.index(ctx.args.target, 65535)
        local target = id and NetworkGetEntityFromNetworkId(id)
        if not target or target == 0 or target == car or not DoesEntityExist(target) or GetEntityType(target) ~= 2
            or GetEntityRoutingBucket(target) ~= team.bucket or L.distance(ctx.pos, GetEntityCoords(target)) > 55 then
            return nil, 'No eligible nearby vehicle.'
        end
        for _, entry in ipairs(team.cars) do
            if entry.entity == target then return nil, 'Choose a vehicle outside your convoy.' end
        end
        order.target = id
    elseif mode == 'resume' then
        if not team.previous then return nil, 'No previous driving order.' end
        order = team.previous
    elseif mode ~= 'cruise' and mode ~= 'park' then return nil, 'Unknown driving order.' end
    if order.mode ~= 'park' then team.previous = order end
    team.order, team.driveAnchor, team.arriving, team.dispatch = order, nil, nil, nil
    team.departureEscort, team.departureUntil = nil, nil
    if mode == 'navigate' and ctx.args.escortRoad then
        local escort = T.inspect(ctx.source, NetworkGetNetworkIdFromEntity(car), ctx.args.seats, false, ctx.args.escortRoad)
        if escort then team.departureEscort, team.departureUntil = escort.entity, ctx.now + 4 end
    end
    local labels = { navigate = 'Navigating', pullOver = 'Pulling over', cruise = 'Cruising', escort = 'Following vehicle', park = 'Standby' }
    team.status = labels[order.mode]
    ctx.transient = true
    return true, team.status
end

function actions.panic(ctx)
    local team = ctx.team
    if not team or #team.guards == 0 then return nil, 'No team available for emergency response.' end
    if ctx.now < team.panicUntil then return nil, 'Emergency response is already active.' end
    ctx.after = function()
        team.panicUntil, team.status = ctx.now + C.panicCooldown, 'Emergency regroup'
        team.order, team.pickup, team.dispatch, team.arriving = nil, nil, nil, nil
        team.departureEscort, team.departureUntil = nil, nil
        for _, g in ipairs(team.guards) do
            g.mode, g.assignment, g.nextBoard = 'follow', nil, 0
        end
    end
    S.report(ctx.agency, 'Emergency', 'Emergency regroup requested.')
    return true, 'Emergency regroup requested.'
end

function actions.extract(ctx)
    local team = ctx.team
    if not team or not team.threat or ctx.now >= team.threat.untilTime then
        return nil, 'Extraction requires a verified threat.'
    end
    ctx.args.mode, ctx.args.choice = 'preset', C.extractionDestination
    local ok, message = actions.drive(ctx)
    if ok then
        team.status = 'Emergency extraction to Pillbox'
        return true, team.status
    end
    return nil, message
end

function actions.train(ctx)
    local course = ctx.args.course
    if not ctx.guard or ctx.active or type(course) ~= 'string' or not training[course]
        or not L.eligible(ctx.guard, ctx.now) or (ctx.guard[course] or 0) >= 100 then
        return nil, 'Recall an available guard to start this course.'
    end
    local ok, err = spend(ctx, C.trainingPrice, training[course] .. ' training')
    if not ok then return nil, err end
    ctx.guard.trainingUntil = ctx.now + (ctx.agency.upgrades.training and math.floor(C.trainingTime * 0.75) or C.trainingTime)
    ctx.guard.course = course
    return true, 'Training scheduled.'
end

function actions.recover(ctx)
    local g = ctx.guard
    if not g or g.deceased or (g.recoveryUntil or 0) <= ctx.now then return nil, 'Guard is not in recovery.' end
    local ok, err = spend(ctx, ctx.agency.upgrades.medical and math.floor(C.recoveryPrice / 2) or C.recoveryPrice, 'Priority medical care')
    if not ok then return nil, err end
    g.recoveryUntil = math.min(g.recoveryUntil, ctx.now + 30)
    return true, 'Priority care arranged.'
end

function actions.salary(ctx)
    local g = ctx.guard
    if not g or not g.unpaidSince then return nil, 'No overdue payment for this guard.' end
    local ok, err = spend(ctx, g.salary, 'Salary · ' .. g.name)
    if not ok then return nil, err end
    g.unpaidSince, g.nextPay = nil, ctx.now + C.salaryInterval
    return true, 'Salary paid.'
end

function actions.deposit(ctx)
    local id = L.index(ctx.args.choice, #C.depositAmounts)
    if not id then return nil, 'Invalid deposit amount.' end
    local amount = C.depositAmounts[id]
    if not exports.qbx_core:RemoveMoney(ctx.citizen, 'bank', amount, 'TBY Security Phone deposit') then
        return nil, 'Insufficient bank balance.'
    end
    ctx.bankDebit = amount
    ctx.agency.balance = ctx.agency.balance + amount
    L.record(ctx.agency.ledger, { label = 'Bank deposit', amount = amount, at = ctx.now })
    return true, 'Funds deposited.'
end

function actions.upgrade(ctx)
    local key = ctx.args.upgrade
    if key == 'agency' then
        local price = C.upgradePrice[ctx.agency.level]
        if not price then return nil, 'Agency is already at maximum level.' end
        local ok, err = spend(ctx, price, 'Agency level upgrade')
        if not ok then return nil, err end
        ctx.agency.level = ctx.agency.level + 1
    else
        local spec = type(key) == 'string' and upgrades[key]
        if not spec or ctx.agency.upgrades[key] or ctx.agency.level < spec.min then return nil, 'Upgrade unavailable.' end
        local ok, err = spend(ctx, spec.cost, spec.label)
        if not ok then return nil, err end
        ctx.agency.upgrades[key] = true
    end
    return true, 'Upgrade applied.'
end

function actions.buyVehicle(ctx)
    local id = L.index(ctx.args.choice, #C.fleet)
    if not id or #ctx.agency.fleet >= C.vehicleLimit then return nil, 'Fleet purchase unavailable.' end
    local ok, err = spend(ctx, C.fleet[id].price, 'Fleet purchase · ' .. C.fleet[id].label)
    if not ok then return nil, err end
    ctx.agency.nextId = ctx.agency.nextId + 1
    table.insert(ctx.agency.fleet, { id = ctx.agency.nextId, spec = id, condition = 1000 })
    return true, 'Vehicle added to storage.'
end

function actions.deployVehicle(ctx)
    if not ctx.vehicle or ctx.vehicle.condition < 250 then return nil, 'Repair the vehicle before deployment.' end
    local result, reason = T.vehicle(ctx.source, ctx.citizen, ctx.agency, ctx.vehicle, road(ctx))
    if not result then return nil, reason end
    ctx.transient = true
    return true, 'Fleet vehicle delivered.'
end

function actions.storeVehicle(ctx)
    if not ctx.vehicle or not ctx.team then return nil, 'Fleet vehicle unavailable.' end
    local health, remove = T.storeCar(ctx.team, ctx.vehicle.id)
    if health == nil then return nil, remove end
    ctx.vehicle.condition, ctx.after = health, remove
    return true, 'Vehicle stored.'
end

function actions.repair(ctx)
    local v = ctx.vehicle
    if not v then return nil, 'Fleet vehicle unavailable.' end
    for _, entry in ipairs(ctx.team and ctx.team.cars or {}) do
        if entry.id == v.id and DoesEntityExist(entry.entity) then return nil, 'Store the vehicle before repairs.' end
    end
    if v.condition >= 1000 then return nil, 'This vehicle is in good condition.' end
    local price = ctx.agency.upgrades.fleet and math.floor(C.fleetRepairPrice * 0.7) or C.fleetRepairPrice
    local ok, err = spend(ctx, price, 'Fleet repair')
    if not ok then return nil, err end
    v.condition = 1000
    return true, 'Vehicle repaired.'
end

function actions.contract(ctx)
    local id = L.index(ctx.args.choice, #C.contracts)
    local contract = id and C.contracts[id]
    if not contract or ctx.agency.level < contract.minAgency or ctx.agency.reputation < contract.minAgency - 1 then
        return nil, 'Contract requirements are not met.'
    end
    if ctx.agency.contract or ctx.now < ctx.agency.nextContract then return nil, 'A contract is active or on cooldown.' end
    if not ctx.team or #ctx.team.guards == 0 then return nil, 'Deploy a team before accepting a contract.' end
    ctx.agency.contract = { spec = id, accepted = ctx.now, progress = 0 }
    S.report(ctx.agency, 'Contract', contract.label .. ' accepted.')
    return true, 'Contract accepted. Take your team to the marked site.'
end

function actions.cancelContract(ctx)
    if not ctx.agency.contract then return nil, 'No active contract.' end
    ctx.agency.contract, ctx.agency.nextContract = nil, ctx.now + C.contractCooldown
    ctx.after = function() if ctx.team then T.clearOpponent(ctx.team) end end
    return true, 'Contract canceled.'
end

function actions.savePoint(ctx)
    local label = ctx.args.label
    if type(label) ~= 'string' or #label < 1 or #label > 36 or not label:find('%S') or label:find('%c')
        or #ctx.agency.saved >= 12 then return nil, 'Enter a valid name or remove an existing saved location.' end
    table.insert(ctx.agency.saved, { label = label, x = ctx.pos.x, y = ctx.pos.y, z = ctx.pos.z })
    return true, 'Current location saved.'
end

function actions.removePoint(ctx)
    local id = L.index(ctx.args.choice, #ctx.agency.saved)
    if not id then return nil, 'Saved location unavailable.' end
    table.remove(ctx.agency.saved, id)
    return true, 'Saved location removed.'
end

function actions.settings(ctx)
    local key = ctx.args.key
    if (key ~= 'motion' and key ~= 'alerts') or type(ctx.args.value) ~= 'boolean' then return nil, 'Invalid setting.' end
    ctx.agency.settings[key] = ctx.args.value
    return true, 'Setting saved.'
end

function actions.rename(ctx)
    local value = ctx.args.name
    if type(value) ~= 'string' or #value < 3 or #value > 36 or value:find('%c') or not value:find('%S') then
        return nil, 'Use an agency name of 3 to 36 characters.'
    end
    ctx.agency.name = value
    return true, 'Agency name saved.'
end

local function rate(source, delay, lane)
    lane = lane or last
    local now = GetGameTimer()
    if lane[source] and now - lane[source] < delay then return false end
    lane[source] = now
    return true
end

local function errorResult(reason)
    return { ok = false, message = reason }
end

lib.callback.register('tby-sp:open', function(source, slot)
    if not rate(source, 500) then return errorResult('Please wait a moment.') end
    local citizen = identity(source)
    if not citizen or not phone(source, slot, citizen, true) then return errorResult('A valid Security Phone is required.') end
    local data, err = S.lock(citizen, function()
        local agency, revision = S.load(citizen)
        if identity(source) ~= citizen or not phone(source, slot, citizen) then return nil, 'Phone unavailable.' end
        if S.refresh(agency, os.time()) then S.save(citizen, agency, revision) end
        sessions[source] = { citizen = citizen, slot = slot }
        return snapshot(source, agency)
    end)
    return data and { ok = true, data = data } or errorResult(err)
end)

local quickOrders = { follow = true, hold = true, board = true, leave = true, draw = true,
    holster = true, standDown = true, regroup = true }

lib.callback.register('tby-sp:quickOrder', function(source, mode, pickupPoint)
    if type(mode) ~= 'string' or not quickOrders[mode] or not rate(source, 350, last) then
        return errorResult('Order unavailable.')
    end
    local team = T.active[source]
    local citizen, data = identity(source)
    if not citizen or not team or team.citizen ~= citizen or #team.guards == 0 then
        return errorResult('Deploy your guards first.')
    end
    local ped = GetPlayerPed(source)
    if ped == 0 or GetEntityHealth(ped) <= 100 or (data.metadata and (data.metadata.isdead or data.metadata.inlaststand)) then
        return errorResult('You cannot give orders while downed.')
    end
    local slots = exports.ox_inventory:Search(source, 'slots', C.item)
    local hasPhone = false
    for _, item in pairs(slots or {}) do
        if phone(source, item.slot, citizen) then hasPhone = true break end
    end
    if not hasPhone then return errorResult('Your security phone is required.') end
    local ok, message = actions.command({ team = team, source = source, ped = ped, pos = GetEntityCoords(ped),
        args = { mode = mode, pickupPoint = pickupPoint } })
    return { ok = ok == true, message = message }
end)

lib.callback.register('tby-sp:action', function(source, name, args)
    local snapshotRequest = name == 'snapshot'
    if not rate(source, snapshotRequest and 1000 or 350, snapshotRequest and lastSnapshot or last) then
        return errorResult('Please wait a moment.')
    end
    local citizen, data = identity(source)
    local session = sessions[source]
    if not citizen or not session or session.citizen ~= citizen or not phone(source, session.slot, citizen)
        or (data.metadata and (data.metadata.isdead or data.metadata.inlaststand)) then return errorResult('Phone session expired.') end
    if type(name) ~= 'string' or type(args) ~= 'table' or (name ~= 'snapshot' and not actions[name]) then
        return errorResult('Unknown action.')
    end
    local result, err = S.lock(citizen, function()
        local agency, revision = S.load(citizen)
        if sessions[source] ~= session or identity(source) ~= citizen or not phone(source, session.slot, citizen) then
            return nil, 'Phone session expired.'
        end
        local changed = S.refresh(agency, os.time())
        if name == 'snapshot' then
            if changed then S.save(citizen, agency, revision) end
            return { ok = true, data = snapshot(source, agency) }
        end
        local ctx = environment({}, source, citizen, agency, args)
        local ok, message = actions[name](ctx)
        if not ok then return nil, message end
        if not ctx.transient or changed then
            local saved, saveError = pcall(S.save, citizen, agency, revision)
            if not saved then
                if ctx.rollback then ctx.rollback() end
                if ctx.bankDebit then
                    print(('[tby-securityphone] Reconcile bank deposit for %s, amount %d: %s')
                        :format(citizen, ctx.bankDebit, saveError))
                end
                return nil, 'Could not save the operation. Check the agency and server log before retrying.'
            end
        end
        if ctx.after then ctx.after() end
        return { ok = true, message = message, data = snapshot(source, agency) }
    end)
    return result or errorResult(err)
end)

RegisterNetEvent('tby-sp:inspect', function(net, seats, narrow, roadHint)
    local player = source
    local team = T.active[player]
    if not team then return end
    local now = GetGameTimer()
    if team.lastInspect and now - team.lastInspect < 800
        and (team.lastInspectNet == net or now - team.lastInspect < 150) then return end
    team.lastInspect, team.lastInspectNet = now, net
    T.inspect(player, net, seats, narrow, roadHint)
end)

exports('AuthorizeNpcThreat', function(source, ped)
    if type(source) ~= 'number' or type(ped) ~= 'number' then return false end
    return T.scriptedThreat(source, ped)
end)

RegisterCommand('tbysecurity', function(source, args)
    if source ~= 0 and not IsPlayerAceAllowed(source, 'tby.security.admin') then return end
    local target = tonumber(args[2])
    if args[1] == 'recall' and target then T.clear(target) end
    print(('[tby-securityphone] %d deployed guards.'):format(T.total()))
    for id, team in pairs(T.active) do print(('  Source %d, %d guards, %s'):format(id, #team.guards, team.status)) end
end, false)

local function cleanup(source)
    sessions[source], last[source], lastSnapshot[source] = nil, nil, nil
end
RegisterNetEvent('tby-sp:close', function() sessions[source] = nil end)
AddEventHandler('playerDropped', function() cleanup(source) end)
AddEventHandler('qbx_core:server:playerLoggedOut', cleanup)

local function updateAgency(citizen, team)
    S.lock(citizen, function()
        local agency, revision = S.load(citizen)
        local now, pending = os.time(), T.losses[citizen]
        local dirty = S.refresh(agency, now)
        local recall = {}
        local processed = pending and #pending or 0
        for i = 1, processed do
            local guard = S.guard(agency, pending[i])
            if guard then
                if C.permanentDeath then guard.deceased = true else guard.recoveryUntil = now + C.recoveryTime end
                S.report(agency, 'Medical', guard.name .. (guard.deceased and ' died on duty.' or ' entered recovery.'))
                L.record(guard.history, { at = now, label = 'Injured on deployment' })
                dirty = true
            end
        end
        if team and T.active[team.source] == team and identity(team.source) == citizen then
            for _, active in ipairs(team.guards) do
                local g = S.guard(agency, active.id)
                if g and now >= g.nextPay then
                    if L.spend(agency, g.salary, 'Salary · ' .. g.name, now) then
                        g.nextPay, g.unpaidSince = now + C.salaryInterval, nil
                        dirty = true
                    elseif not g.unpaidSince then g.unpaidSince, dirty = now, true
                    elseif now - g.unpaidSince >= C.salaryGrace then recall[#recall + 1] = g.id end
                end
            end
            local contract = agency.contract
            if contract then
                local spec = C.contracts[contract.spec]
                local here = GetEntityCoords(GetPlayerPed(team.source))
                local count = 0
                if spec and L.distance(here, spec) <= C.contractRadius then
                    for _, guard in ipairs(team.guards) do
                        if DoesEntityExist(guard.entity) and GetEntityHealth(guard.entity) > 0
                            and L.distance(GetEntityCoords(guard.entity), spec) <= C.contractRadius then count = count + 1 end
                    end
                end
                if not spec or now - contract.accepted >= C.contractTimeout then
                    agency.contract, agency.nextContract, dirty = nil, now + C.contractCooldown, true
                    S.report(agency, 'Contract', 'Contract expired.')
                    T.clearOpponent(team)
                elseif count > 0 then
                    T.contractOpponent(team, spec, contract.accepted)
                    contract.progress, dirty = contract.progress + math.min(5, now - contract.accepted), true
                    if contract.progress >= spec.hold then
                        agency.balance = agency.balance + spec.reward
                        agency.reputation = agency.reputation + spec.reputation
                        agency.contract, agency.nextContract = nil, now + C.contractCooldown
                        L.record(agency.ledger, { at = now, amount = spec.reward, label = spec.label })
                        S.report(agency, 'Contract', spec.label .. ' completed.')
                        T.clearOpponent(team)
                        for _, active in ipairs(team.guards) do
                            local g = S.guard(agency, active.id)
                            if g and DoesEntityExist(active.entity) and GetEntityHealth(active.entity) > 0
                                and L.distance(GetEntityCoords(active.entity), spec) <= C.contractRadius then
                                g.xp, g.loyalty = g.xp + 40, math.min(100, g.loyalty + 1)
                                L.record(g.history, { at = now, label = spec.label .. ' completed' })
                            end
                        end
                    end
                elseif contract.progress > 0 then contract.progress, dirty = 0, true end
            end
        end
        if dirty then S.save(citizen, agency, revision) end
        for _ = 1, processed do table.remove(pending, 1) end
        if pending and #pending == 0 then T.losses[citizen] = nil end
        if team and T.active[team.source] == team then
            for _, id in ipairs(recall) do T.recall(team, id) end
        end
    end)
end

CreateThread(function()
    while true do
        Wait(5000)
        local work = {}
        for citizen in pairs(T.losses) do work[citizen] = false end
        for _, team in pairs(T.active) do work[team.citizen] = team end
        for citizen, team in pairs(work) do updateAgency(citizen, team or nil) end
    end
end)

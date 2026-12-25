SecurityConfig = {
    item = 'security_phone', bindPhone = false,
    initialBalance = 6000, depositAmounts = { 1000, 5000, 10000 },
    activeLimit = 10, globalLimit = 64, rosterLimit = 24, vehicleLimit = 8,
    slots = { 2, 4, 6, 8, 10 }, upgradePrice = { 5000, 12000, 25000, 50000 },
    salaryInterval = 1800, salaryGrace = 600, recoveryTime = 600,
    recoveryPrice = 400, trainingTime = 180, trainingPrice = 300, permanentDeath = false,
    deploymentFee = 120, dispatchCooldown = 25, panicCooldown = 40,
    seatTimeout = 13, taskInterval = 350, maxGuardRange = 150,
    maxEscortVehicles = 2, autoFleet = true, maxTripDistance = 10000,
    -- GTA driving tasks take meters per second.
    recklessSpeed = 200 * 0.44704, recklessStyle = 786468 | 2 | 16 | 512,
    driveSpeed = 70 * 0.44704, driveStyle = 786603,
    weapon = 'WEAPON_COMBATPISTOL', holster = 'w_pi_combatpistol',
    defendAgainstPlayers = true,
    holsterOffset = { x = 0.10, y = 0.02, z = -0.03, rx = 0.0, ry = 90.0, rz = 0.0 },
    headquarters = { x = -76.9, y = -823.1, z = 36.0, blip = true },
    extractionDestination = 2,
    specialties = { 'Close protection', 'Chauffeur', 'Tactical protection', 'Executive protection', 'Medical support', 'Convoy support' },
    destinations = {
        { label = 'Airport', x = -1034.6, y = -2732.5, z = 20.1 },
        { label = 'Pillbox Hospital', x = 296.1, y = -583.8, z = 43.2 },
        { label = 'Mission Row', x = 428.4, y = -981.2, z = 30.7 },
        { label = 'Agency parking', x = -76.9, y = -823.1, z = 36.0 }
    },
    safeZones = { { x = 296.1, y = -583.8, z = 43.2, radius = 60.0 } },
    guardHealth = 400,
    formations = {
        { id = 'executive', label = 'Executive escort', pattern = 'front', width = 1.05, depth = 1.35 },
        { id = 'close', label = 'Close protection', pattern = 'front', width = 0.9, depth = 1.2 },
        { id = 'diamond', label = 'Diamond', pattern = 'diamond', width = 2.3, depth = 2.7 },
        { id = 'box', label = 'Box', pattern = 'box', width = 2.1, depth = 2.7 },
        { id = 'file', label = 'Single file', pattern = 'file', width = 0, depth = 1.4 },
        { id = 'loose', label = 'Loose escort', pattern = 'paired', width = 3.7, depth = 3.2 },
        { id = 'arrival', label = 'VIP arrival', pattern = 'paired', width = 2.5, depth = 2.9 }
    },
    recruits = {
        { name = 'Adrian Cole', model = 's_m_m_highsec_01', role = 'Close protection', trait = 'Protective', price = 1000, salary = 90, combat = 25, driving = 20, awareness = 32, discipline = 34 },
        { name = 'Morgan Hayes', model = 's_m_m_highsec_02', role = 'Chauffeur', trait = 'Experienced driver', price = 1250, salary = 105, combat = 20, driving = 58, awareness = 27, discipline = 30 },
        { name = 'Ellis Ward', model = 's_m_m_security_01', role = 'Convoy support', trait = 'Disciplined', price = 1050, salary = 95, combat = 28, driving = 36, awareness = 25, discipline = 49 },
        { name = 'Julian Shaw', model = 's_m_m_fiboffice_02', role = 'Executive protection', trait = 'Observant', price = 1500, salary = 110, combat = 30, driving = 25, awareness = 50, discipline = 35 },
        { name = 'Cameron Vale', model = 's_m_y_blackops_01', role = 'Tactical protection', trait = 'Tactical', price = 2100, salary = 150, combat = 48, driving = 22, awareness = 36, discipline = 42, agency = 2 },
        { name = 'Casey Quinn', model = 'a_f_y_business_02', female = true, role = 'Medical support', trait = 'Calm', price = 1800, salary = 125, combat = 18, driving = 38, awareness = 39, discipline = 46, agency = 2 },
        { name = 'Drew Bennett', model = 's_m_m_highsec_01', role = 'Convoy support', trait = 'Disciplined', price = 1750, salary = 120, combat = 30, driving = 44, awareness = 30, discipline = 54, agency = 2 },
        { name = 'Parker Reed', model = 's_m_m_highsec_02', role = 'Chauffeur', trait = 'Experienced driver', price = 2350, salary = 150, combat = 23, driving = 69, awareness = 37, discipline = 45, agency = 3 },
        { name = 'Alex Mercer', model = 's_m_m_fiboffice_02', role = 'Close protection', trait = 'Protective', price = 2500, salary = 155, combat = 44, driving = 38, awareness = 51, discipline = 53, agency = 3 },
        { name = 'Carter Lane', model = 's_m_m_highsec_01', role = 'Executive protection', trait = 'Observant', price = 3200, salary = 175, combat = 50, driving = 41, awareness = 68, discipline = 53, agency = 4 },
        { name = 'Nolan Price', model = 's_m_y_blackops_01', role = 'Tactical protection', trait = 'Tactical', price = 3700, salary = 195, combat = 61, driving = 34, awareness = 59, discipline = 62, agency = 4 },
        { name = 'Remy Brooks', model = 's_m_m_highsec_02', role = 'Convoy support', trait = 'Calm', price = 4200, salary = 220, combat = 50, driving = 65, awareness = 61, discipline = 70, agency = 5 },
        { name = 'Maya Torres', model = 'a_f_y_business_01', female = true, role = 'Close protection', trait = 'Protective', price = 1100, salary = 95, combat = 26, driving = 26, awareness = 34, discipline = 36 },
        { name = 'Jade Bennett', model = 'a_f_y_business_02', female = true, role = 'Chauffeur', trait = 'Experienced driver', price = 1400, salary = 110, combat = 22, driving = 56, awareness = 28, discipline = 37 }
    },
    uniforms = {
        { label = 'Default suit', model = 's_m_m_highsec_01', femaleModel = 'a_f_y_business_02' },
        { label = 'Security suit', model = 's_m_m_highsec_02', femaleModel = 'a_f_y_business_01' },
        { label = 'Tactical uniform', model = 's_m_y_blackops_01' },
        { label = 'Undercover', model = 's_m_m_fiboffice_02', femaleModel = 'a_f_y_business_03' }
    },
    fleet = {
        { label = 'Executive sedan', model = 'tailgater', price = 4400, seats = 3 },
        { label = 'Luxury SUV', model = 'baller2', price = 7200, seats = 3 },
        { label = 'Armored SUV', model = 'baller5', price = 14000, seats = 3 },
        { label = 'Security van', model = 'granger', price = 9000, seats = 3 }
    },
    dispatchVehicle = { model = 'granger', seats = 3 },
    fleetRepairPrice = 600,
    contracts = {
        { label = 'Airport security watch', x = -1034.6, y = -2732.5, z = 20.1, hold = 30, reward = 850, reputation = 1, minAgency = 1 },
        { label = 'Terminal executive escort', x = 845.1, y = -2991.8, z = 5.9, hold = 45, reward = 1500, reputation = 2, minAgency = 2 },
        { label = 'Observatory protection detail', x = -435.1, y = 1116.3, z = 325.9, hold = 55, reward = 2100, reputation = 3, minAgency = 3,
            hostile = { model = 'g_m_y_lost_01', x = -417.2, y = 1120.0, z = 325.8 } }
    },
    contractRadius = 32, contractTimeout = 1200, contractCooldown = 300,
    historyLimit = 50, debug = false
}

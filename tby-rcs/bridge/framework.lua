TBYRCS = TBYRCS or {}
local B = { ready = false }
TBYRCS.Bridge = B
local function started(name)
    return GetResourceState(name) == "started"
end
local framework = Config.Framework
if framework == "auto" then
    if started("qbx_core") then
        framework = "qbox"
    elseif started("qb-core") then
        framework = "qbcore"
    elseif started("es_extended") then
        framework = "esx"
    end
end
assert(
    framework == "qbox" or framework == "qbcore" or framework == "esx",
    "Set Config.Framework to qbox, qbcore or esx, and start it first."
)
B.framework = framework
if framework == "qbcore" then
    B.core = exports["qb-core"]:GetCoreObject()
elseif framework == "esx" then
    B.core = exports["es_extended"]:getSharedObject()
end
function B.Player(src)
    if framework == "qbox" then
        return exports.qbx_core:GetPlayer(src)
    end
    if framework == "qbcore" then
        return B.core.Functions.GetPlayer(src)
    end
    return B.core.GetPlayerFromId(src)
end
function B.Identifier(src)
    local p = B.Player(src)
    return p and (framework == "esx" and p.identifier or p.PlayerData.citizenid)
end
function B.RegisterUsable(name, callback)
    if framework == "qbox" then
        exports.qbx_core:CreateUseableItem(name, callback)
    elseif framework == "qbcore" then
        B.core.Functions.CreateUseableItem(name, callback)
    else
        B.core.RegisterUsableItem(name, callback)
    end
end

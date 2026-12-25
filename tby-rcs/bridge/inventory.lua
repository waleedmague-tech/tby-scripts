local B = TBYRCS.Bridge
local name = Config.Inventory
if name == "auto" then
    local matches = {}
    for _, resource in ipairs({ "ox_inventory", "qs-inventory", "ps-inventory", "qb-inventory" }) do
        if GetResourceState(resource) == "started" then
            matches[#matches + 1] = resource
        end
    end
    assert(#matches <= 1, "Multiple inventory resources detected. Set Config.Inventory explicitly.")
    name = matches[1] or (B.framework == "esx" and "esx" or nil)
end
assert(
    ({
        ox_inventory = true,
        ["qb-inventory"] = true,
        ["ps-inventory"] = true,
        ["qs-inventory"] = true,
        esx = true,
        custom = true,
    })[name],
    "Select a supported inventory or implement bridge/custom_inventory.lua."
)
assert(name ~= "esx" or B.framework == "esx", "The esx inventory adapter requires ESX.")
if name ~= "custom" and name ~= "esx" then
    assert(GetResourceState(name) == "started", name .. " must be started first.")
end
B.inventory = name
assert(
    name ~= "custom" or TBYRCS.CustomInventory.Configured,
    "Complete bridge/custom_inventory.lua and set Configured=true before selecting custom."
)
assert(
    name ~= "esx" or not Config.PreservePortableCharge,
    "Default ESX inventory has no metadata. Use PreservePortableCharge=false or a metadata-capable inventory."
)
assert(
    name ~= "ps-inventory" or B.framework == "qbcore",
    "Upstream PS inventory requires QBCore. For a Qbox/ESX PS fork use the custom adapter."
)
local function normalize(item, slot)
    if not item then
        return
    end
    local metadata = item.metadata or item.info
    return {
        name = item.name,
        count = tonumber(item.count or item.amount) or 0,
        slot = item.slot or slot or item.name,
        metadata = type(metadata) == "table" and metadata or {},
    }
end
function B.Items(src)
    local raw
    if name == "ox_inventory" then
        raw = exports.ox_inventory:GetInventoryItems(src)
    elseif name == "custom" then
        return TBYRCS.CustomInventory.Items(src)
    elseif name == "qs-inventory" then
        raw = exports["qs-inventory"]:GetInventory(src)
    else
        local player = B.Player(src)
        if not player then
            return {}
        end
        raw = B.framework == "esx" and player.getInventory() or player.PlayerData.items
    end
    local items = {}
    for slot, item in pairs(raw or {}) do
        items[#items + 1] = normalize(item, slot)
    end
    return items
end
function B.GetSlot(src, slot)
    for _, item in pairs(B.Items(src)) do
        if item.slot == slot or tostring(item.slot) == tostring(slot) then
            return item
        end
    end
end
function B.Find(src, itemName)
    for _, item in pairs(B.Items(src)) do
        if item.name == itemName and item.count > 0 then
            return item
        end
    end
end
function B.CanCarry(src, item, count, metadata)
    if name == "ox_inventory" or name == "qs-inventory" then
        return exports[name]:CanCarryItem(src, item, count, metadata) == true
    end
    if name == "qb-inventory" then
        return exports[name]:CanAddItem(src, item, count) == true
    end
    if name == "ps-inventory" then
        local definition = B.core.Shared.Items[item]
        if not definition then
            return false
        end
        local weight, used = 0, 0
        for _, entry in pairs(B.Items(src)) do
            used = used + 1
            local info = B.core.Shared.Items[entry.name]
            if not info then
                return false
            end
            weight = weight + (info.weight or 0) * entry.count
        end
        return weight + (definition.weight or 0) * count <= Config.PSLimits.MaxWeight
            and used + count <= Config.PSLimits.Slots
    end
    if name == "custom" then
        return TBYRCS.CustomInventory.CanCarry(src, item, count, metadata) == true
    end
    local p = B.Player(src)
    return p and p.canCarryItem(item, count) == true or false
end
function B.Add(src, item, count, metadata, slot)
    if name == "ox_inventory" then
        return exports.ox_inventory:AddItem(src, item, count, metadata, slot) == true
    end
    if name == "qb-inventory" or name == "qs-inventory" then
        return exports[name]:AddItem(src, item, count, slot or false, metadata or {}, "tby-rcs") == true
    end
    if name == "ps-inventory" then
        return exports[name]:AddItem(src, item, count, slot or false, metadata or {}, "tby-rcs") == true
    end
    if name == "custom" then
        return TBYRCS.CustomInventory.Add(src, item, count, metadata, slot) == true
    end
    local p = B.Player(src)
    if not p or not p.canCarryItem(item, count) then
        return false
    end
    local before = p.getInventoryItem(item).count
    p.addInventoryItem(item, count)
    return p.getInventoryItem(item).count == before + count
end
function B.Remove(src, item, count, metadata, slot)
    if name == "ox_inventory" then
        return exports.ox_inventory:RemoveItem(src, item, count, metadata, slot, false, true) == true
    end
    if name == "qb-inventory" or name == "qs-inventory" then
        return exports[name]:RemoveItem(src, item, count, slot, "tby-rcs") == true
    end
    if name == "ps-inventory" then
        return exports[name]:RemoveItem(src, item, count, slot) == true
    end
    if name == "custom" then
        return TBYRCS.CustomInventory.Remove(src, item, count, metadata, slot) == true
    end
    local p = B.Player(src)
    if not p then
        return false
    end
    local before = p.getInventoryItem(item).count
    if before < count then
        return false
    end
    p.removeInventoryItem(item, count)
    return p.getInventoryItem(item).count == before - count
end
function B.RegisterItems()
    if name == "ox_inventory" then
        return
    end -- client exports in install/ox_items.lua
    for _, item in ipairs({ Config.Installation.ModuleItem, Config.Installation.ToolItem }) do
        local function use(src, slotData)
            local owned = B.Find(src, item)
            if not owned then
                return
            end
            TriggerClientEvent("tby_rcs:useItem", src, item, owned.slot)
        end
        if name == "custom" then
            TBYRCS.CustomInventory.RegisterUsable(item, use)
        else
            B.RegisterUsable(item, use)
        end
    end
end
B.ready = true

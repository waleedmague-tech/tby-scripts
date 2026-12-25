-- EDIT ONLY when Config.Inventory = 'custom'. Server-side hooks only.
-- Each inventory item must normalize to {name, count, slot, metadata={}}.
-- Never trust a client-supplied count or metadata. Return true only on success.
TBYRCS.CustomInventory = {
    Configured = false, -- set true only after implementing and testing every hook
    Items = function(source)
        error("Implement CustomInventory.Items")
    end,
    CanCarry = function(source, name, count, metadata)
        return false
    end,
    Add = function(source, name, count, metadata, slot)
        return false
    end,
    Remove = function(source, name, count, metadata, slot)
        return false
    end,
    -- Register both names with your inventory if framework usable items are unsupported.
    -- Invoke callback(source, {slot=actualSlot}) on use. Do not consume the item.
    RegisterUsable = function(name, callback)
        TBYRCS.Bridge.RegisterUsable(name, callback)
    end,
}

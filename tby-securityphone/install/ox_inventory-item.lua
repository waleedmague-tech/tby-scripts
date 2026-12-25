-- Paste this entry into the returned table in ox_inventory/data/items.lua.
return {
    ['security_phone'] = {
        label = 'Security Phone',
        description = 'Manage an executive protection agency.',
        weight = 220,
        stack = false,
        close = true,
        consume = 0,
        client = { export = 'tby-securityphone.openPhone', image = 'security_phone.png' }
    }
}

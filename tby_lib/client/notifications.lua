exports("Notify", function(message, title)
    if type(message) ~= "string" or message == "" then
        return false
    end
    title = type(title) == "string" and title or "TBY"
    BeginTextCommandThefeedPost("STRING")
    AddTextComponentSubstringPlayerName(title .. ": " .. message)
    EndTextCommandThefeedPostTicker(false, false)
    return true
end)

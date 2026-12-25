assert(GetCurrentResourceName() == "tby_lib", "Keep the library folder named tby_lib.")

exports("GetApiVersion", function()
    return 1
end)

exports("GetVersion", function()
    return "1.0.0"
end)

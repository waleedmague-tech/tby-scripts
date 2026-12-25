-- The manifest loads modules in explicit order. Runtime-loaded chunks do not
-- have the normal registered source context needed by protected exports.
if not lib then
    print("[tby_rcs] STARTUP FAILED: ox_lib did not initialize. Check the preceding client error.")
    return
end
for _, method in ipairs({ "update", "abort", "request" }) do
    if not RCS or not RCS.AI or type(RCS.AI[method]) ~= "function" then
        print("[tby_rcs] STARTUP FAILED: assistant did not initialize (" .. method .. ").")
        return
    end
end
print("[tby_rcs] 1.2.2 ready: portable QBOX setup, 100% propellant and a ten-second refill.")

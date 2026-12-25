-- A tap is committed on release. A held key remains available to GTA/the radio.
function RCS.newTapGesture(maxMilliseconds)
    local gesture = { started = nil, limit = maxMilliseconds or 300 }
    function gesture:reset()
        self.started = nil
    end
    function gesture:update(down, now)
        if down then
            if self.started == nil then
                self.started = now
            end
            return false
        end
        local started = self.started
        self.started = nil
        if started == nil then
            return false
        end
        local elapsed = now - started
        return elapsed >= 0 and elapsed < self.limit
    end
    return gesture
end

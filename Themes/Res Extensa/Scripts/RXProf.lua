-- Lag hunting (dev only): with the preference HitchLogMs above 0, the engine
-- writes slow frames to the log ("HITCH ..."). rxProf/rxProfWrap time parts
-- of the theme's own Lua and write those that took 2 ms or more ("RXPROF").
-- With HitchLogMs at 0 they only call the function.
local on = (tonumber(PREFSMAN:GetPreference("HitchLogMs")) or 0) > 0
local clock = GetTimeSinceStart
local MIN_MS = 2

local function report(name, t0)
	local ms = (clock() - t0) * 1000
	if ms >= MIN_MS then
		lua.Trace(string.format("RXPROF %7.2fms %s", ms, name))
	end
end

function rxProfOn()
	return on
end

function rxProf(name, fn, ...)
	if not on then
		return fn(...)
	end
	local t0 = clock()
	local a, b, c, d, e, f = fn(...)
	report(name, t0)
	return a, b, c, d, e, f
end

function rxProfWrap(name, fn)
	if not on or fn == nil then
		return fn
	end
	return function(...)
		return rxProf(name, fn, ...)
	end
end

-- marks inside one function: local m = rxProfMarks("readChart"); ...; m("level")
function rxProfMarks(prefix)
	if not on then
		return function() end
	end
	local last = clock()
	return function(name)
		local now = clock()
		local ms = (now - last) * 1000
		if ms >= MIN_MS then
			lua.Trace(string.format("RXPROF %7.2fms %s.%s", ms, prefix, name))
		end
		last = now
	end
end

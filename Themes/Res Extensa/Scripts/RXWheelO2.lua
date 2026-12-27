-- Res Extensa theme: the O2Jam levels on the song wheel's rows.
-- A level that is in the song cache costs nothing, but one that isn't (or was
-- worked out by an older calc) needs the chart's file, 5-30 ms. A row doing that
-- while the wheel moves stops the game for as long. So a row without its level
-- asks here (rxO2Wait), and rxO2Work, run every frame by song select (mono.lua),
-- works them out once the wheel has stopped, at most a few ms a frame.
local STILL = 0.12 -- seconds since a row last asked
local BUDGET = 0.004 -- seconds a frame, the chart that goes over it is the last

local waiting = {} -- row's text actor -> what barInfo gave it
local lastAsk = 0

function rxO2Clear()
	waiting = {}
end

-- a row that moves on to another song asks again and replaces its old wish
function rxO2Wait(actor, info)
	waiting[actor] = info
	lastAsk = GetTimeSinceStart()
end

function rxO2Work()
	if next(waiting) == nil then
		return
	end
	local t0 = GetTimeSinceStart()
	if t0 - lastAsk < STILL then
		return
	end
	while true do
		local actor, info = next(waiting)
		if actor == nil then
			return
		end
		waiting[actor] = nil
		-- the row may show something else by now
		if actor.o2Info == info then
			if info.o2 == nil then
				local v = info.steps and getO2JamCalcLevel(info.steps, 1)
				info.o2 = v and string.format("O2 %.1f", v) or false
			end
			if info.ratingLater then
				info.rating = info.o2 or nil
			end
			-- (a table's name stays if the row has one)
			if not info.tables then
				actor:visible(info.o2 and true or false):settext(info.o2 or "")
			end
		end
		if GetTimeSinceStart() - t0 > BUDGET then
			return
		end
	end
end

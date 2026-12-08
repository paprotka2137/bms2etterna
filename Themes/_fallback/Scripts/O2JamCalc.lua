-- The O2Jam level calc (tools/o2jamcalc, in the game as src/Etterna/Models/BMS/O2JamCalc):
-- how hard a 7k chart is on the O2Jam level scale (the number in O2Jam charts), fitted to the
-- levels of the HSong, NSong and o2jamtest charts (5 and up). Long notes count: releases and
-- holding columns down. Separate from the BMS clear calc, which it doesn't change.
-- Song select shows it for charts played by O2Jam rules.

-- the chart's O2Jam level at a music rate, nil when the game is built without the calc or the
-- chart has too few notes
function getO2JamCalcLevel(steps, rate)
	if not steps or not steps.GetO2JamLevel then
		return nil
	end
	local ok, v = pcall(steps.GetO2JamLevel, steps, rate or 1)
	if ok and type(v) == "number" then
		return v
	end
	return nil
end

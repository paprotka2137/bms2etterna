-- Scores of the multiplayer round just played, for the result screens' room
-- scoreboard. Best first; each entry:
--  {place, name, me, o2, ex, rate (0-1), grade, bp, lamp, speed, idx}
-- ex is the EX score, on O2Jam plays the O2Jam score in thousandths. bp is
-- BAD + POOR (O2Jam: BAD + MISS), the empty POORs are not sent. idx is the
-- place in NSMAN:GetEvalScores(). The list's "mixed" is true when BMS and
-- O2Jam plays are in one room: those only compare by rate.
-- The rules (isO2JamScore, getO2JamScoreOf, ...) are the theme's own.
local djNames = {"AAA", "AA", "A", "B", "C", "D", "E", "F"}

function BMSRoomEntry(name, s, me, notes)
	local function n(x)
		return s:GetTapNoteScore("TapNoteScore_" .. x)
	end
	local e = {
		name = name,
		me = me,
		o2 = isO2JamScore(s) and true or false,
		bp = n("W4") + n("W5") + n("Miss"),
		lamp = getBMSLampFromScore(s),
		speed = s:GetMusicRate(),
	}
	local judged = n("W1") + n("W2") + n("W3") + e.bp
	-- a failed play counts the notes it did not reach
	local total = math.max(e.lamp == 6 and math.max(judged, notes or 0) or judged, 1)
	if e.o2 then
		local v = getO2JamScoreOf(n("W1") + n("W2"), n("W3"), judged, total)
		e.ex = math.floor(v * 1000 + 0.5)
		e.rate = v / 100
		e.grade = getO2JamGrade(v)
	else
		e.ex = n("W1") * 2 + n("W2")
		e.rate = e.ex / (total * 2)
		e.grade = djNames[8]
		for i = 1, 7 do
			if e.rate >= (9 - i) / 9 then
				e.grade = djNames[i]
				break
			end
		end
	end
	return e
end

-- score: this player's own play, listed even before the server sends it back
-- (nil: only what the server sent). notes: the chart's note count.
-- The HighScores live in the game's own list, which moves when a score comes
-- in: they are read right away and never kept.
function BMSRoomScores(score, notes)
	local myName = NSMAN:GetLoggedInUsername() or ""
	local list = {mixed = false}
	local found = false
	for i, m in ipairs(NSMAN:GetEvalScores() or {}) do
		local me = m.user:lower() == myName:lower()
		found = found or me
		local e = BMSRoomEntry(m.user, m.highscore, me, notes)
		e.idx = i
		list[#list + 1] = e
	end
	if not found and score then
		list[#list + 1] = BMSRoomEntry(myName ~= "" and myName or "You", score, true, notes)
	end
	for _, e in ipairs(list) do
		list.mixed = list.mixed or e.o2 ~= list[1].o2
	end
	local key = list.mixed and "rate" or "ex"
	table.sort(list, function(a, b)
		if a[key] ~= b[key] then
			return a[key] > b[key]
		elseif a.bp ~= b.bp then
			return a.bp < b.bp
		end
		return a.name:lower() < b.name:lower()
	end)
	for i, e in ipairs(list) do
		e.place = i
	end
	return list
end

-- the winner goes into the room view's history (BGAnimations/_netroom.lua)
function BMSRoomWinner(list)
	if #list < 2 or not BMSNetRoomResult then
		return
	end
	local winners = {}
	for i, e in ipairs(list) do
		winners[i] = {user = e.name}
	end
	BMSNetRoomResult(winners)
end

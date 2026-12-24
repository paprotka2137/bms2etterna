-- How hard a 7k chart is to EASY clear and HARD clear, on the scale of the
-- chart's table (Satellite sl, Stella st, Overjoy oj) or on the insane ★
-- scale (sp, also for charts in no table), or of the scale picked by
-- clicking the numbers. One file for every theme (Themes/_fallback/Scripts):
-- the themes fall back to _fallback, so they all load it.
--
-- Every note gets a difficulty from how dense the chart is around it (all
-- notes, and the notes of its hand), how fast its column repeats (jacks) and
-- how big its chord is. A chord of n notes counts as n^CHORD_EXP notes in the
-- densities, since it is hit at once. Pattern rules (rolls, delays, bursts,
-- fast runs, steady chordstreams, staircases, chordjacks, mashable trills,
-- one-hand jacks) each multiply a row's weight; every gap cutoff is a ramp
-- (RAMP), so a chart a hair over a cutoff is rated like one a hair under it.
-- A player of skill S misses a note of difficulty d with chance
-- 1 / (1 + (S / d)^MISS_K). The expected gauge is run through the chart with
-- this fork's LR2 gauge rules (TOTAL, BMS damage scale, hard gauge relief
-- below 32%), and the skill needed for the gauge to clear is searched for.
-- That skill becomes a level through curves fitted on the table folders: a
-- chart's EASY lands on its folder's level on average, 0.5 lower by request.
--
-- The same calc, step for step, is the site's leaderboard/site/tools/clearcalc.c.
-- The numbers (the settings below, the HARD map and the scales) live in
-- leaderboard/site/tools/calcmodel.json: change them there and run
-- python3 tools/gen_calc.py (from leaderboard/site), which writes them here
-- and into clearcalc.c. What each setting does is noted next to it.

-- BMSClearCalcVersion: raised with every change of the numbers. A rating file
-- made by another version (the site's calcrating.json or its copy in
-- Save/BMSCache) is not used: the game's own calc rates the charts instead,
-- and after an update the unranked charts' ratings on the site are sent again
-- (BMSRanking.lua R.resendCalc)
-- BEGIN PARAMS (written by tools/gen_calc.py from calcmodel.json, do not edit by hand)
BMSClearCalcVersion = 61
local C = {
	TS = 1.541,  -- short density memory (s)
	TL = 3.422,  -- long density memory (s)
	LONG_SHARE = 0.5694,  -- share of the long density in a note
	HAND_W = 0.6853,  -- weight of the note's hand density
	JACK_W = 5.645,  -- weight of the jack part
	MISS_K = 10.55,  -- miss curve steepness k
	EPOOR_SHARE = 0.3662,  -- empty POOR share of a miss
	JACK_GAP = 0.06304,  -- jack gap (s) at and under which a jack counts fully
	CHORD_W = 0.2242,  -- per extra note in a row
	CHORD_EXP = 0.8886,  -- a chord of n notes counts n^CHORD_EXP in the densities
	HARD_Z = 0.5,  -- HARD stays this many standard deviations above dying
	TARGET = 52.37,  -- where the EASY / GROOVE gauge has to end
	SUM_W = 0.7529,  -- share of the whole-chart (no cap) EASY / GROOVE skill
	HARD_MISS_MAX = 0.2,  -- HARD: a note's miss chance is at most this
	TOTAL_CAP = 0.2662,  -- TOTAL per note over this only counts TOTAL_KEEP of the excess
	TOTAL_KEEP = 0.545,
	SHORT_LEN = 59.99,  -- a chart under this many s of notes counts (length / SHORT_LEN)^SHORT_EXP
	SHORT_EXP = 0.25,
	CHORD_GAP = 0.01635,  -- notes closer than this (s) after a row's first note are part of its chord
	RAMP = 0.1615,  -- every gap cutoff is a ramp over cutoff x (1 - RAMP) .. (1 + RAMP); 0: hard cutoffs
	SWEEP_GAP = 0.02129,  -- a row closer than this to the row before is a roll / sweep row
	SWEEP_W = 1.288,  -- its density weight
	ROLL_JACK = 0.4495,  -- its jack weight
	DELAY_GAP = 0.04658,  -- a row closer than this after a row that came after a longer gap is a delay
	DELAY_W = 0.787,  -- its density weight
	GRACE_W = 4.705,  -- a delay of up to GRACE_MAX notes after a chord, in a chordjack section
	GRACE_MAX = 2,
	GRACE_CJ = 0.3004,  -- chordjack share for the full GRACE_W
	BURST_W = 0.7555,  -- a row closer than DELAY_GAP while the recent average chord is BURST_AVG+
	BURST_AVG = 2.387,
	FAST_GAP = 0.04139,  -- a very fast run: rows SWEEP_GAP..FAST_GAP apart, twice in a row
	FAST_W = 0.8928,
	STEADY_GAP = 0.1128,  -- a steady chordstream: rows under STEADY_GAP at an even pace
	STEADY_TOL = 0.1,
	STEADY_RUN = 4,
	STEADY_CHORD = 2,
	STEADY_W = 0.8735,
	STAIR_GAP = 0.06911,  -- a staircase: single notes stepping one column the same way
	STAIR_W = 0.5651,
	MASH_GAP = 0.2001,  -- a full alternation X.X. / .X.X under MASH_GAP s, up to MASH_MAX notes
	MASH_MAX = 2,
	MASH_W = 0.6759,
	JACK_CHORD = 6,  -- chords of JACK_CHORD+ notes: jack part x chord^(JACK_EXP - 1)
	JACK_EXP = 0.7141,
	SAME_JACK = 0.5804,  -- the same chord as the row before: jack weight
	SAME_DENS = 0.2643,  -- and density weight
	CJ_GAP = 0.1878,  -- a chordjack: a chord of 3+ repeating 2+ columns of the row before, under CJ_GAP s
	CJ_JACK = 0.9105,  -- its jack weight
	CJ_DENS = 0.8592,  -- its density weight
	CS_MEM = 1.011,  -- memory (s) of the recent chordjack share and average chord
	CJ_RUN = 0.02088,  -- long chordjack runs: x max(CJ_RUN_MIN, 1 - CJ_RUN x share)
	CJ_RUN_MIN = 0.8,
	CJ_MIXED = 0.6,  -- chordjacks under this recent share are mixed into other patterns
	CJ_MIXED_W = 0.984,  -- they need control: weight
	CJ_MIXED_MAX = 4,  -- only for chords of up to this many notes
	CJ_SLOW = 0.1132,  -- chordjacks slower than this (s): x (CJ_SLOW / gap)^CJ_SLOW_EXP
	CJ_SLOW_EXP = 0.4808,
	CS_GAP = 0.2002,  -- a dense chordstream row: a moving chord of 3+ under CS_GAP s after the row before
	CS_AVG = 1.665,  -- with the recent average chord over CS_AVG
	CS_SLOPE = 0.3148,  -- counts 1 - CS_SLOPE x (average - CS_AVG)
	CS_MIN = 0.9752,  -- never less than this
	JACK_CURVE = 2.145,  -- jack part goes as (JACK_GAP / gap)^JACK_CURVE
	MINI_RATIO = 1.886,  -- a minijack: the column's gap before was over MINI_RATIO times longer
	MINI_W = 0.842,
	JACK_CAP = 1.134,  -- a jack part over JACK_CAP x the rest of the note keeps JACK_OVER of the excess
	JACK_OVER = 0.3967,
	OH_GAP = 0.2659,  -- a one-hand jack under OH_GAP s: the hand hit at most OH_FILL other notes since
	OH_FILL = 1,
	OH_AVG = 2.485,  -- in a chordstream (recent average chord OH_AVG+) it counts OH_CS_W, in a stream OH_ST_W
	OH_CS_W = 1.032,
	OH_ST_W = 1,
	LUCK_SPIKE = 1.548,  -- a note over LUCK_SPIKE x the median note keeps LUCK_KEEP of the excess
	LUCK_KEEP = 0.5605,
	LUCK_FLOW = 2.971,  -- the limit for a non-jack note
	CYC_GAP = 0.03435,  -- a cycle: rows under CYC_GAP s repeating the row 3..8 back, each column once per turn
	CYC_W = 0.1614,  -- its density weight
	CYC_REPS = 0.9988,  -- turns of the cycle for the full weight (less counts in part)
	OHB_W = 0.8494,  -- a one-hand block jack: a hand plays the same 2+ notes as in the row before while the other hand moves, under OHB_GAP s: its jack part counts OHB_W (speed, not control)
	OHB_GAP = 0.13,
	ALT_GAP = 0.09964,  -- a chord alternation: a row under ALT_GAP s sharing no key with the row before, the two covering ALT_KEYS+ keys (hands take turns like a big trill)
	ALT_KEYS = 6,
	ALT_W = 0.9384,  -- its density weight, only where the recent share of such rows is ALT_SHARE+
	ALT_SHARE = 0.5441,
	SPEED_EXP = 0.1257,  -- a row counts (SPEED_REF / gap)^SPEED_EXP in the densities, gap held to 0.04 .. 0.16 s: faster rows count more, chordjack rows left out
	SPEED_REF = 0.08,
	RJ_W = 0.9009,  -- jack weight of a column hit again in the very next row, outside a chordjack
	STAM_EXP = 0.06903,  -- stamina: every note x (busy seconds / STAM_REF)^STAM_EXP; busy: at least half the notes of a busy second
	STAM_REF = 100,
	TOTAL_PULL = 0.1192,  -- how far the TOTAL per note is pulled toward 0.21 for EASY / GROOVE (0: as it is)
	BTW_S = 0.604,  -- density weight of a single note between two chords of 3+ (no shared key)
	BTW_C = 0.909,  -- density weight of the chord after such a single note
	BTW_GAP = 0.1031,  -- the rows are at most this far apart (s)
	RUN3_W = 2.01,  -- jack weight of the third hit in a row or later of one column, outside a chordjack
	RUN3_GAP = 0.1099,  -- the rows of such a run are at most this far apart (s)
	FAT_EXP = 0,  -- fatigue, OFF since v60 (0): it helped the suggested charts but not the other table charts; v59 had 0.1. A note x (density of the last FAT_T s / density now)^FAT_EXP, held to .15 .. 1.2
	FAT_T = 30,  -- memory of the fatigue (s)
	ROLLS_W = 0.5,  -- weight (density and jack) of single notes in a stretch made mostly of rolls, hit like chords (1234 567 654 321)
	ROLLS_GAP = 0.045,  -- the notes of such a roll are at most this far apart (s)
	ROLLS_SHARE = 0.75,  -- share of roll notes in the recent stretch (memory CS_MEM) from which it counts
	CHSL_E = 0.35,  -- added to CHORD_EXP for slow chords, times the share of keys that changed from the row before
	CHSL_LO = 0.14,  -- a chord this far after the row before (s) starts to count as slow
	CHSL_HI = 0.3,  -- from this gap (s) on it is fully slow
	TRANS_W = -0.05,  -- change of a row's weight when the rhythm kept changing in the last half second
}
local HARD_MAP = {lo = 1, hi = 1, knots = {
	{3.520862238878104, 3.445449149189531},
	{3.6160180016747523, 3.5299148591919254},
	{3.676456277934651, 3.6014633057226835},
	{3.727517914544827, 3.6629248549209787},
	{3.7707379727744654, 3.694484755516747},
	{3.8053109577276567, 3.730681897036967},
	{3.8360363489123546, 3.768099197532851},
	{3.8665896233653485, 3.7914345190338654},
	{3.89404215575813, 3.8003799325704684},
	{3.9178381562530276, 3.8330407552756123},
	{3.943802794542881, 3.8645503612681296},
	{3.9710288537708363, 3.8789047330474338},
	{4.000320913152876, 3.9202253586551903},
	{4.027905035398922, 3.9416558039574987},
	{4.058116120048857, 3.9725430878084422},
	{4.078779284652663, 4.004739092291151},
	{4.104234203385191, 4.021413126253032},
	{4.124978392795818, 4.036953961504594},
	{4.15101991817722, 4.056414924891563},
	{4.178343480161778, 4.090907015702996},
	{4.207811254661745, 4.105591706269157},
	{4.232217627666851, 4.142855888983554},
	{4.252775811818736, 4.170084750479544},
	{4.272938412592261, 4.180668498490043},
	{4.298189310545985, 4.195167512859143},
	{4.318501355859115, 4.218321924823954},
	{4.339955536035963, 4.248436029612055},
	{4.361001909472429, 4.281498951155463},
	{4.383165522858628, 4.2938661882580575},
	{4.407561083549473, 4.305349142057798},
	{4.4335009652423425, 4.346870611058057},
	{4.457658053501307, 4.384422328840369},
	{4.48300870266691, 4.427673636222364},
	{4.505599371372001, 4.470795013195293},
	{4.534114562114205, 4.501869573848333},
	{4.566453209773806, 4.530441786158013},
	{4.609093923532721, 4.555210523608746},
	{4.6608583895200875, 4.602351033063417},
	{4.738003858283181, 4.669842200788503},
	{4.876644121024508, 4.87330899430483},
}}
local SCALES = {
	insane = {prefix = "sp", lo = 22.69064428772745, hi = 3, knots = {
		{3.4736, 1.5},
		{3.5101, 2.5},
		{3.5479, 3.5},
		{3.5805, 4.5},
		{3.6212, 5.5},
		{3.6305, 6.5},
		{3.6481, 7.5},
		{3.6891, 8.5},
		{3.6946, 9.5},
		{3.728, 10.5},
		{3.7557, 11.5},
		{3.7905, 12.5},
		{3.7982, 13.5},
		{3.8243, 14.5},
		{3.8494, 15.5},
		{3.8649, 16.5},
		{3.9044, 17.5},
		{3.922, 18.5},
		{3.9305, 19.5},
		{3.9831, 20.5},
		{4.0216, 21.5},
		{4.0303, 22.5},
		{4.1043, 23.5},
		{4.1525, 24.5},
		{4.3042, 25.5},
		{4.5506, 27.5},
	}},
	satellite = {prefix = "sl", lo = 9.2422, hi = 31.9364, knots = {
		{3.3263, 0.5},
		{3.4373, 1.5},
		{3.5231, 2.5},
		{3.5869, 3.5},
		{3.6392, 4.5},
		{3.6806, 5.5},
		{3.7305, 6.5},
		{3.7588, 7.5},
		{3.7949, 8.5},
		{3.8241, 9.5},
		{3.852, 10.5},
		{3.89, 11.5},
		{3.9237, 12.5},
	}},
	stella = {prefix = "st", lo = 26.7701, hi = 10.5421, knots = {
		{3.9598, 0.5},
		{3.9944, 1.5},
		{4.0408, 2.5},
		{4.0879, 3.5},
		{4.1395, 4.5},
		{4.179, 5.5},
		{4.2229, 6.5},
		{4.2588, 7.5},
		{4.2929, 8.5},
		{4.3256, 9.5},
		{4.3996, 10.5},
		{4.4571, 11.5},
		{4.5575, 12.5},
	}},
	overjoy = {prefix = "oj", lo = 30.0495, hi = 6.3399, knots = {
		{3.9993, 1.5},
		{4.0357, 2.5},
		{4.0853, 3.5},
		{4.1622, 4.5},
		{4.2593, 5.5},
		{4.3306, 6.5},
		{4.5506, 7.5},
	}},
	normal = {prefix = "☆", lo = 2.9698, hi = 6.7225, knots = {
		{1.1042, 1.5},
		{1.485, 2.5},
		{1.7868, 3.5},
		{2.2248, 4.5},
		{2.3843, 5.5},
		{2.5592, 6.5},
		{2.7638, 7.5},
		{2.889, 8.5},
		{2.945, 9.5},
		{3.1389, 10.5},
		{3.258, 11.5},
		{3.4137, 12.5},
		{3.5561, 13.5},
	}},
	starlight = {prefix = "sr", lo = 1.7581, hi = 18.8214, knots = {
		{0.967, 1.5},
		{1.6093, 2.5},
		{2.1197, 3.5},
		{2.395, 4.5},
		{2.5729, 5.5},
		{2.6961, 6.5},
		{2.7931, 7.5},
		{2.8654, 8.5},
		{2.9985, 9.5},
		{3.0804, 10.5},
		{3.1883, 11.5},
		{3.2104, 12.5},
	}},
}
-- END PARAMS
function BMSCalcFileCurrent(str)
	return tonumber((str or ""):match('"calcVersion":(%d+)')) == BMSClearCalcVersion
end
local SCALE_ORDER = {"insane", "satellite", "stella", "overjoy"}

-- gauges 1 EASY, 2 GROOVE, 3 HARD, 4 EX HARD (this fork's LR2 values)
local GAIN = {1.2, 1.0, 0.1, 0.1}
local POOR = {-4.8, -6.0, -10.0, -20.0}
local EPOOR = {-1.6, -2.0, -2.0, -2.0}
-- for the debug view: where the expected EASY / GROOVE gauge has to end
BMSClearTarget = C.TARGET

local exp, log, floor, min, max = math.exp, math.log, math.floor, math.min, math.max

local function damageScale(total, notes)
	local fix1 = 10 / min(10, max(1, floor(total / 16) - 5))
	local fix2
	if notes <= 20 then fix2 = 10
	elseif notes < 30 then fix2 = 8 + .2 * (30 - notes)
	elseif notes < 60 then fix2 = 5 + .2 * (60 - notes) / 3
	elseif notes < 125 then fix2 = 4 + (125 - notes) / 65
	elseif notes < 250 then fix2 = 3 + .008 * (250 - notes)
	elseif notes < 500 then fix2 = 2 + .004 * (500 - notes)
	elseif notes < 1000 then fix2 = 1 + .002 * (1000 - notes)
	else fix2 = 1 end
	return max(fix1, fix2)
end

-- ln difficulty of every note, t (seconds) and col (0..6) sorted by time.
-- With parts, also each note's density, hand, jack and chord parts.

-- how much "x is under the cutoff g": 1 well under, 0 well over, a straight
-- ramp over g x (1 - RAMP) .. g x (1 + RAMP) in between (RAMP 0: x < g)
local function under(x, g)
	local r = C.RAMP
	if r <= 0 then return x < g and 1 or 0 end
	local v = (g * (1 + r) - x) / (2 * g * r)
	return v < 0 and 0 or (v > 1 and 1 or v)
end
-- how much "x is over the cutoff g" (RAMP 0: x > g)
local function over(x, g)
	if C.RAMP <= 0 then return x > g and 1 or 0 end
	return 1 - under(x, g)
end
-- a rule's weight w applied with strength s (0..1)
local function apply(w, s) return 1 + (w - 1) * s end

-- the pattern labels the calc gives notes, by number ("technical": odd jacks
-- and awkward delays, see the labels in noteDifficulty)
local LABELS = {"stream", "chordstream", "technical", "chordjack", "chord", "delay", "trill"}

-- technical on top of the note labels (labels only, not the rating), the same
-- as tech_labels in the site's tools/clearcalc.c:
--  * a stream / delay note whose rhythm is complex: around its row (TECH_HALF
--    gaps each way, a delay row counted with the row it is offset from)
--    TECH_ODD+ of the neighbouring gap pairs are at an odd ratio (not 1, 2 or 4
--    within 6%, e.g. 4:3 or 3:2: polyrhythms, mixed triplets) and the gaps come
--    in TECH_LENS+ different lengths (8% apart);
--  * a note in a spike second (1.4x the notes of a busy second, 8+ notes, the
--    debug view's SPIKES), unless it is a chordjack or chord note
local TECH_HALF, TECH_ODD, TECH_LENS, TECH_DELAY = 6, .35, 4, .045
local TECH_SIMPLE = {log(1), log(2), log(4), log(.5), log(.25)}
local function techLabels(t, lab)
	local n = #t
	if n < 2 then return end
	local mid, mt, M, prevRow = {}, {}, 0, 0
	for k = 1, n do
		if k == 1 or t[k] ~= t[k - 1] then
			if k == 1 or t[k] - prevRow >= TECH_DELAY then
				M = M + 1
				mt[M] = t[k]
			end
			prevRow = t[k]
		end
		mid[k] = M
	end
	if M > 4 then
		local NG, NR = M - 1, M - 2
		local lg, ok, odd, cx = {}, {}, {}, {}
		for j = 1, NG do lg[j] = log(max(mt[j + 1] - mt[j], 1e-3)) end
		for j = 1, NR do
			local g0, g1 = mt[j + 1] - mt[j], mt[j + 2] - mt[j + 1]
			ok[j] = g1 < .5 and g0 < .5
			local r, best = log(g1 / g0), 1e9
			for s = 1, 5 do best = min(best, math.abs(r - TECH_SIMPLE[s])) end
			odd[j] = ok[j] and best > .06
		end
		for m = 1, M do
			-- 0-based m0 = m - 1: pairs [a, b), gaps [a, gb)
			local m0 = m - 1
			local a, b = max(0, m0 - TECH_HALF), min(NR, m0 + TECH_HALF)
			local nok, nodd = 0, 0
			for j = a + 1, b do
				if ok[j] then nok = nok + 1 end
				if odd[j] then nodd = nodd + 1 end
			end
			if nok >= 4 then
				local w = {}
				for j = a + 1, min(NG, m0 + TECH_HALF) do w[#w + 1] = lg[j] end
				table.sort(w)
				local lens = 1
				for j = 2, #w do if w[j] - w[j - 1] > .08 then lens = lens + 1 end end
				cx[m] = nodd / nok >= TECH_ODD and lens >= TECH_LENS
			end
		end
		for k = 1, n do
			if (lab[k] == 1 or lab[k] == 6) and cx[mid[k]] then lab[k] = 3 end
		end
	end
	-- spikes
	local secs, S = {}, floor(t[n] - t[1]) + 1
	for s = 1, S do secs[s] = 0 end
	for k = 1, n do
		local s = floor(t[k] - t[1]) + 1
		secs[s] = secs[s] + 1
	end
	local srt = {}
	for s = 1, S do if secs[s] > 0 then srt[#srt + 1] = secs[s] end end
	table.sort(srt)
	local med = srt[max(1, floor(#srt * .75))] or 0
	for k = 1, n do
		local v = secs[floor(t[k] - t[1]) + 1]
		if med > 0 and v >= med * 1.4 and v >= 8 and lab[k] ~= 4 and lab[k] ~= 5 then lab[k] = 3 end
	end
end

-- ln difficulty of every note, t (seconds) and col (0..6) sorted by time,
-- and every note's pattern label (an index into LABELS). With parts, also
-- each note's density, hand, jack and chord parts.
-- The same steps as note_diff in the site's tools/clearcalc.c.
-- longest cycle the cycle rule looks for (rows), and a & b of two column masks (0..127)
local CYC_MAXP = 8
local function band(a, b)
	local r, bit = 0, 1
	for _ = 0, 6 do
		if a % 2 >= 1 and b % 2 >= 1 then r = r + bit end
		a, b, bit = math.floor(a / 2), math.floor(b / 2), bit * 2
	end
	return r
end

local function noteDifficulty(t, col, parts)
	local n = #t
	local ts, tl = C.TS, C.TL
	local ds, dl, h0, h1, last = 0, 0, 0, 0, t[1]
	local fat, prevChord2 = 0, 0
	local rollCol, rollDir, rollLen, rollf = -9, 0, 0, 0
	local chg = 0
	local crow = {}
	for c = 0, 6 do crow[c] = 0 end
	local lastCol, lastGap, dirty = {}, {}, {}
	for c = 0, 6 do lastCol[c], lastGap[c], dirty[c] = -1e9, 1e9, 9 end
	local prevMask, prevMask2, prevChord, prevI = -1, -2, 0, 1
	local prevCols = {}
	-- the last CYC_MAXP row masks (hist[1] the row before) and, per period p, how many rows in a
	-- row have repeated the row p back
	local hist, crun = {}, {}
	for p = 0, CYC_MAXP do hist[p], crun[p] = -1, 0 end
	local steady, stairCol, stairDir = 0, -9, 0
	local prevDt, cavg, cjf, altf = 1e9, 0, 0, 0
	local d, lab, rjNote = {}, {}, {}
	local i = 1
	while i <= n do
		-- a row: the notes less than CHORD_GAP after its first note
		local j = i
		while j <= n and t[j] - t[i] < max(C.CHORD_GAP, 1e-4) do j = j + 1 end
		local dt = t[i] - last
		last = t[i]
		local es, el = exp(-dt / ts), exp(-dt / tl)
		ds, dl, h0, h1 = ds * es, dl * el, h0 * es, h1 * es
		local chord = j - i
		local mask, c0, c1, rowL, rowR, ov = 0, 0, 0, 0, 0, 0
		for k = i, j - 1 do
			local c = col[k]
			mask = mask + 2 ^ c
			if prevCols[c] then ov = ov + 1 end
			if c < 3 then c0, rowL = c0 + 1, rowL + 1
			elseif c > 3 then c1, rowR = c1 + 1, rowR + 1
			else c0, c1 = c0 + .5, c1 + .5 end
		end
		local same = chord >= 2 and mask == prevMask
		-- a one-hand block jack: a hand plays the same 2+ notes as in the row before while the
		-- row as a whole changes (the other hand moves): the hand just pumps, OHB_W of the jack
		local ohb = {}
		for s = 0, 1 do
			local hm = math.floor(mask / (s == 1 and 16 or 1)) % 8
			local hp = prevMask > 0 and math.floor(prevMask / (s == 1 and 16 or 1)) % 8 or -1
			local bits = hm % 2 + math.floor(hm / 2) % 2 + math.floor(hm / 4) % 2
			ohb[s] = prevMask > 0 and mask ~= prevMask and bits >= 2 and hm == hp
		end
		-- a chord alternation: the row shares no key with the row before and the two together cover
		-- ALT_KEYS+ of the 7 keys (X..XXX. / .XX...X): the hands take turns like a big trill. In a
		-- stretch made mostly of it (recent share ALT_SHARE+) the row counts ALT_W in the densities
		local wAlt = (prevMask > 0 and ov == 0 and chord + prevChord >= C.ALT_KEYS) and under(dt, C.ALT_GAP) or 0
		local pc = prevCols
		prevCols = {}
		for k = i, j - 1 do prevCols[col[k]] = true end

		-- what kind of row this is (each a strength 0..1)
		local wSweep = under(dt, C.SWEEP_GAP)
		local wDelay = under(dt, C.DELAY_GAP) * (1 - under(prevDt, C.DELAY_GAP))
		local wBurst = under(dt, C.DELAY_GAP) * (1 - under(cavg, C.BURST_AVG))
		local wFast = (1 - wSweep) * under(dt, C.FAST_GAP) * under(prevDt, C.FAST_GAP)
		local wCj = (chord >= 3 and ov >= 2) and under(dt, C.CJ_GAP) or 0
		-- a cycle: the rows repeat the row p back (p 3..CYC_MAXP) and the p rows of one turn are
		-- all different columns (each column once per turn, 1:1), single notes or 2-chords; it is
		-- rolled through like a trill, fully once the run is CYC_REPS turns long
		local wCyc = 0
		for p = CYC_MAXP, 1, -1 do hist[p] = p > 1 and hist[p - 1] or prevMask end
		for p = 3, CYC_MAXP do
			crun[p] = (hist[p] >= 0 and mask == hist[p]) and crun[p] + 1 or 0
			if crun[p] > 0 and chord <= 2 then
				local u, ok = mask, true
				for q = 1, p - 1 do
					if hist[q] < 0 or band(u, hist[q]) ~= 0 then ok = false break end
					u = u + hist[q]
				end
				if ok then
					local s = math.min(1, crun[p] / (p * C.CYC_REPS))
					if s > wCyc then wCyc = s end
				end
			end
		end
		wCyc = wCyc * under(dt, C.CYC_GAP)
		local wMash = (prevMask2 >= 0 and mask == prevMask2 and ov == 0 and chord <= C.MASH_MAX) and under(dt, C.MASH_GAP) or 0
		if dt < C.STEADY_GAP * (1 + C.RAMP) and math.abs(dt - prevDt) <= C.STEADY_TOL * dt then steady = steady + 1 else steady = 0 end
		local wSteady = (steady >= C.STEADY_RUN and chord >= C.STEADY_CHORD) and under(dt, C.STEADY_GAP) or 0
		local sc = chord == 1 and col[i] or -9
		local sdir = (sc >= 0 and stairCol >= 0 and math.abs(sc - stairCol) == 1) and (sc - stairCol) or 0
		local wStair = (sdir ~= 0 and sdir == stairDir) and under(dt, C.STAIR_GAP) or 0
		stairCol, stairDir = sc, sdir

		-- recent chordjack share and average chord size (memory CS_MEM s)
		local ec = exp(-dt / C.CS_MEM)
		cjf = cjf * ec + wCj * (1 - ec)
		cavg = cavg * ec + chord * (1 - ec)
		-- recent share of alternation rows: only a sustained alternation (most rows) counts ALT_W
		altf = altf * ec + wAlt * (1 - ec)
		local wAltS = wAlt * (1 - wCj) * (C.ALT_SHARE > 0 and over(altf, C.ALT_SHARE) or 1)

		-- chordjack: a long run counts less, one mixed into other patterns more
		-- (up to CJ_MIXED_MAX notes, bigger blocks are palmed), a slow one is
		-- pumped with the wrist
		local cjm = max(C.CJ_RUN_MIN, 1 - C.CJ_RUN * cjf)
		if chord <= C.CJ_MIXED_MAX then cjm = cjm * apply(C.CJ_MIXED_W, under(cjf, C.CJ_MIXED)) end
		if dt > C.CJ_SLOW then cjm = cjm * (C.CJ_SLOW / dt) ^ C.CJ_SLOW_EXP end
		-- a delay right after a chord is a grace, in a chordjack section timed against it
		local delayW = C.DELAY_W
		if prevChord >= 2 and chord <= C.GRACE_MAX then
			delayW = delayW + (C.GRACE_W - C.DELAY_W) * min(1, cjf / C.GRACE_CJ)
		end
		-- a dense chordstream: chords of 3+ that move count less the bigger the recent chords
		local csw = 1
		if chord >= 3 and not same and cavg > C.CS_AVG then
			csw = apply(max(C.CS_MIN, 1 - C.CS_SLOPE * (cavg - C.CS_AVG)), under(dt, C.CS_GAP) * (1 - wCj))
		end

		-- single notes between chords (chord, single, chord, no shared key): the single counts
		-- BTW_S and the chord after it BTW_C, the hands just alternate
		local wBs = (prevChord >= 3 and chord == 1 and ov == 0) and under(dt, C.BTW_GAP) * (1 - wDelay) or 0
		local wBc = (chord >= 3 and prevChord == 1 and prevChord2 >= 3 and ov == 0) and under(dt, C.BTW_GAP) or 0
		-- a slow chord (rows CHSL_LO .. CHSL_HI apart) has to be read and hit on its own, nothing to
		-- mash: its size counts more, as far as its keys changed from the row before
		local slow = min(1, max(0, (dt - C.CHSL_LO) / (C.CHSL_HI - C.CHSL_LO))) * (1 - ov / chord)
		-- how much of the last half second had a changing rhythm (this gap 1.3x the one before or more, either way)
		local eb, rr = exp(-dt / .5), dt / max(prevDt, 1e-3)
		chg = chg * eb + (((rr > 1.3 or rr < .77) and dt < .12 and dt > .02) and 1 or 0) * (1 - eb)
		-- sustained rolls: single notes ROLLS_GAP apart or less running one way over the keys for 3+
		-- notes, turn after turn (1234 567 654 321): each run is hit like a chord. In a stretch made
		-- mostly of them (recent share ROLLS_SHARE+) they count ROLLS_W, density and jack
		local rc = chord == 1 and col[i] or -9
		local rd = (rc >= 0 and rollCol >= 0 and rc ~= rollCol) and (rc > rollCol and 1 or -1) or 0
		rollLen = rd == 0 and 0 or (rd == rollDir and rollLen + 1 or 1)
		rollDir, rollCol = rd, rc
		rollf = rollf * ec + (rollLen >= 2 and under(dt, C.ROLLS_GAP) or 0) * (1 - ec)
		local wRolls = chord == 1 and under(dt, C.ROLLS_GAP) * over(rollf, C.ROLLS_SHARE) * (1 - wCyc) or 0
		-- how many rows in a row (RUN3_GAP apart or less) each column was hit
		for c = 0, 6 do crow[c] = prevCols[c] and (dt < C.RUN3_GAP and crow[c] + 1 or 1) or 0 end

		-- the row's weight in the densities: every rule multiplies, in this order
		-- burst wins over delay, delay wins over sweep (one rhythm reading per row)
		local sBurst, sDelay, sSweep = wBurst, wDelay * (1 - wBurst), wSweep * (1 - wDelay) * (1 - wBurst)
		local rf = apply(C.SWEEP_W, sSweep) * apply(delayW, sDelay) * apply(C.BURST_W, sBurst)
			* apply(C.FAST_W, wFast) * apply(C.STEADY_W, wSteady) * apply(C.STAIR_W, wStair)
			* (same and C.SAME_DENS or 1) * apply(C.CJ_DENS * cjm, wCj) * csw * apply(C.MASH_W, wMash) * apply(C.CYC_W, wCyc)
			* apply(C.ALT_W, wAltS) * apply(C.BTW_S, wBs) * apply(C.BTW_C, wBc) * apply(C.ROLLS_W, wRolls) * (1 + C.TRANS_W * chg)
			-- faster rows need more than their share of the density (chordjacks have CJ_SLOW for this)
			* (C.SPEED_REF / min(max(dt, .04), .16)) ^ (C.SPEED_EXP * (1 - wCj))
		local a = C.CHORD_EXP + C.CHSL_E * slow
		local rw = chord ^ a * rf
		ds, dl = ds + rw, dl + rw
		fat = fat * exp(-dt / C.FAT_T) + rw
		if c0 > 0 then h0 = h0 + rf * c0 ^ a end
		if c1 > 0 then h1 = h1 + rf * c1 ^ a end
		local base = (1 - C.LONG_SHARE) * ds / ts + C.LONG_SHARE * dl / tl
		local jc = (chord >= C.JACK_CHORD and chord ^ (C.JACK_EXP - 1) or 1) * (same and C.SAME_JACK or 1)
			* apply(C.CJ_JACK * cjm, wCj)
		local jf = C.JACK_GAP
		for k = i, j - 1 do
			local c = col[k]
			local h = c < 3 and h0 or (c > 3 and h1 or .5 * (h0 + h1))
			local gap = t[k] - lastCol[c]
			local jack = (jf / max(gap, jf)) ^ C.JACK_CURVE / jf
			-- a roll / sweep row: the column comes back inside a rolling motion
			jack = jack * apply(C.ROLL_JACK, wSweep)
			-- a one-hand block jack (see ohb above): speed, not control
			if c ~= 3 and ohb[c > 3 and 1 or 0] then jack = jack * apply(C.OHB_W, under(gap, C.OHB_GAP)) end
			-- a column hit again in the very next row, outside a chordjack: RJ_W of the jack
			if pc[c] then jack = jack * apply(C.RJ_W, (1 - wCj) * under(dt, C.CJ_GAP)) end
			-- sustained rolls (see wRolls above)
			jack = jack * apply(C.ROLLS_W, wRolls)
			-- the third hit in a row or later, outside a chordjack
			if crow[c] >= 3 then jack = jack * apply(C.RUN3_W, 1 - wCj) end
			-- a minijack: the column's gap before was over MINI_RATIO times longer
			local miniR = lastGap[c] / gap
			local wMini, wOh = over(miniR, C.MINI_RATIO), 0
			jack = jack * apply(C.MINI_W, wMini)
			-- a one-hand jack: the hand hit at most OH_FILL other notes since this
			-- column's last hit and in this row, so it needs no control. OH_CS_W in a
			-- chordstream (recent average chord OH_AVG+), OH_ST_W in a stream
			if c ~= 3 and dirty[c] <= C.OH_FILL and (c < 3 and rowL or rowR) <= 1 + C.OH_FILL then
				local inCs = 1 - under(cavg, C.OH_AVG)
				wOh = under(gap, C.OH_GAP)
				jack = jack * apply(C.OH_ST_W + (C.OH_CS_W - C.OH_ST_W) * inCs, wOh)
			end
			lastGap[c], lastCol[c] = gap, t[k]
			local hand, ch = C.HAND_W * h / ts, C.CHORD_W * (chord - 1)
			local rest = base + hand + ch
			local jk = C.JACK_W * jack * jc
			if jk > C.JACK_CAP * rest then jk = C.JACK_CAP * rest + C.JACK_OVER * (jk - C.JACK_CAP * rest) end
			-- fatigue: a hard part after a rest is easier than one at the end of a long hard stretch
			d[k] = (rest + jk) * min(max(fat / C.FAT_T / base, .15), 1.2) ^ C.FAT_EXP
			rjNote[k] = pc[c] == true
			-- labels only, not the rating:
			-- chordjack (4): a chordjack row, or a column hit again in the very
			-- next row when either row is a chord;
			-- technical (3): a delay / grace on a jacked column or a grace in a
			-- chordjack section, a single-note jack (the column in the very next
			-- row, not a chord), a minijack (that column's gap before was 3x+
			-- longer), and a very fast jack (under 120 ms) that is half the note's
			-- difficulty; a column coming back after a few rows of a chordstream is
			-- just chordstream
			local l
			local jacked = gap < .25 and jk >= .25 * d[k]
			local rj = rjNote[k] and dt < .25
			if wCj >= .5 then l = 4
			elseif wDelay >= .5 then
				l = (jacked or (prevChord >= 2 and chord <= C.GRACE_MAX and cjf >= .5 * C.GRACE_CJ)) and 3 or 6
			elseif rj then
				l = (miniR >= 3 or (chord < 2 and prevChord < 2)) and 3 or 4
			elseif gap < .12 and (jk >= .5 * d[k] or (jacked and (wMini >= .5 or wOh >= .5))) then l = 3
			elseif wMash >= .5 then l = 7
			elseif chord >= 3 and under(dt, C.CS_GAP) < .5 then l = 5
			else l = cavg >= 1.8 and 2 or 1 end
			lab[k] = l
			if parts then parts[k] = {base, hand, jk, ch} end
		end
		-- a delay row and the row it is offset from are one delay
		if wDelay >= .5 then
			for k = prevI, i - 1 do
				if lab[k] == 1 or lab[k] == 2 then lab[k] = 6 end
			end
		end
		-- the other columns of each hand that played in this row get one more
		-- note since their last hit
		for k = i, j - 1 do
			local c = col[k]
			if c ~= 3 then
				local lo = c < 3 and 0 or 4
				for c2 = lo, lo + 2 do
					if c2 ~= c then dirty[c2] = dirty[c2] + 1 end
				end
			end
		end
		for k = i, j - 1 do dirty[col[k]] = 0 end
		prevMask2, prevMask, prevChord2, prevChord, prevDt = prevMask, mask, prevChord, chord, dt
		prevI = i
		i = j
	end
	-- luck: a note over LUCK_SPIKE x the chart's median note (LUCK_FLOW x for a
	-- note whose column was not in the row just before: a stream or trill note)
	-- keeps LUCK_KEEP of the excess
	if n > 10 then
		local sorted = {}
		for k = 1, n do sorted[k] = d[k] end
		table.sort(sorted)
		local med = sorted[floor(n / 2) + 1]
		for k = 1, n do
			local cp = ((C.LUCK_FLOW > 0 and not rjNote[k]) and C.LUCK_FLOW or C.LUCK_SPIKE) * med
			if d[k] > cp then d[k] = cp + C.LUCK_KEEP * (d[k] - cp) end
		end
	end
	-- stamina: the seconds with at least half the notes of a busy second (the
	-- mean of the busier half of all seconds). A chart that keeps going is
	-- harder than one with breaks
	if n > 1 and C.STAM_EXP ~= 0 then
		local S = floor(t[n] - t[1]) + 1
		local sec, srt = {}, {}
		for q = 1, S do sec[q] = 0 end
		for k = 1, n do local q = floor(t[k] - t[1]) + 1; sec[q] = sec[q] + 1 end
		for q = 1, S do srt[q] = sec[q] end
		table.sort(srt)
		local half, busy, act = max(floor(S / 2), 1), 0, 0
		for q = 0, half - 1 do busy = busy + srt[S - q] end
		busy = busy / half
		for q = 1, S do if sec[q] >= .5 * busy then act = act + 1 end end
		local f = (max(act, 10) / C.STAM_REF) ^ C.STAM_EXP
		for k = 1, n do d[k] = d[k] * f end
	end
	-- a short chart (under SHORT_LEN s of notes) can be mashed through, it is
	-- no stamina test: every note counts (length / SHORT_LEN)^SHORT_EXP
	if n > 1 and t[n] - t[1] < C.SHORT_LEN then
		local f = (max(t[n] - t[1], 1) / C.SHORT_LEN) ^ C.SHORT_EXP
		for k = 1, n do d[k] = d[k] * f end
	end
	for k = 1, n do d[k] = log(d[k]) end
	techLabels(t, lab)
	return d, lab
end


-- runs the expected gauge g (1 EASY, 2 GROOVE, 3 HARD) at skill lnS; with
-- trace, keeps the gauge and the miss chance at every note
local function clears(ld, g, lnS, gain, poor, trace, sum)
	local k = C.MISS_K
	local v = g >= 3 and 100 or 20
	local var = 0
	local dead = false
	for i = 1, #ld do
		local p = 1 / (1 + exp(-k * (ld[i] - lnS)))
		if dead then
			v = 0
		elseif g >= 3 then
			if p > C.HARD_MISS_MAX then p = C.HARD_MISS_MAX end
			-- HARD takes less damage under 32%, EX HARD does not
			local dmg = poor * ((g == 3 and v < 32) and .6 or 1)
			v = v + (1 - p) * gain + p * dmg
			var = var + p * (1 - p) * (gain - dmg) ^ 2
			if v > 100 then v, var = 100, 0 end
			if v - C.HARD_Z * var ^ .5 < 2 then
				if not trace then return false end
				v, dead = 0, true
			end
		elseif sum then
			-- no cap, but the gauge never goes under 2%: a bad middle is not carried
			-- past the floor, the gauge can still be won back at the end
			v = v + (1 - p) * gain + p * poor
			if v < 2 then v = 2 end
		else
			v = v + (1 - p) * gain + p * poor
			if v > 100 then v = 100 elseif v < 2 then v = 2 end
		end
		if trace then
			trace.gauge[i], trace.miss[i] = v, p
		end
	end
	if g >= 3 then return not dead end
	return v >= (sum and 80 or C.TARGET)
end

-- piecewise linear through knots {x, y}, straight lines past the ends
local function through(x, m)
	local k = m.knots
	if x <= k[1][1] then return k[1][2] + (x - k[1][1]) * m.lo end
	for i = 2, #k do
		if x <= k[i][1] then
			return k[i - 1][2] + (x - k[i - 1][1]) * (k[i][2] - k[i - 1][2]) / (k[i][1] - k[i - 1][1])
		end
	end
	return k[#k][2] + (x - k[#k][1]) * m.hi
end

-- level of a gauge's needed skill (g 1 EASY, 2 GROOVE, 3 HARD, 4 EX HARD) on a scale
local function toLevel(lnS, g, sc)
	if g >= 3 then lnS = through(lnS, HARD_MAP) end
	return through(lnS, sc or SCALES.insane)
end

local function toStar(lnS, g) return toLevel(lnS, g, SCALES.insane) end

-- Satellite and Stella are one table: sl0..sl12, then st0 is the level after
-- sl12. On either scale a level under the Stella range (below st 0, so no
-- negative st levels) is shown as sl and one from st 0 up as st. Returns the level and its prefix.
local function shownLevel(lnS, g, sc)
	if sc == SCALES.satellite or sc == SCALES.stella then
		local st = toLevel(lnS, g, SCALES.stella)
		if st >= 0 then return st, "st" end
		return toLevel(lnS, g, SCALES.satellite), "sl"
	end
	return toLevel(lnS, g, sc), sc.prefix
end

-- Normal (☆) and Starlight (sr): the tables under the lowest levels. A level
-- under ★1 on the insane scale is shown as ☆ (Normal, ☆12 sits around ★0.4
-- and ☆13 around ★4) and one under sl0 on the Satellite scale as sr
-- (Starlight, sr12 sits around sl-0.5), so no minus levels are shown. Only
-- the text changes: the numbers getBMSClearDifficulty / getBMSSiteRating give
-- stay on their own scale (ratings, sorting and the site use them).
local function fromLevel(y, m)
	local k = m.knots
	if y <= k[1][2] then return k[1][1] + (y - k[1][2]) / m.lo end
	for i = 2, #k do
		if y <= k[i][2] then
			return k[i - 1][1] + (y - k[i - 1][2]) * (k[i][1] - k[i - 1][1]) / (k[i][2] - k[i - 1][2])
		end
	end
	return k[#k][1] + (y - k[#k][2]) / m.hi
end
local LOW = {
	sp = {below = 1, scale = "insane", low = "normal"},
	["\226\152\133"] = {below = 1, scale = "insane", low = "normal"}, -- ★
	sl = {below = 0, scale = "satellite", low = "starlight"},
}
-- the level and prefix to show for a level v with prefix ("sp", "★", "sl",
-- "st", "oj"): ☆ under ★1, sr under sl0, else v and the prefix unchanged
function BMSLowLevel(v, prefix)
	local lw = v and LOW[prefix or ""]
	if not lw or v >= lw.below or not SCALES[lw.low] then return v, prefix end
	local low = SCALES[lw.low]
	return max(0, through(fromLevel(v, SCALES[lw.scale]), low)), low.prefix
end
-- the text of a level: prefix and number (fmt, default "%.1f"), ☆ / sr under
-- the lowest levels (BMSLowLevel); other levels never under -9.9
function BMSLevelText(v, prefix, fmt)
	if v == nil then return nil end
	local lv, pre = BMSLowLevel(v, prefix)
	return (pre or "") .. string.format(fmt or "%.1f", max(lv, -9.9))
end
-- a ★ value (insane scale) as text: "★12.3", or "☆11.8" under ★1
function BMSStarText(v, fmt)
	return BMSLevelText(v, "\226\152\133", fmt)
end

local function gaugeChanges(g, total, n)
	if g < 3 then
		local r = total / n
		if C.TOTAL_CAP > 0 and r > C.TOTAL_CAP then r = C.TOTAL_CAP + C.TOTAL_KEEP * (r - C.TOTAL_CAP) end
		-- the TOTAL per note matters less in play than on paper: pulled toward a normal .21
		r = .21 * (r / .21) ^ (1 - C.TOTAL_PULL)
		return GAIN[g] * r, POOR[g] + C.EPOOR_SHARE * EPOOR[g]
	end
	return GAIN[g], (POOR[g] + C.EPOOR_SHARE * EPOOR[g]) * damageScale(total, n)
end

local function defaultTotal(total, n)
	if not total or total <= 0 then
		return 160 + (n + min(max(n - 400, 0), 200)) * .16
	end
	return total
end

local function search(ld, g, gain, poor, sum)
	local lo, hi = log(0.05), log(500)
	for _ = 1, 32 do
		local mid = .5 * (lo + hi)
		if clears(ld, g, mid, gain, poor, nil, sum) then hi = mid else lo = mid end
	end
	return .5 * (lo + hi)
end

local function neededSkill(ld, g, gain, poor)
	local s = search(ld, g, gain, poor)
	if g < 3 and C.SUM_W > 0 then
		s = (1 - C.SUM_W) * s + C.SUM_W * search(ld, g, gain, poor, true)
	end
	return s
end

-- skill (ln) a gauge needs: g 1 EASY, 2 GROOVE, 3 HARD, 4 EX HARD
function bmsClearSkills(t, col, total)
	local n = #t
	if n < 2 then return nil end
	local ld = noteDifficulty(t, col)
	total = defaultTotal(total, n)
	local out = {}
	for g = 1, 4 do
		out[g] = neededSkill(ld, g, gaugeChanges(g, total, n))
	end
	return out
end

function bmsClearStars(t, col, total)
	local s = bmsClearSkills(t, col, total)
	if not s then return nil end
	return toStar(s[1], 1), toStar(s[2], 2), toStar(s[3], 3)
end

-- the notes (time, column) of a 7k chart at a music rate
local function readNotes(steps, rate)
	local nd = steps:GetNonEmptyNoteData()
	local etaner = steps:GetETANER()
	local rows = nd and nd[1]
	if not rows or #rows == 0 or #etaner ~= #rows then return nil end
	local t, col = {}, {}
	for i = 1, #rows do
		local time = etaner[i].time / rate
		for c = 0, 6 do
			local tr = nd[c + 2]
			local v = tr and tr[i]
			-- taps and long note heads, a long note counts once like in BMS
			if v == 1 or v == 2 then
				t[#t + 1] = time
				col[#col + 1] = c
			end
		end
	end
	return t, col
end

-- the table a chart is in, from its pack name ("BMS2SM - sl05", "- SP12")
local PACKS = {sp = "insane", sl = "satellite", st = "stella", overjoy = "overjoy"}
local function chartScale(steps)
	local ok, group = pcall(function()
		return SONGMAN:GetSongByChartKey(steps:GetChartKey()):GetGroupName()
	end)
	local name = ok and group and group:lower():match("^bms2sm %- (%a+)")
	return SCALES[PACKS[name] or "insane"]
end

local function isCalcSteps(steps)
	if not steps or steps:GetStepsType() ~= "StepsType_Kb7_Single" then return false end
	return not (isO2JamSteps and isO2JamSteps(steps))
end

-- Which table's scale the levels are shown on: nil for the chart's own
-- table, or one of SCALE_ORDER. Clicking the EASY / HARD numbers cycles it.
BMSClearScale = BMSClearScale or nil

function cycleBMSClearScale(dir)
	local i = 0
	for k, name in ipairs(SCALE_ORDER) do
		if name == BMSClearScale then i = k end
	end
	i = (i + (dir or 1)) % (#SCALE_ORDER + 1)
	BMSClearScale = SCALE_ORDER[i] -- 0 -> nil: the chart's own table
	return BMSClearScale
end

local function shownScale(steps)
	return BMSClearScale and SCALES[BMSClearScale] or chartScale(steps)
end

-- EASY, GROOVE and HARD clear levels of a chart at a music rate, on the
-- scale picked above, then the prefix ("sp", "sl", "st", "oj") of EASY, HARD
-- and GROOVE (sl / st can differ per gauge, see shownLevel).
-- nil for charts that are not 7k BMS (O2Jam charts play on their own gauge)
local cache = {}

-- The game's own numbers for a chart at 1.0x: the same calc in C
-- (src/Etterna/Models/BMS, the site's clearcalc.c) runs on every 7k chart
-- while songs load, like Etterna's MSD, and the song cache keeps them. Only
-- used when they come from this calc version (a game built before a calc
-- update has older ones). Returns found, {EASY, GROOVE, HARD skill} and the
-- label weights (both nil when the chart has too few notes), or nothing.
local function gameNumbers(steps)
	if not steps.GetBMSClearCache then return false end
	local v, sk, w = steps:GetBMSClearCache()
	if v ~= BMSClearCalcVersion then return false end
	return true, sk, w
end
-- The same numbers from the game's C calc at any rate (from the song cache at
-- 1.0x, worked out from the notes once per chart and rate otherwise): the Lua
-- calc below took up to 230 ms a chart and the song select froze for it.
-- Returns the skills (EASY, GROOVE, HARD; no EX HARD, which then shows as
-- HARD), false when the chart has too few notes, nil when the game can't.
local function engineSkills(steps, rate)
	if not steps.GetBMSClearSkills then return nil end
	local v, sk = steps:GetBMSClearSkills(rate)
	if v ~= BMSClearCalcVersion then return nil end
	if not sk then return false end
	return {sk[1], sk[2], sk[3]}
end
function getBMSClearDifficulty(steps, rate)
	-- res extensa: a DP 14K chart on the DP tables' δ / ★ (Scripts/DPClearCalc.lua)
	if isDPSteps and isDPSteps(steps) and getDPClearDifficulty then
		return getDPClearDifficulty(steps, rate)
	end
	if not isCalcSteps(steps) then return nil end
	rate = rate or 1
	local key = steps:GetChartKey() .. "@" .. string.format("%.2f", rate)
	local sk = cache[key]
	if not sk then
		local esk = engineSkills(steps, rate)
		if esk == false then return nil end
		if esk then
			sk = esk
		else
			local t, col = readNotes(steps, rate)
			if not t then return nil end
			sk = bmsClearSkills(t, col, steps:GetBMSTotal())
			if not sk then return nil end
		end
		cache[key] = sk
	end
	local sc = shownScale(steps)
	local e, pe = shownLevel(sk[1], 1, sc)
	local gr, pg = shownLevel(sk[2], 2, sc)
	-- EASY never shows above HARD: a HARD clear gives the EASY lamp too (a tiny
	-- TOTAL makes the EASY gauge the harder one in the model; HARD, which TOTAL
	-- does not touch, keeps its own level)
	local hs = through(sk[3], HARD_MAP)
	local h, ph = shownLevel(hs, 1, sc)
	if sk[1] > hs then e, pe = h, ph end
	if sk[2] > hs then gr, pg = h, ph end
	-- EX HARD (never under HARD), and its prefix, after the others
	local ex, px = shownLevel(through(max(sk[4] or sk[3], sk[3]), HARD_MAP), 1, sc)
	return e, gr, h, pe, ph, pg, ex, px
end

-- The chart's Good enough rating as the ranking site keeps it: EASY and HARD
-- level at 1.0x on the insane ★ scale, whatever scale is shown (the same
-- numbers the site's tools/calcrating.py writes to public/calcrating.json).
-- The game sends it for unranked charts, which the site has no rating for.
function getBMSSiteRating(steps)
	if not isCalcSteps(steps) then return nil end
	local key = steps:GetChartKey() .. "@1.00"
	local sk = cache[key]
	if not sk then
		local found, gsk = gameNumbers(steps)
		if found then
			if not gsk then return nil end
			local hs = through(gsk[3], HARD_MAP)
			return toStar(min(gsk[1], hs), 1), toStar(hs, 1)
		end
		local t, col = readNotes(steps, 1)
		if not t then return nil end
		sk = bmsClearSkills(t, col, steps:GetBMSTotal())
		if not sk then return nil end
		cache[key] = sk
	end
	local hs = through(sk[3], HARD_MAP)
	return toStar(min(sk[1], hs), 1), toStar(hs, 1)
end


---------------------------------------------------------------------------
-- debug view: everything the calc saw, and the patterns in the chart
---------------------------------------------------------------------------

-- pattern kinds, in the order the debug view lists them
BMSCalcPatterns = {
	{key = "stream", name = "STREAMS", color = "#80ff80"},
	{key = "chordstream", name = "CHORDSTREAMS", color = "#40e0d0"},
	{key = "technical", name = "TECHNICAL", color = "#ff6060"},
	{key = "chordjack", name = "CHORDJACKS", color = "#ff9a40"},
	{key = "chord", name = "CHORDS", color = "#ffd040"},
	{key = "delay", name = "DELAY", color = "#c080ff"},
	{key = "trill", name = "TRILLS", color = "#6aa8ff"},
	{key = "spike", name = "SPIKES", color = "#ff60ff"},
	{key = "bpm", name = "BPM / STOPS", color = "#ffffff"},
}

-- Patterns of a chart: every note's label is the one the calc itself gave it
-- (noteDifficulty), so the debug view and the skillsets show what the calc saw:
--   CHORDJACKS: a chordjack row (see CJ_GAP), or a column hit again in the
--     very next row when either row is a chord
--   TECHNICAL: a single-note jack, a minijack, a very fast jack (under 120 ms),
--     a delay / grace on a jacked column or in a chordjack section
--   DELAY: a delay / grace row (see DELAY_GAP) and the row it is offset from
--   TRILLS: a mashable alternation (see MASH_GAP)
--   CHORDS: a slow row of 3+ notes
--   otherwise CHORDSTREAMS when the recent average chord is 1.8+, else STREAMS
-- SPIKES (seconds with 1.4x the notes of a busy second) and BPM / STOPS come
-- on top of that. Returns [from, to] time ranges per kind, and every note's
-- kinds (noteKinds[i][key] = true).
local function findPatterns(t, col, steps, rate, labels)
	local n = #t
	local found, noteKinds = {}, {}
	for _, k in ipairs(BMSCalcPatterns) do found[k.key] = {} end
	for i = 1, n do noteKinds[i] = {} end
	local function mark(kind, a, b)
		local list = found[kind]
		local last = list[#list]
		-- the same kind closer than 300 ms is one range
		if last and a >= last[1] and a - last[2] < .3 then
			last[2] = max(last[2], b)
		else
			list[#list + 1] = {a, b}
		end
	end
	if not labels then
		local _
		_, labels = noteDifficulty(t, col)
	end
	for k = 1, n do
		local kind = LABELS[labels[k]]
		mark(kind, t[k], t[k])
		noteKinds[k][kind] = true
	end

	-- spikes: seconds with 1.4x the notes of a busy second of the chart
	local first, lastT = t[1], t[n]
	local secs = {}
	for k = 1, floor(lastT - first) + 1 do secs[k] = 0 end
	for k = 1, n do
		local s = floor(t[k] - first) + 1
		secs[s] = secs[s] + 1
	end
	local sorted = {}
	for _, v in ipairs(secs) do if v > 0 then sorted[#sorted + 1] = v end end
	table.sort(sorted)
	-- the busy part of the chart, not its breaks: 3/4 of its seconds
	local median = sorted[max(1, floor(#sorted * .75))] or 0
	for k = 1, n do
		local v = secs[floor(t[k] - first) + 1]
		if median > 0 and v >= median * 1.4 and v >= 8 then
			noteKinds[k].spike = true
		end
	end
	for k, v in ipairs(secs) do
		if median > 0 and v >= median * 1.4 and v >= 8 then
			mark("spike", first + k - 1, first + k)
		end
	end
	-- BPM changes and stops from the timing data, and the notes within a
	-- second after them
	local td = steps:GetTimingData()
	local function each(list, f)
		for k, s in ipairs(list or {}) do
			local beat, value = tostring(s):match("([%d%.%-]+)=([%d%.%-]+)")
			if beat then f(k, tonumber(beat), tonumber(value)) end
		end
	end
	local changes = {}
	each(td:GetBPMsAndTimes(), function(k, beat)
		if k > 1 then
			changes[#changes + 1] = {td:GetElapsedTimeFromBeat(beat) / rate, 0}
		end
	end)
	each(td:GetStops(), function(_, beat, len)
		changes[#changes + 1] = {td:GetElapsedTimeFromBeat(beat) / rate, max(len or 0, 0) / rate}
	end)
	table.sort(changes, function(x, y) return x[1] < y[1] end)
	for _, c in ipairs(changes) do
		mark("bpm", c[1], c[1] + c[2])
		for k = 1, n do
			if t[k] >= c[1] and t[k] <= c[1] + c[2] + 1 then noteKinds[k].bpm = true end
		end
	end
	return found, noteKinds
end

-- everything for the debug view, nil when the calc does not rate the chart
function getBMSClearDebug(steps, rate)
	if not isCalcSteps(steps) then return nil end
	rate = rate or 1
	local t, col = readNotes(steps, rate)
	if not t or #t < 2 then return nil end
	local n = #t
	local parts = {}
	local ld, labels = noteDifficulty(t, col, parts)
	local total = defaultTotal(steps:GetBMSTotal(), n)
	local sc = shownScale(steps)
	local dbg = {t = t, col = col, ld = ld, parts = parts, total = total, notes = n, gauges = {}, prefix = sc.prefix}
	for g = 1, 4 do
		local gain, poor = gaugeChanges(g, total, n)
		-- a hair above the needed skill, where the gauge just clears
		local s = neededSkill(ld, g, gain, poor) + 1e-6
		local trace = {gauge = {}, miss = {}}
		clears(ld, g, s, gain, poor, trace)
		local lv, pre = shownLevel(s, g, sc)
		dbg.gauges[g] = {skill = s, star = lv, prefix = pre, gain = gain, poor = poor, gauge = trace.gauge, miss = trace.miss}
	end
	local ok, found, kinds = pcall(findPatterns, t, col, steps, rate, labels)
	dbg.patterns = ok and found or {}
	dbg.noteKinds = ok and kinds or {}
	if not ok then dbg.patternError = tostring(found) end
	return dbg
end

---------------------------------------------------------------------------
-- the linear scale and the player rating
---------------------------------------------------------------------------
-- The calc's skill is linear in speed: the same chart at 1.1x needs about
-- 1.22 x ln 1.1 more (ln) skill. The linear rating unrolls it, so a rating
-- 10% higher is about 10% harder (like MSD): exp(lnS / LIN_EXP), scaled so
-- that ★20 is 20.0. It is one more scale, worked out from the ★ value.
local LIN_EXP, LIN_AT = 1.22, 20

-- the (ln) skill of a ★ level: the insane scale backwards
local function fromStar(s)
	local m = SCALES.insane
	local k = m.knots
	if s <= k[1][2] then return k[1][1] + (s - k[1][2]) / m.lo end
	for i = 2, #k do
		if s <= k[i][2] then
			return k[i - 1][1] + (s - k[i - 1][2]) * (k[i][1] - k[i - 1][1]) / (k[i][2] - k[i - 1][2])
		end
	end
	return k[#k][1] + (s - k[#k][2]) / m.hi
end

function BMSStarToLinear(s)
	if s == nil then return nil end
	return LIN_AT * exp((fromStar(s) - fromStar(LIN_AT)) / LIN_EXP)
end

function BMSLinearToStar(v)
	if v == nil or v <= 0 then return nil end
	return through(fromStar(LIN_AT) + LIN_EXP * log(v / LIN_AT), SCALES.insane)
end

-- erfc (Numerical Recipes erfcc, error under 1.2e-7); the same in public/app.js
local function erfc(x)
	local z = math.abs(x)
	local t = 1 / (1 + 0.5 * z)
	local r = t * exp(-z * z - 1.26551223 + t * (1.00002368 + t * (0.37409196 + t * (0.09678418 + t * (-0.18628806
		+ t * (0.27886807 + t * (-1.13520398 + t * (1.48851587 + t * (-0.82215223 + t * 0.17087277)))))))))
	return x >= 0 and r or 2 - r
end

-- the player's rating, Etterna style, from the clear ratings (★) of their
-- charts (each once, at its best lamp): on the linear scale, the rating r
-- where the clears above it add up to 2^(r / 10) (a clear x counts
-- 2 / erfc(0.1 (x - r)) - 2, nothing when x is under r), found the way
-- Etterna does it. Returns the rating in ★, on the linear scale, and how
-- many clears are above it; nil with no clears.
function BMSAggregateRating(stars)
	local xs = {}
	for _, s in ipairs(stars or {}) do
		if s then xs[#xs + 1] = BMSStarToLinear(s) end
	end
	if #xs == 0 then return nil end
	local r, res = 0, 10.24
	for it = 1, 11 do
		local sum
		repeat
			r = r + res
			sum = 0
			for _, x in ipairs(xs) do sum = sum + max(0, 2 / erfc(0.1 * (x - r)) - 2) end
		until 2 ^ (r * 0.1) >= sum
		if it < 11 then r, res = r - res, res / 2 end
	end
	local n = 0
	for _, x in ipairs(xs) do if x > r then n = n + 1 end end
	return BMSLinearToStar(r), r, n
end

---------------------------------------------------------------------------
-- the chart's main skillset, for song select: the pattern labels the calc
-- gives the notes, grouped into four skillsets (SKILLSET_OF: streams, delays
-- and trills are delay, chords and chordjacks are chordjack), weighted by how hard each note is to the calc (squared), so the hard part
-- of the chart decides, not its easy filler. Returns up to two
-- {key, name, share} sorted by share (the second only when it has half the
-- first's share or more), nil when the calc does not rate the chart.
---------------------------------------------------------------------------

local SKILLSET_OF = {
	stream = "delay", delay = "delay", trill = "delay", chordstream = "chordstream",
	chord = "chordjack", chordjack = "chordjack", technical = "technical",
}
local skillsetCache = {}

function getBMSMainSkillsets(steps, rate)
	if not isCalcSteps(steps) then return nil end
	rate = rate or 1
	local key = steps:GetChartKey() .. "@" .. string.format("%.2f", rate)
	local hit = skillsetCache[key]
	if hit ~= nil then return hit or nil end
	skillsetCache[key] = false
	local sums, all = {}, 0
	local found, gsk, gw
	if rate == 1 then found, gsk, gw = gameNumbers(steps) end
	if found then
		-- the game worked the weights out while songs loaded
		if not gw then return nil end
		for i = 1, #LABELS do
			local w = gw[i] or 0
			local kind = SKILLSET_OF[LABELS[i]]
			all = all + w
			if w > 0 then sums[kind] = (sums[kind] or 0) + w end
		end
	else
		local t, col = readNotes(steps, rate)
		if not t or #t < 2 then return nil end
		local ok, ld, labels = pcall(noteDifficulty, t, col)
		if not ok or not ld then return nil end
		for k = 1, #t do
			-- the hard notes decide: each note weighs its difficulty squared
			local w = exp(2 * ld[k])
			local kind = SKILLSET_OF[LABELS[labels[k]]]
			all = all + w
			sums[kind] = (sums[kind] or 0) + w
		end
	end
	if all <= 0 then return nil end
	-- chordstream and chordjack exclude each other: chordjack keeps the chart
	-- when it has CJ_OVER_CS of chordstream's share or more (its jacks are what
	-- make such a chart hard), else chordstream (calcskills.py does the same)
	if (sums.chordjack or 0) >= 0.75 * (sums.chordstream or 0) then
		sums.chordstream = nil
	else
		sums.chordjack = nil
	end
	local list = {}
	for kind, s in pairs(sums) do
		list[#list + 1] = {key = kind, name = kind, share = s / all}
	end
	if #list == 0 then return nil end
	table.sort(list, function(a, b) return a.share > b.share end)
	local res = {list[1]}
	if list[2] and list[2].share >= list[1].share * .5 then res[2] = list[2] end
	skillsetCache[key] = res
	return res
end

-- the color of a pattern kind (the debug view's)
function getBMSPatternColor(key)
	for _, k in ipairs(BMSCalcPatterns) do
		if k.key == key then return k.color end
	end
	return "#ededed"
end

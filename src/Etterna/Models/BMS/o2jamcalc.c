// O2Jam level calc: the BMS clear calc v55 note model (copied, its own settings) plus long notes
// and an O2Jam survival gauge. Settings: o2model.json. The BMS calc is not touched.
// (v55 header follows)
// The clear calc: how hard a 7k chart is to EASY, GROOVE and HARD clear.
// The theme's Scripts/BMSClearCalc.lua (Themes/_fallback) is the same calc in Lua, line for line.
// The settings come from tools/calcmodel.json: tools/gen_calc.py writes the list below and the
// Lua settings block from it, so both always use the same names and numbers.
//
// Build: gcc -O2 -shared -fPIC -o clearcalc.so clearcalc.c -lm
#include <math.h>
#include <stdlib.h>
#include <string.h>
#define CYC_MAXP 8
#include "o2shape.h"

// BEGIN PARAMS (written by gen_calc.py from calcmodel.json, do not edit by hand)
enum {
	TS, TL, LONG_SHARE, HAND_W, JACK_W, MISS_K, EPOOR_SHARE, JACK_GAP,
	CHORD_W, CHORD_EXP, HARD_Z, TARGET, SUM_W, HARD_MISS_MAX, TOTAL_CAP, TOTAL_KEEP,
	SHORT_LEN, SHORT_EXP, CHORD_GAP, RAMP, SWEEP_GAP, SWEEP_W, ROLL_JACK, DELAY_GAP,
	DELAY_W, GRACE_W, GRACE_MAX, GRACE_CJ, BURST_W, BURST_AVG, FAST_GAP, FAST_W,
	STEADY_GAP, STEADY_TOL, STEADY_RUN, STEADY_CHORD, STEADY_W, STAIR_GAP, STAIR_W, MASH_GAP,
	MASH_MAX, MASH_W, JACK_CHORD, JACK_EXP, SAME_JACK, SAME_DENS, CJ_GAP, CJ_JACK,
	CJ_DENS, CS_MEM, CJ_RUN, CJ_RUN_MIN, CJ_MIXED, CJ_MIXED_W, CJ_MIXED_MAX, CJ_SLOW,
	CJ_SLOW_EXP, CS_GAP, CS_AVG, CS_SLOPE, CS_MIN, JACK_CURVE, MINI_RATIO, MINI_W,
	JACK_CAP, JACK_OVER, OH_GAP, OH_FILL, OH_AVG, OH_CS_W, OH_ST_W, LUCK_SPIKE,
	LUCK_KEEP, LUCK_FLOW, CYC_GAP, CYC_W, CYC_REPS, ALT_GAP, ALT_DIFF, ALT_W,
	OHB_W, OHB_GAP, CS_EXPD, LUCK_JACK,
	LN_TAIL_D, LN_HOLD_W, LN_HOLD_X, O2_GAIN, O2_MISS, O2_Z, O2_RATE, O2_MIX, LN_HEAD_W,
	LN_SHORT, LN_SHORT_EXP, TAP_D, FULL_CHORD, FULL_W, LN_SHORT_MIN, LN_TAIL_MIN, TAP_EXP, SLAM_GAP, SLAM_W, SLAM_TAILS, TAP_LN, SLAM_TGAP,
	MRG_GAP, OVL_W, OVL_AFT, VIB_GAP, VIB_RUN, VIB_W, VIB_AFT, AFT_MEM, LNJ_GAP, LNJ_W, HOLD_LEN, HOLD_EXP, MRG_GAP2, HOLD_ADD, TAIL_ADD, MRG_SPAN, MRG_COLS, MRG_ISO, MRG_ROLL, SHAPE_W,
	NPARAM
};
static const char* PARAM_NAMES[NPARAM] = {
	"TS", "TL", "LONG_SHARE", "HAND_W", "JACK_W", "MISS_K", "EPOOR_SHARE", "JACK_GAP",
	"CHORD_W", "CHORD_EXP", "HARD_Z", "TARGET", "SUM_W", "HARD_MISS_MAX", "TOTAL_CAP", "TOTAL_KEEP",
	"SHORT_LEN", "SHORT_EXP", "CHORD_GAP", "RAMP", "SWEEP_GAP", "SWEEP_W", "ROLL_JACK", "DELAY_GAP",
	"DELAY_W", "GRACE_W", "GRACE_MAX", "GRACE_CJ", "BURST_W", "BURST_AVG", "FAST_GAP", "FAST_W",
	"STEADY_GAP", "STEADY_TOL", "STEADY_RUN", "STEADY_CHORD", "STEADY_W", "STAIR_GAP", "STAIR_W", "MASH_GAP",
	"MASH_MAX", "MASH_W", "JACK_CHORD", "JACK_EXP", "SAME_JACK", "SAME_DENS", "CJ_GAP", "CJ_JACK",
	"CJ_DENS", "CS_MEM", "CJ_RUN", "CJ_RUN_MIN", "CJ_MIXED", "CJ_MIXED_W", "CJ_MIXED_MAX", "CJ_SLOW",
	"CJ_SLOW_EXP", "CS_GAP", "CS_AVG", "CS_SLOPE", "CS_MIN", "JACK_CURVE", "MINI_RATIO", "MINI_W",
	"JACK_CAP", "JACK_OVER", "OH_GAP", "OH_FILL", "OH_AVG", "OH_CS_W", "OH_ST_W", "LUCK_SPIKE",
	"LUCK_KEEP", "LUCK_FLOW", "CYC_GAP", "CYC_W", "CYC_REPS", "ALT_GAP", "ALT_DIFF", "ALT_W",
	"OHB_W", "OHB_GAP", "CS_EXPD", "LUCK_JACK",
	"LN_TAIL_D", "LN_HOLD_W", "LN_HOLD_X", "O2_GAIN", "O2_MISS", "O2_Z", "O2_RATE", "O2_MIX", "LN_HEAD_W",
	"LN_SHORT", "LN_SHORT_EXP", "TAP_D", "FULL_CHORD", "FULL_W", "LN_SHORT_MIN", "LN_TAIL_MIN", "TAP_EXP", "SLAM_GAP", "SLAM_W", "SLAM_TAILS", "TAP_LN", "SLAM_TGAP",
	"MRG_GAP", "OVL_W", "OVL_AFT", "VIB_GAP", "VIB_RUN", "VIB_W", "VIB_AFT", "AFT_MEM", "LNJ_GAP", "LNJ_W", "HOLD_LEN", "HOLD_EXP", "MRG_GAP2", "HOLD_ADD", "TAIL_ADD", "MRG_SPAN", "MRG_COLS", "MRG_ISO", "MRG_ROLL", "SHAPE_W",
};
// END PARAMS

static double P[NPARAM];
int param_count(void) { return NPARAM; }
const char* param_name(int i) { return i >= 0 && i < NPARAM ? PARAM_NAMES[i] : ""; }
void set_params(const double* p, int n) { memcpy(P, p, sizeof(double) * (n < NPARAM ? n : NPARAM)); }

// gauges 0 EASY, 1 GROOVE, 2 HARD (this fork's LR2 values)
static const double GAIN[3] = { 1.2, 1.0, 0.1 };
static const double POOR[3] = { -4.8, -6.0, -10.0 };
static const double EPOOR[3] = { -1.6, -2.0, -2.0 };

// pattern labels of the notes (the skillsets): the same order as LABELS in the Lua
// (index 2 is "technical": odd jacks and awkward delays, see the labels in note_diff)
enum { L_STREAM, L_CHORDSTREAM, L_TECH, L_CHORDJACK, L_CHORD, L_DELAY, L_TRILL };

// how much "x is under the cutoff g": 1 well under, 0 well over, a straight ramp over
// g * (1 - RAMP) .. g * (1 + RAMP) in between (RAMP 0: a hard cutoff, x < g)
static double under(double x, double g)
{
	double r = P[RAMP];
	if (r <= 0) return x < g ? 1.0 : 0.0;
	double v = (g * (1 + r) - x) / (2 * g * r);
	return v < 0 ? 0 : v > 1 ? 1 : v;
}
// how much "x is over the cutoff g" (RAMP 0: x > g)
static double over(double x, double g) { return P[RAMP] <= 0 ? (x > g ? 1.0 : 0.0) : 1 - under(x, g); }
// a rule's weight w applied with strength s (0..1): 1 + (w - 1) * s
static double apply(double w, double s) { return 1 + (w - 1) * s; }

static double lr2_damage_scale(double total, double notes)
{
	double fix1 = 10.0 / fmin(10.0, fmax(1.0, floor(total / 16.0) - 5.0));
	double fix2;
	if (notes <= 20) fix2 = 10;
	else if (notes < 30) fix2 = 8 + .2 * (30 - notes);
	else if (notes < 60) fix2 = 5 + .2 * (60 - notes) / 3;
	else if (notes < 125) fix2 = 4 + (125 - notes) / 65;
	else if (notes < 250) fix2 = 3 + .008 * (250 - notes);
	else if (notes < 500) fix2 = 2 + .004 * (500 - notes);
	else if (notes < 1000) fix2 = 1 + .002 * (1000 - notes);
	else fix2 = 1;
	return fmax(fix1, fix2);
}

static int cmpd(const void* a, const void* b) { double x = *(const double*)a, y = *(const double*)b; return x < y ? -1 : x > y; }

// Every note's difficulty d (not ln) and, with lab, its pattern label.
// Notes sorted by time, col 0..6. O2Jam: dur is each note's long note length (0 a tap), hold how much
// it is played while long notes are held in other columns (0..); mrg 1 for a note
// that merge_rows moved into a chord; all NULL for taps only.
static void note_diff(int n, const double* t, const int* col, const double* dur, const double* hold, const double* mrg, double* d, int* lab)
{
	// O2Jam: vibro run and long note jack run per column, and how much
	// of the last AFT_MEM s was vibro / overlapped rows
	int vrun[7] = { 0 }, lrun[7] = { 0 };
	double vaft = 0, oaft = 0;
	char* rjn = calloc(n, 1);
	char* cjr = calloc(n, 1);
	double ts = P[TS], tl = P[TL];
	double ds = 0, dl = 0, hs[2] = { 0, 0 }, last = t[0];
	double lastCol[7], lastGap[7];
	int dirty[7];
	for (int c = 0; c < 7; c++) { lastCol[c] = -1e9; lastGap[c] = 1e9; dirty[c] = 9; }
	int prevMask = -1, prevMask2 = -2, prevChord = 0, steady = 0, stairCol = -9, stairDir = 0, prevI = 0;
	// the last CYC_MAXP row masks (hist[1] the row before) and, per period p, how many rows in a
	// row have repeated the row p back
	int hist[CYC_MAXP + 1], crun[CYC_MAXP + 1];
	for (int p = 0; p <= CYC_MAXP; p++) { hist[p] = -1; crun[p] = 0; }
	double prevDt = 1e9, cavg = 0, cjf = 0;
	int i = 0;
	while (i < n) {
		// a row: the notes less than CHORD_GAP after its first note
		int j = i;
		while (j < n && t[j] - t[i] < fmax(P[CHORD_GAP], 1e-4)) j++;
		double dt = t[i] - last;
		last = t[i];
		double es = exp(-dt / ts), el = exp(-dt / tl);
		ds *= es; dl *= el; hs[0] *= es; hs[1] *= es;
		int chord = j - i, mask = 0, rowL = 0, rowR = 0;
		double hc[2] = { 0, 0 };
		for (int k = i; k < j; k++) {
			int c = col[k];
			mask |= 1 << c;
			if (c < 3) { hc[0] += 1; rowL++; }
			else if (c > 3) { hc[1] += 1; rowR++; }
			else { hc[0] += .5; hc[1] += .5; }
		}
		int ov = __builtin_popcount(prevMask > 0 ? (mask & prevMask) : 0);
		// a one-hand block jack: a hand plays the same 2+ notes as in the row before while the
		// row as a whole changes (the other hand moves): the hand just pumps, OHB_W of the jack
		int hm[2] = { mask & 7, (mask >> 4) & 7 }, ohb[2] = { 0, 0 };
		for (int s = 0; s < 2; s++)
			ohb[s] = prevMask > 0 && mask != prevMask && __builtin_popcount(hm[s]) >= 2
				&& hm[s] == (s ? (prevMask >> 4) & 7 : prevMask & 7);
		int same = chord >= 2 && mask == prevMask;
		// O2Jam: how much of the row is overlapped notes pressed as one chord (see merge_rows)
		double wOvl = 0;
		if (mrg) for (int k = i; k < j; k++) wOvl += mrg[k] / chord;
		// O2Jam: vibro. A column hit VIB_RUN+ times in a row under VIB_GAP apart is shaken, not read:
		// the row counts VIB_W of it. What comes right after it (no break) is harder, see d[k] below
		double vib[7] = { 0 }, wVib = 0;
		if (P[VIB_GAP] > 0) {
			for (int k = i; k < j; k++) {
				int c = col[k];
				double g = t[k] - lastCol[c], u = under(g, P[VIB_GAP]);
				vrun[c] = u > 0 ? vrun[c] + 1 : 0;
				if (vrun[c] + 1 >= P[VIB_RUN]) vib[c] = u;
				wVib += vib[c] / chord;
			}
		}
		double ea = exp(-dt / fmax(P[AFT_MEM], 1e-3));
		vaft *= ea; oaft *= ea;
		int pmask = prevMask;

		// --- what kind of row this is (each a strength 0..1) ---
		double wSweep = under(dt, P[SWEEP_GAP]);
		double wDelay = under(dt, P[DELAY_GAP]) * (1 - under(prevDt, P[DELAY_GAP]));
		double wBurst = under(dt, P[DELAY_GAP]) * (1 - under(cavg, P[BURST_AVG]));
		double wFast = (1 - wSweep) * under(dt, P[FAST_GAP]) * under(prevDt, P[FAST_GAP]);
		double wCj = (chord >= 3 && ov >= 2) ? under(dt, P[CJ_GAP]) : 0;
		// a cycle: the rows repeat the row p back (p 3..CYC_MAXP) and the p rows of one turn are
		// all different columns (each column once per turn, 1:1), single notes or 2-chords; it is
		// rolled through like a trill, fully once the run is CYC_REPS turns long
		double wCyc = 0;
		for (int p = CYC_MAXP; p >= 1; p--) hist[p] = p > 1 ? hist[p - 1] : prevMask;
		for (int p = 3; p <= CYC_MAXP; p++) {
			crun[p] = (hist[p] >= 0 && mask == hist[p]) ? crun[p] + 1 : 0;
			if (crun[p] == 0 || chord > 2) continue;
			int u = mask, ok = 1;
			for (int q = 1; q < p && ok; q++) { if (hist[q] < 0 || (u & hist[q])) ok = 0; else u |= hist[q]; }
			if (!ok) continue;
			double s = fmin(1.0, crun[p] / (p * P[CYC_REPS]));
			if (s > wCyc) wCyc = s;
		}
		wCyc *= under(dt, P[CYC_GAP]);
		double wMash = (prevMask2 >= 0 && mask == prevMask2 && (mask & prevMask) == 0 && chord <= P[MASH_MAX]) ? under(dt, P[MASH_GAP]) : 0;
		if (dt < P[STEADY_GAP] * (1 + P[RAMP]) && fabs(dt - prevDt) <= P[STEADY_TOL] * dt) steady++; else steady = 0;
		double wSteady = (steady >= P[STEADY_RUN] && chord >= P[STEADY_CHORD]) ? under(dt, P[STEADY_GAP]) : 0;
		int sc = chord == 1 ? col[i] : -9;
		int sdir = (sc >= 0 && stairCol >= 0 && abs(sc - stairCol) == 1) ? sc - stairCol : 0;
		double wStair = (sdir != 0 && sdir == stairDir) ? under(dt, P[STAIR_GAP]) : 0;
		// an alternation: a big chord and a small row in turn (5-chord, single, 5-chord, ...) in a
		// chordstream: the hands take turns, so the row counts ALT_W in the densities
		int big = chord > prevChord ? chord : prevChord;
		double wAlt = (prevChord > 0 && abs(chord - prevChord) >= P[ALT_DIFF] && big >= 4) ? under(dt, P[ALT_GAP]) : 0;
		stairCol = sc; stairDir = sdir;

		// recent chordjack share and average chord size (memory CS_MEM s)
		double ec = exp(-dt / P[CS_MEM]);
		cjf = cjf * ec + wCj * (1 - ec);
		cavg = cavg * ec + chord * (1 - ec);

		// chordjack: a long run counts less, one mixed into other patterns more (up to
		// CJ_MIXED_MAX notes, bigger blocks are palmed), a slow one is pumped with the wrist
		double cjm = fmax(P[CJ_RUN_MIN], 1 - P[CJ_RUN] * cjf);
		if (chord <= P[CJ_MIXED_MAX]) cjm *= apply(P[CJ_MIXED_W], under(cjf, P[CJ_MIXED]));
		if (dt > P[CJ_SLOW]) cjm *= pow(P[CJ_SLOW] / dt, P[CJ_SLOW_EXP]);
		// a delay right after a chord is a grace, in a chordjack section timed against it
		double delayW = P[DELAY_W];
		if (prevChord >= 2 && chord <= P[GRACE_MAX]) delayW += (P[GRACE_W] - P[DELAY_W]) * fmin(1.0, cjf / P[GRACE_CJ]);
		// a dense chordstream: chords of 3+ that move count less the bigger the recent chords
		double csw = 1;
		if (chord >= 3 && !same && cavg > P[CS_AVG])
			csw = apply(fmax(P[CS_MIN], 1 - P[CS_SLOPE] * (cavg - P[CS_AVG])), under(dt, P[CS_GAP]) * (1 - wCj));

		// --- the row's weight in the densities: every rule multiplies, in this order ---
		// burst wins over delay, delay wins over sweep (one rhythm reading per row)
		double sBurst = wBurst, sDelay = wDelay * (1 - wBurst), sSweep = wSweep * (1 - wDelay) * (1 - wBurst);
		double rf = apply(P[SWEEP_W], sSweep) * apply(delayW, sDelay) * apply(P[BURST_W], sBurst)
			* apply(P[FAST_W], wFast) * apply(P[STEADY_W], wSteady) * apply(P[STAIR_W], wStair)
			* (same ? P[SAME_DENS] : 1) * apply(P[CJ_DENS] * cjm, wCj) * csw * apply(P[MASH_W], wMash) * apply(P[CYC_W], wCyc)
			* apply(P[ALT_W], wAlt * (1 - wCj)) * apply(P[OVL_W], wOvl) * apply(P[VIB_W], wVib);
		double a = P[CHORD_EXP] - P[CS_EXPD] * (same ? 0 : (1 - wCj) * under(dt, P[CS_GAP]));
		// O2Jam: a row of FULL_CHORD+ notes is slammed with both hands: FULL_W of its density and difficulty
		double fullW = chord >= P[FULL_CHORD] ? P[FULL_W] : 1.0;
		double rw = pow(chord, a) * rf * fullW;
		ds += rw; dl += rw;
		if (hc[0] > 0) hs[0] += rf * pow(hc[0], a);
		if (hc[1] > 0) hs[1] += rf * pow(hc[1], a);
		double base = (1 - P[LONG_SHARE]) * ds / ts + P[LONG_SHARE] * dl / tl;
		double jc = (chord >= P[JACK_CHORD] ? pow(chord, P[JACK_EXP] - 1) : 1) * (same ? P[SAME_JACK] : 1)
			* apply(P[CJ_JACK] * cjm, wCj);
		double jf = P[JACK_GAP];
		for (int k = i; k < j; k++) {
			int c = col[k];
			double h = c < 3 ? hs[0] : c > 3 ? hs[1] : .5 * (hs[0] + hs[1]);
			double gap = t[k] - lastCol[c];
			double jack = pow(jf / fmax(gap, jf), P[JACK_CURVE]) / jf;
			// a roll / sweep row: the column comes back inside a rolling motion
			jack *= apply(P[ROLL_JACK], wSweep);
			// a minijack: the column's gap before was over MINI_RATIO times longer
			double miniR = lastGap[c] / gap, wMini = over(miniR, P[MINI_RATIO]), wOh = 0;
			jack *= apply(P[MINI_W], wMini);
			// a one-hand jack: the hand hit at most OH_FILL other notes since this column's last
			// hit and in this row, so it needs no control. OH_CS_W in a chordstream (recent average
			// chord OH_AVG+), OH_ST_W in a stream
			if (c != 3 && dirty[c] <= P[OH_FILL] && (c < 3 ? rowL : rowR) <= 1 + P[OH_FILL]) {
				double inCs = 1 - under(cavg, P[OH_AVG]);
				wOh = under(gap, P[OH_GAP]);
				jack *= apply(P[OH_ST_W] + (P[OH_CS_W] - P[OH_ST_W]) * inCs, wOh);
			}
			if (c != 3 && ohb[c > 3]) jack *= apply(P[OHB_W], under(gap, P[OHB_GAP]));
			lastGap[c] = gap;
			lastCol[c] = t[k];
			double rest = base + P[HAND_W] * h / ts + P[CHORD_W] * (chord - 1);
			double jk = P[JACK_W] * jack * jc;
			// O2Jam: a jack into or out of a slammed row (FULL_CHORD+ notes) is part of the slamming
			if (chord >= P[FULL_CHORD] || prevChord >= P[FULL_CHORD]) jk *= P[FULL_W];
			// O2Jam: the third hit in a row (and on) of a long note jack while other long notes are held
			if (dur) {
				lrun[c] = dur[k] > 0 && gap < P[LNJ_GAP] ? lrun[c] + 1 : 0;
				if (lrun[c] >= 2 && hold) jk *= apply(P[LNJ_W], fmin(1.0, hold[k]));
			}
			jk *= apply(P[VIB_W], vib[c]);
			if (jk > P[JACK_CAP] * rest) jk = P[JACK_CAP] * rest + P[JACK_OVER] * (jk - P[JACK_CAP] * rest);
			d[k] = (rest + jk) * fullW * apply(P[OVL_W], wOvl);
			// a dense pattern straight after vibro or overlapped rows: tired hands, locked columns, a bad entry
			d[k] *= (1 + P[VIB_AFT] * vaft * (1 - vib[c])) * (1 + P[OVL_AFT] * oaft * (1 - wOvl));
			rjn[k] = pmask > 0 && ((pmask >> c) & 1);
			cjr[k] = wCj >= .5;
			if (lab) {
				// labels only, not the rating:
				// chordjack: a chordjack row, or a column hit again in the very next row when either
				// row is a chord;
				// technical: a delay / grace on a jacked column or a grace in a chordjack section, a
				// single-note jack (the column in the very next row, not a chord), a minijack (that
				// column's gap before was 3x+ longer), and a very fast jack (under 120 ms) that is
				// half the note's difficulty; a column coming back after a few rows of a
				// chordstream is just chordstream
				int l;
				int jacked = gap < .25 && jk >= .25 * d[k];
				int rj = rjn[k] && dt < .25;
				if (wCj >= .5) l = L_CHORDJACK;
				else if (wDelay >= .5)
					l = (jacked || (prevChord >= 2 && chord <= P[GRACE_MAX] && cjf >= .5 * P[GRACE_CJ])) ? L_TECH : L_DELAY;
				else if (rj) l = (miniR >= 3 || (chord < 2 && prevChord < 2)) ? L_TECH : L_CHORDJACK;
				else if (gap < .12 && (jk >= .5 * d[k] || (jacked && (wMini >= .5 || wOh >= .5)))) l = L_TECH;
				else if (wMash >= .5) l = L_TRILL;
				else if (chord >= 3 && under(dt, P[CS_GAP]) < .5) l = L_CHORD;
				else l = cavg >= 1.8 ? L_CHORDSTREAM : L_STREAM;
				lab[k] = l;
			}
		}
		// a delay row and the row it is offset from are one delay
		if (lab && wDelay >= .5)
			for (int k = prevI; k < i; k++) if (lab[k] == L_STREAM || lab[k] == L_CHORDSTREAM) lab[k] = L_DELAY;
		// the other columns of each hand that played in this row get one more note since their last hit
		for (int k = i; k < j; k++) {
			int c = col[k];
			if (c == 3) continue;
			for (int c2 = (c < 3 ? 0 : 4); c2 < (c < 3 ? 3 : 7); c2++) if (c2 != c) dirty[c2]++;
		}
		for (int k = i; k < j; k++) dirty[col[k]] = 0;
		vaft += wVib * (1 - ea); oaft += wOvl * (1 - ea);
		prevMask2 = prevMask; prevMask = mask; prevChord = chord; prevDt = dt;
		prevI = i;
		i = j;
	}
	// luck: a note over LUCK_SPIKE x the chart's median note (LUCK_FLOW x for a note whose column
	// was not in the row just before: a stream or trill note; LUCK_JACK x for a jack note outside a
	// chordjack row: a minijack or lone jack) keeps LUCK_KEEP of the excess
	if (n > 10) {
		double* tmp = malloc(sizeof(double) * n);
		memcpy(tmp, d, sizeof(double) * n);
		qsort(tmp, n, sizeof(double), cmpd);
		double med = tmp[n / 2];
		free(tmp);
		for (int k = 0; k < n; k++) {
			double cp = (P[LUCK_FLOW] > 0 && !rjn[k] ? P[LUCK_FLOW] : rjn[k] && !cjr[k] ? P[LUCK_JACK] : P[LUCK_SPIKE]) * med;
			if (d[k] > cp) d[k] = cp + P[LUCK_KEEP] * (d[k] - cp);
		}
	}
	// a short chart (under SHORT_LEN s of notes) can be mashed through: (length / SHORT_LEN)^SHORT_EXP
	if (n > 1 && t[n - 1] - t[0] < P[SHORT_LEN]) {
		double f = pow(fmax(t[n - 1] - t[0], 1.0) / P[SHORT_LEN], P[SHORT_EXP]);
		for (int k = 0; k < n; k++) d[k] *= f;
	}
	free(rjn);
	free(cjr);
}

// does the expected gauge clear with skill lnS. sum: the whole chart counted evenly (no cap)
// technical on top of the note labels (labels only, not the rating):
//  * a stream / delay note whose rhythm is complex: around its row (TECH_HALF gaps each way, a
//    delay row counted with the row it is offset from) TECH_ODD+ of the neighbouring gap pairs are
//    at an odd ratio (not 1, 2 or 4 within 6%, e.g. 4:3 or 3:2: polyrhythms, mixed triplets) and
//    the gaps come in TECH_LENS+ different lengths (8% apart);
//  * a note in a spike second (1.4x the notes of a busy second, 8+ notes, the debug view's
//    SPIKES), unless it is a chordjack or chord note
#define TECH_HALF 6
#define TECH_ODD .35
#define TECH_LENS 4
#define TECH_DELAY .045
static void tech_labels(int n, const double* t, int* lab)
{
	if (n < 2) return;
	int* mid = malloc(sizeof(int) * n);           // each note's main row
	double* mt = malloc(sizeof(double) * n);       // main row times
	int M = 0;
	double prevRow = 0;
	for (int k = 0; k < n; k++) {
		if (k == 0 || t[k] != t[k - 1]) {
			if (k == 0 || t[k] - prevRow >= TECH_DELAY) mt[M++] = t[k];
			prevRow = t[k];
		}
		mid[k] = M - 1;
	}
	if (M > 4) {
		int NG = M - 1, NR = M - 2;
		double* lg = malloc(sizeof(double) * NG);
		int* ok = malloc(sizeof(int) * NR);
		int* odd = malloc(sizeof(int) * NR);
		char* cx = calloc(M, 1);
		static const double SIMPLE[5] = {1, 2, 4, .5, .25};
		for (int j = 0; j < NG; j++) lg[j] = log(fmax(mt[j + 1] - mt[j], 1e-3));
		for (int j = 0; j < NR; j++) {
			double g0 = mt[j + 1] - mt[j], g1 = mt[j + 2] - mt[j + 1];
			ok[j] = g1 < .5 && g0 < .5;
			double r = log(g1 / g0), best = 1e9;
			for (int s = 0; s < 5; s++) best = fmin(best, fabs(r - log(SIMPLE[s])));
			odd[j] = ok[j] && best > .06;
		}
		double w[2 * TECH_HALF];
		for (int m = 0; m < M; m++) {
			int a = m - TECH_HALF > 0 ? m - TECH_HALF : 0, b = m + TECH_HALF < NR ? m + TECH_HALF : NR;
			int nok = 0, nodd = 0;
			for (int j = a; j < b; j++) { nok += ok[j]; nodd += odd[j]; }
			if (nok < 4) continue;
			int ga = a, gb = m + TECH_HALF < NG ? m + TECH_HALF : NG, nw = 0;
			for (int j = ga; j < gb; j++) w[nw++] = lg[j];
			qsort(w, nw, sizeof(double), cmpd);
			int lens = 1;
			for (int j = 1; j < nw; j++) if (w[j] - w[j - 1] > .08) lens++;
			cx[m] = (double)nodd / nok >= TECH_ODD && lens >= TECH_LENS;
		}
		for (int k = 0; k < n; k++)
			if ((lab[k] == L_STREAM || lab[k] == L_DELAY) && cx[mid[k]]) lab[k] = L_TECH;
		free(lg); free(ok); free(odd); free(cx);
	}
	// spikes
	int S = (int)floor(t[n - 1] - t[0]) + 1;
	int* secs = calloc(S, sizeof(int));
	for (int k = 0; k < n; k++) secs[(int)floor(t[k] - t[0])]++;
	double* srt = malloc(sizeof(double) * S);
	int ns = 0;
	for (int s = 0; s < S; s++) if (secs[s] > 0) srt[ns++] = secs[s];
	qsort(srt, ns, sizeof(double), cmpd);
	int qi = (int)(ns * .75) - 1;
	double med = ns ? srt[qi > 0 ? qi : 0] : 0;
	for (int k = 0; k < n; k++) {
		int v = secs[(int)floor(t[k] - t[0])];
		if (med > 0 && v >= med * 1.4 && v >= 8 && lab[k] != L_CHORDJACK && lab[k] != L_CHORD) lab[k] = L_TECH;
	}
	free(secs); free(srt); free(mid); free(mt);
}

// the notes' pattern labels (L_*) and ln difficulty, for the skillset of a chart
void labels(int n, const double* t, const int* col, int* lab, double* ld)
{
	note_diff(n, t, col, NULL, NULL, NULL, ld, lab);
	tech_labels(n, t, lab);
	for (int k = 0; k < n; k++) ld[k] = log(ld[k]);
}


// ---- O2Jam part ----
// The notes of a chart in time order: kind 0 a tap or long note head, 1 a long note end (release).
// hs / ho: how many other columns of the same / other hand are held down at that note.
// Heads go through the v55 note model; a held column makes the hand's notes harder
// (LN_HOLD_W per held column of the same hand, LN_HOLD_X of the other hand); a release is
// LN_TAIL_D x the difficulty of the last head at or before it (the density around it), with the
// same hold factor. A long note head counts LN_HEAD_W.
// how much a long note counts as one (0 a tap, 1 a full long note): a long note under LN_SHORT s is
// hit and let go almost like a tap: lo + (1 - lo) (length / LN_SHORT)^LN_SHORT_EXP, lo LN_SHORT_MIN for
// the head, LN_TAIL_MIN for the release
static double ln_len(int kind, double dur)
{
	if (kind == 0) return 0;
	if (P[LN_SHORT] <= 0) return 1;
	double s = dur / P[LN_SHORT], lo = kind == 1 ? P[LN_TAIL_MIN] : P[LN_SHORT_MIN];
	s = s >= 1 ? 1 : s <= 0 ? 0 : pow(s, P[LN_SHORT_EXP]);
	return lo + (1 - lo) * s;
}
// Overlapped rows that are pressed as one chord. O2Jam's windows are wide (a cool is +-1/32 of a bar,
// about 40 ms at 170 bpm), so rows this close together are hit at once, as long as no column comes twice:
//  * a grace: each row at most MRG_GAP s after the one before, all within MRG_SPAN s;
//  * a roll: the same with MRG_ROLL s, when it covers MRG_COLS+ columns (pressed as 7-key chords);
//  * a group of rows up to MRG_GAP2 s apart covering MRG_COLS+ columns that stands on its own (the gaps
//    before and after it are MRG_ISO+ times the gaps in it): the 8th note chords drawn as staircases.
// The heads move to the group's first head. mrg: 1 for the notes of a group of MRG_COLS+ columns.
static void merge_rows(int n, double* t, const int* col, double* mrg)
{
	for (int k = 0; k < n; k++) mrg[k] = 0;
	if (P[MRG_GAP] <= 0) return;
	double prev = -1e9;                 // the last note's time before this group, before moving
	for (int i = 0; i < n;) {
		int best = -1;
		for (int mode = 2; mode >= 0 && best < 0; mode--) {   // 2 a group on its own, 1 a roll, 0 a grace
			double g = mode == 2 ? P[MRG_GAP2] : mode == 1 ? P[MRG_ROLL] : P[MRG_GAP], inner = 0;
			int e = i, cols = 0, a = i;  // e: end of the group so far; a: the next row's start
			while (a < n) {
				int b = a, m = 0;
				while (b < n && t[b] - t[a] < 1e-4) m |= 1 << col[b++];
				if (a > i) {
					double gap = t[a] - t[a - 1];
					if (gap > g || t[a] - t[i] > P[MRG_SPAN] || (m & cols)) break;
					if (gap > inner) inner = gap;
				}
				cols |= m; e = b; a = b;
			}
			if (inner <= 0) continue;    // one row only
			if (mode == 1) { if (__builtin_popcount(cols) >= P[MRG_COLS]) best = e; }
			else if (mode == 2) {
				double after = e < n ? t[e] - t[e - 1] : 1e9, before = t[i] - prev;
				if (__builtin_popcount(cols) >= P[MRG_COLS] && after >= P[MRG_ISO] * inner && before >= P[MRG_ISO] * inner) best = e;
			} else best = e;
			if (best > 0 && __builtin_popcount(cols) >= P[MRG_COLS]) for (int k = i; k < best; k++) mrg[k] = 1;
		}
		if (best < 0) { best = i + 1; while (best < n && t[best] - t[i] < 1e-4) best++; }
		prev = t[best - 1];
		for (int k = i; k < best; k++) t[k] = t[i];
		i = best;
	}
}
static void o2_diff(int n, const double* t, const int* col, const int* kind, const double* hs, const double* ho, const double* dur, double* d)
{
	// a sweep: notes (heads, and releases when SLAM_TAILS) each at most SLAM_GAP after the one before
	// (SLAM_TGAP next to a release),
	// spread over time (not a single row) and covering FULL_CHORD+ columns, e.g. a chord drawn as a
	// staircase across the keys with tiny long notes in it. It is played as one chord: the first head
	// of each column moves to the sweep's first head, and every other note in the sweep (later heads
	// of a column, releases) counts SLAM_W x the difficulty of that chord
	int* grp = malloc(sizeof(int) * (n + 1));
	double* tt = malloc(sizeof(double) * (n + 1));
	for (int k = 0; k < n; k++) { grp[k] = -1; tt[k] = t[k]; }
	if (P[SLAM_W] < 1)
		for (int i = 0; i < n;) {
			if (kind[i] == 1 && !P[SLAM_TAILS]) { i++; continue; }
			int j = i + 1, last = i, cols = 1 << (col[i] & 31);
			while (j < n && t[j] - t[last] <= (kind[j] == 1 || kind[last] == 1 ? P[SLAM_TGAP] : P[SLAM_GAP])) {
				if (kind[j] != 1 || P[SLAM_TAILS]) { cols |= 1 << (col[j] & 31); last = j; }
				j++;
			}
			int f = -1;
			for (int k = i; k <= last && f < 0; k++) if (kind[k] != 1) f = k;
			if (f >= 0 && __builtin_popcount(cols) >= P[FULL_CHORD] && t[last] - t[i] > 1e-4) {
				int seen = 0;
				for (int k = i; k <= last; k++) {
					if (kind[k] == 1 && !P[SLAM_TAILS]) continue;
					if (kind[k] != 1 && !(seen & (1 << (col[k] & 31)))) { seen |= 1 << (col[k] & 31); tt[k] = t[f]; }
					else grp[k] = f;
				}
			}
			i = last + 1;
		}
	int nh = 0;
	for (int k = 0; k < n; k++) nh += kind[k] != 1 && grp[k] < 0;
	double* th = malloc(sizeof(double) * (nh + 1));
	int* ch = malloc(sizeof(int) * (nh + 1));
	double* dh = malloc(sizeof(double) * (nh + 1));
	int* hi = malloc(sizeof(int) * (n + 1));
	double* du = malloc(sizeof(double) * (nh + 1));
	double* ho2 = malloc(sizeof(double) * (nh + 1));
	double* hS = malloc(sizeof(double) * (n + 1));
	double* hO = malloc(sizeof(double) * (n + 1));
	// long notes held in the other columns: only long ones (over HOLD_LEN s) tie a hand down, a short
	// one that happens to overlap doesn't (HOLD_LEN 0: every held note counts, as given by hs / ho)
	if (P[HOLD_LEN] > 0) {
		double s0[7], s1[7], sw[7];
		for (int c = 0; c < 7; c++) { s0[c] = 1e9; s1[c] = -1e9; sw[c] = 0; }
		for (int k = 0; k < n; k++) {
			hS[k] = hO[k] = 0;
			for (int c = 0; c < 7; c++) {
				if (c == col[k] || !(s0[c] < t[k] - 1e-4 && s1[c] > t[k] + 1e-4)) continue;
				if (c == 3 || col[k] == 3) { hS[k] += .5 * sw[c]; hO[k] += .5 * sw[c]; }
				else if ((c < 3) == (col[k] < 3)) hS[k] += sw[c];
				else hO[k] += sw[c];
			}
			if (kind[k] == 2) { int c = col[k]; s0[c] = t[k]; s1[c] = t[k] + dur[k]; sw[c] = over(dur[k], P[HOLD_LEN]); }
		}
	} else { memcpy(hS, hs, sizeof(double) * n); memcpy(hO, ho, sizeof(double) * n); }
	int m = 0;
	for (int k = 0; k < n; k++) {
		hi[k] = -1;
		if (kind[k] != 1 && grp[k] < 0) { th[m] = tt[k]; ch[m] = col[k]; du[m] = kind[k] == 2 ? dur[k] : 0; ho2[m] = hS[k] + hO[k]; hi[k] = m++; }
	}
	double* mg = malloc(sizeof(double) * (nh + 1));
	merge_rows(nh, th, ch, mg);
	if (nh > 0) note_diff(nh, th, ch, du, ho2, mg, dh, NULL);
	free(mg);
	int h = -1;
	for (int k = 0; k < n; k++) {
		double hf = P[LN_HOLD_W] * hS[k] + P[LN_HOLD_X] * hO[k];
		if (kind[k] != 1 && grp[k] < 0) h = hi[k];
		// the faster the notes around it, the more a held note costs
		if (P[HOLD_EXP] > 0 && h >= 0) hf *= pow(dh[h] / 33, P[HOLD_EXP]);
		hf += 1;
		double s = ln_len(kind[k], dur[k]);
		if (grp[k] >= 0) d[k] = P[SLAM_W] * dh[hi[grp[k]]] * hf;
		else if (kind[k] != 1) { h = hi[k]; d[k] = dh[h] * hf; }
		else d[k] = P[LN_TAIL_D] * (h >= 0 ? dh[h] : (nh ? dh[0] : 1)) * hf * s;
		// coordination costs something however slow the chart is: every note played while long notes
		// are held, and the timed release of a long note, on top of the density
		d[k] += P[HOLD_ADD] * fmin(3.0, hS[k] + hO[k]);
		if (kind[k] == 1) d[k] += P[TAIL_ADD] * over(dur[k], fmax(P[HOLD_LEN], .01));
		if (d[k] < 1e-6) d[k] = 1e-6;
	}
	free(th); free(ch); free(dh); free(hi); free(grp); free(tt); free(du); free(ho2); free(hS); free(hO);
}

// survival: start full (100), +O2_GAIN per hit, -O2_MISS per miss; fails when the expected gauge
// minus O2_Z standard deviations drops to 0
static int o2_survives(int n, const double* d, const double* w, double lnS)
{
	double k = P[MISS_K], v = 100, var = 0;
	for (int i = 0; i < n; i++) {
		double p = 1.0 / (1.0 + exp(-k * (log(d[i]) - lnS)));
		double g = P[O2_GAIN] * w[i], dm = P[O2_MISS] * w[i];
		v += (1 - p) * g - p * dm;
		var += p * (1 - p) * (g + dm) * (g + dm);
		if (v > 100) { v = 100; var = 0; }
		if (v - P[O2_Z] * sqrt(var) <= 0) return 0;
	}
	return 1;
}
// the expected miss share is at most O2_RATE
static int o2_rate(int n, const double* d, const double* w, double lnS)
{
	double k = P[MISS_K], s = 0, sw = 0;
	for (int i = 0; i < n; i++) { s += w[i] / (1.0 + exp(-k * (log(d[i]) - lnS))); sw += w[i]; }
	return s <= P[O2_RATE] * sw;
}
static double o2_search(int n, const double* d, const double* w, int mode)
{
	double lo = log(0.05), hi = log(500.0);
	for (int it = 0; it < 30; it++) {
		double mid = .5 * (lo + hi);
		if (mode ? o2_rate(n, d, w, mid) : o2_survives(n, d, w, mid)) hi = mid; else lo = mid;
	}
	return .5 * (lo + hi);
}

// ---- the shape of the whole chart ----
// The note model adds notes up the same way in every chart. What it gets wrong in charts of one kind
// (dense quick jacks, long notes held through streams, one hard part in an easy chart, ...) is learned
// from the charts with a known level: SHAPE_F numbers describe the chart, and shape_fix gives the
// ln skill that charts of that shape were off by, fading to 0 away from every chart it was trained on.
// o2shape.h (written by dmjam/v7/shape.py) holds the trained part.
static double pctl(double* x, int n, double p)
{
	// percentile p of the sorted x, linear between values
	if (n <= 0) return 0;
	double r = p / 100 * (n - 1);
	int i = (int)r;
	return i + 1 < n ? x[i] + (r - i) * (x[i + 1] - x[i]) : x[n - 1];
}
// the sum of w (1 without) over every window [g, g + len) with g = 0, .5, 1, ... s, per second;
// returns how many windows
static int windows(int n, const double* t, const double* w, double len, double total, double* out)
{
	int m = (int)(fmax(total, len) / .5) + 1, a = 0, b = 0;
	double s = 0;
	for (int i = 0; i < m; i++) {
		double g = i * .5;
		while (b < n && t[b] < g + len) { s += w ? w[b] : 1; b++; }
		while (a < b && t[a] < g) { s -= w ? w[a] : 1; a++; }
		out[i] = s < 1e-9 ? 0 : s / len;
	}
	return m;
}
// sorts x and drops its zeros (all of them zero: keeps one)
static int positive(double* x, int n)
{
	int m = 0;
	for (int i = 0; i < n; i++) if (x[i] > 0) x[m++] = x[i];
	if (!m) { x[0] = 0; return 1; }
	qsort(x, m, sizeof(double), cmpd);
	return m;
}
static double ramp(double x, double lo, double hi) { return x <= lo ? 0 : x >= hi ? 1 : (x - lo) / (hi - lo); }

void o2shape(int n, const double* t, const int* col, const int* kind, const double* hs, const double* ho, const double* dur, const double* out, double* f)
{
	for (int i = 0; i < SHAPE_F; i++) f[i] = 0;
	double *ht = malloc(sizeof(double) * (n + 1)), *held = malloc(sizeof(double) * (n + 1)), *hand = malloc(sizeof(double) * (n + 1));
	int nh = 0, rels = 0, relOff = 0, rows = 0, big = 0, inRow = 0, nl = 0;
	double t0 = 0, rowT = -1e9, lastCol[7], lastEnd[7], jk[5] = { 0 }, jw = 0, shield = 0, longs = 0, held2 = 0;
	static const double JC[5] = { -2.59, -2.24, -1.93, -1.62, -1.31 };	// ln of 75, 106, 145, 198, 270 ms
	for (int c = 0; c < 7; c++) { lastCol[c] = -1e9; lastEnd[c] = -1e9; }
	for (int k = 0; k < n; k++) if (kind[k] != 1) { t0 = t[k]; break; }
	for (int k = 0; k < n; k++) {
		if (kind[k] == 1) {
			int near = 0;
			for (int q = k - 1; q >= 0 && t[k] - t[q] < .012 && !near; q--) near = kind[q] != 1;
			for (int q = k + 1; q < n && t[q] - t[k] < .012 && !near; q++) near = kind[q] != 1;
			rels++; relOff += !near;
			continue;
		}
		int c = col[k];
		if (t[k] - rowT > .0015) { rows++; big += inRow >= 4; inRow = 0; rowT = t[k]; }
		inRow++;
		ht[nh] = t[k] - t0; held[nh] = hs[k] + ho[k]; held2 += held[nh] >= 1.99; nh++;
		double gap = t[k] - lastCol[c];
		if (gap < 1) {
			double x = log(fmax(gap, .01));
			for (int j = 0; j < 5; j++) {
				// a jack counts for the two gaps it lies between (the fastest takes everything under it)
				double v = j == 0 && x < JC[0] ? 1 : 1 - fabs(x - JC[j]) / .325;
				if (v > 0) jk[j] += v;
			}
			jw += fmax(0, .25 - gap) / .25;
		}
		if (dur[k] > 0) {
			nl++;
			longs += ramp(dur[k], .2, .3);
			shield += 1 - ramp(t[k] - lastEnd[c], .07, .13);
		}
		lastCol[c] = t[k]; lastEnd[c] = t[k] + dur[k];
	}
	big += inRow >= 4;
	if (nh < 20) { free(ht); free(held); free(hand); return; }
	double len = ht[nh - 1], N = nh;
	double* x = malloc(sizeof(double) * ((int)(fmax(len, 45) / .5) + 2));
	int m = positive(x, windows(nh, ht, NULL, 1, len, x)), i = 0;
	f[i++] = log(pctl(x, m, 97) + 3);
	int m4 = windows(nh, ht, NULL, 4, len, x), hard = 0;
	double* y = malloc(sizeof(double) * (m4 + 1));
	memcpy(y, x, sizeof(double) * m4);
	m = positive(x, m4);
	double top = .8 * pctl(x, m, 97);
	for (int k = 0; k < m4; k++) hard += y[k] > top;
	free(y);
	f[i++] = log(pctl(x, m, 50) + 3); f[i++] = log(pctl(x, m, 90) + 3); f[i++] = log(x[m - 1] + 3);
	m = positive(x, windows(nh, ht, NULL, 16, len, x)); f[i++] = log(x[m - 1] + 3);
	m = positive(x, windows(nh, ht, NULL, 45, len, x)); f[i++] = log(x[m - 1] + 3);
	m = positive(x, windows(nh, ht, held, 4, len, x)); f[i++] = sqrt(pctl(x, m, 50)); f[i++] = sqrt(pctl(x, m, 90));
	// gaps between rows
	double* g = malloc(sizeof(double) * (nh + 1));
	int ng = 0;
	double prev = ht[0];
	for (int k = 1; k < nh; k++) if (ht[k] - prev > .0015) { if (ht[k] - prev < 1) g[ng++] = ht[k] - prev; prev = ht[k]; }
	if (!ng) g[ng++] = 1;
	qsort(g, ng, sizeof(double), cmpd);
	f[i++] = log(pctl(g, ng, 10) + .01); f[i++] = log(pctl(g, ng, 50) + .01);
	free(g);
	f[i++] = N / rows; f[i++] = (double)big / rows;
	for (int j = 0; j < 5; j++) f[i++] = sqrt(jk[j] / N);
	f[i++] = jw / N; f[i++] = sqrt(shield / N);
	double hm = 0;
	for (int h = 0; h < 2; h++) {
		int q = 0;
		for (int k = 0; k < n; k++) if (kind[k] != 1 && (h ? col[k] > 3 : col[k] < 3)) hand[q++] = t[k] - t0;
		if (q > 2) { m = positive(x, windows(q, hand, NULL, 2, len, x)); hm = fmax(hm, pctl(x, m, 95)); }
	}
	f[i++] = log(hm + 3);
	f[i++] = nl / N; f[i++] = longs / N; f[i++] = sqrt(held2 / N);
	f[i++] = rels ? (double)relOff / rels * nl / N : 0;
	f[i++] = (double)hard / m4; f[i++] = log(len + 10);
	f[i++] = out[0]; f[i++] = out[1] - out[2];
	free(x); free(ht); free(held); free(hand);
}

static double shape_fix(const double* f)
{
	double z[SHAPE_F], s = 0;
	for (int i = 0; i < SHAPE_F; i++) { z[i] = (f[i] - SHAPE_MEAN[i]) / SHAPE_SD[i]; z[i] = fmax(-4, fmin(4, z[i])); }
	for (int c = 0; c < SHAPE_N; c++) {
		double d = 0;
		for (int i = 0; i < SHAPE_F; i++) { double e = z[i] - SHAPE_C[c][i]; d += e * e; }
		s += SHAPE_A[c] * exp(-d * SHAPE_K);
	}
	return s;
}

// out[0]: the ln skill (O2_MIX of survival and miss-share), out[1] survival, out[2] miss-share
void o2calc(int n, const double* t, const int* col, const int* kind, const double* hs, const double* ho, const double* dur, double* out)
{
	double* d = malloc(sizeof(double) * n);
	double* w = malloc(sizeof(double) * n);
	o2_diff(n, t, col, kind, hs, ho, dur, d);
	for (int k = 0; k < n; k++) w[k] = 1;
	// a long note head (a head followed later by its release) counts LN_HEAD_W in the gauge
	// (the caller marks heads of long notes with kind 2 -> treated as heads)
	for (int k = 0; k < n; k++) if (kind[k] == 2) w[k] = 1 + (P[LN_HEAD_W] - 1) * ln_len(2, dur[k]);
	double a = o2_search(n, d, w, 0), b = o2_search(n, d, w, 1);
	out[1] = a; out[2] = b;
	out[0] = (1 - P[O2_MIX]) * a + P[O2_MIX] * b;
	// a chart of (almost) only taps is easy in O2Jam: ln(1 - (1 - TAP_D) share^TAP_EXP) where share is
	// the taps' share of the heads (a long note under TAP_LN s counts as a tap)
	double taps = 0, heads = 0;
	for (int k = 0; k < n; k++) if (kind[k] != 1) { heads++; taps += kind[k] == 0 || dur[k] < P[TAP_LN]; }
	if (heads > 0 && P[TAP_D] < 1) {
		double c = log(1 - (1 - P[TAP_D]) * pow(taps / heads, P[TAP_EXP]));
		out[0] += c; out[1] += c; out[2] += c;
	}
	if (P[SHAPE_W] > 0) {
		double f[SHAPE_F];
		o2shape(n, t, col, kind, hs, ho, dur, out, f);
		out[0] += P[SHAPE_W] * shape_fix(f);
	}
	free(d); free(w);
}

void o2calc_all(int m, const int* off, const double* t, const int* col, const int* kind, const double* hs, const double* ho, const double* dur, double* out)
{
	#pragma omp parallel for schedule(dynamic)
	for (int i = 0; i < m; i++)
		o2calc(off[i + 1] - off[i], t + off[i], col + off[i], kind + off[i], hs + off[i], ho + off[i], dur + off[i], out + 3 * i);
}

// every note's ln difficulty (o2_diff), for the debug views
void o2notes(int n, const double* t, const int* col, const int* kind, const double* hs, const double* ho, const double* dur, double* ld)
{
	o2_diff(n, t, col, kind, hs, ho, dur, ld);
	for (int k = 0; k < n; k++) ld[k] = log(ld[k]);
}

// the shape numbers of many charts, for training (out: o2calc's 3 numbers per chart with SHAPE_W 0)
void o2shape_all(int m, const int* off, const double* t, const int* col, const int* kind, const double* hs, const double* ho, const double* dur, const double* out, double* f)
{
	#pragma omp parallel for schedule(dynamic)
	for (int i = 0; i < m; i++)
		o2shape(off[i + 1] - off[i], t + off[i], col + off[i], kind + off[i], hs + off[i], ho + off[i], dur + off[i], out + 3 * i, f + SHAPE_F * i);
}
int shape_n(void) { return SHAPE_F; }

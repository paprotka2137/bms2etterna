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
	LUCK_KEEP, LUCK_FLOW, CYC_GAP, CYC_W, CYC_REPS, OHB_W, OHB_GAP, ALT_GAP,
	ALT_KEYS, ALT_W, ALT_SHARE, SPEED_EXP, SPEED_REF, RJ_W, STAM_EXP, STAM_REF,
	TOTAL_PULL, BTW_S, BTW_C, BTW_GAP, RUN3_W, RUN3_GAP, FAT_EXP, FAT_T,
	ROLLS_W, ROLLS_GAP, ROLLS_SHARE, CHSL_E, CHSL_LO, CHSL_HI, TRANS_W,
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
	"LUCK_KEEP", "LUCK_FLOW", "CYC_GAP", "CYC_W", "CYC_REPS", "OHB_W", "OHB_GAP", "ALT_GAP",
	"ALT_KEYS", "ALT_W", "ALT_SHARE", "SPEED_EXP", "SPEED_REF", "RJ_W", "STAM_EXP", "STAM_REF",
	"TOTAL_PULL", "BTW_S", "BTW_C", "BTW_GAP", "RUN3_W", "RUN3_GAP", "FAT_EXP", "FAT_T",
	"ROLLS_W", "ROLLS_GAP", "ROLLS_SHARE", "CHSL_E", "CHSL_LO", "CHSL_HI", "TRANS_W",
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

// the value a sorted a[] would have at k (quickselect, reorders a)
static double kth(double* a, int n, int k)
{
	int lo = 0, hi = n - 1;
	while (lo < hi) {
		double x = a[lo + (hi - lo) / 2];
		int i = lo, j = hi;
		while (i <= j) {
			while (a[i] < x) i++;
			while (a[j] > x) j--;
			if (i <= j) { double y = a[i]; a[i++] = a[j]; a[j--] = y; }
		}
		if (k <= j) hi = j;
		else if (k >= i) lo = i;
		else break;
	}
	return a[k];
}

// Every note's difficulty d (not ln) and, with lab, its pattern label.
// Notes sorted by time, col 0..6.
static void note_diff(int n, const double* t, const int* col, double* d, int* lab)
{
	char* rjn = calloc(n, 1);
	double ts = P[TS], tl = P[TL];
	double fat = 0, ds = 0, dl = 0, hs[2] = { 0, 0 }, last = t[0];
	double lastCol[7], lastGap[7];
	int dirty[7];
	for (int c = 0; c < 7; c++) { lastCol[c] = -1e9; lastGap[c] = 1e9; dirty[c] = 9; }
	int prevMask = -1, prevMask2 = -2, prevChord = 0, steady = 0, stairCol = -9, stairDir = 0, prevI = 0;
	// the last CYC_MAXP row masks (hist[1] the row before) and, per period p, how many rows in a
	// row have repeated the row p back
	int hist[CYC_MAXP + 1], crun[CYC_MAXP + 1];
	for (int p = 0; p <= CYC_MAXP; p++) { hist[p] = -1; crun[p] = 0; }
	double prevDt = 1e9, cavg = 0, cjf = 0, altf = 0;
	int crow[7] = { 0 }, prevChord2 = 0, rollCol = -9, rollDir = 0, rollLen = 0;
	double rollf = 0, chg = 0;
	// powers the rows keep asking for: powA[h] = (h / 2)^CHORD_EXP, powJ[c] = c^(JACK_EXP - 1)
	double powA[15], powJ[8];
	for (int h = 0; h < 15; h++) powA[h] = pow(.5 * h, P[CHORD_EXP]);
	for (int c = 0; c < 8; c++) powJ[c] = pow(c, P[JACK_EXP] - 1);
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
		int same = chord >= 2 && mask == prevMask;
		int pmask = prevMask;
		// a one-hand block jack: a hand plays the same 2+ notes as in the row before while the
		// row as a whole changes (the other hand moves): the hand just pumps, OHB_W of the jack
		int hm[2] = { mask & 7, (mask >> 4) & 7 }, ohb[2] = { 0, 0 };
		for (int s = 0; s < 2; s++)
			ohb[s] = prevMask > 0 && mask != prevMask && __builtin_popcount(hm[s]) >= 2
				&& hm[s] == (s ? (prevMask >> 4) & 7 : prevMask & 7);
		// a chord alternation: the row shares no key with the row before and the two together cover
		// ALT_KEYS+ of the 7 keys (X..XXX. / .XX...X): the hands take turns like a big trill. In a
		// stretch made mostly of it (recent share ALT_SHARE+) the row counts ALT_W in the densities
		double wAlt = (prevMask > 0 && (mask & prevMask) == 0 && __builtin_popcount(mask | prevMask) >= P[ALT_KEYS]) ? under(dt, P[ALT_GAP]) : 0;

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
		stairCol = sc; stairDir = sdir;

		// recent chordjack share and average chord size (memory CS_MEM s)
		double ec = exp(-dt / P[CS_MEM]);
		cjf = cjf * ec + wCj * (1 - ec);
		cavg = cavg * ec + chord * (1 - ec);
		// recent share of alternation rows: only a sustained alternation (most rows) counts ALT_W
		altf = altf * ec + wAlt * (1 - ec);
		double wAltS = wAlt * (1 - wCj) * (P[ALT_SHARE] > 0 ? over(altf, P[ALT_SHARE]) : 1.0);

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

		// single notes between chords (chord, single, chord, no shared key): the single counts
		// BTW_S and the chord after it BTW_C, the hands just alternate
		double wBs = (prevChord >= 3 && chord == 1 && ov == 0) ? under(dt, P[BTW_GAP]) * (1 - wDelay) : 0;
		double wBc = (chord >= 3 && prevChord == 1 && prevChord2 >= 3 && ov == 0) ? under(dt, P[BTW_GAP]) : 0;
		// a slow chord (rows CHSL_LO .. CHSL_HI apart) has to be read and hit on its own, nothing to
		// mash: its size counts more, as far as its keys changed from the row before
		double slow = fmin(1, fmax(0, (dt - P[CHSL_LO]) / (P[CHSL_HI] - P[CHSL_LO]))) * (1 - (double)ov / chord);
		// how much of the last half second had a changing rhythm (this gap 1.3x the one before or more, either way)
		double eb = exp(-dt / .5), rr = dt / fmax(prevDt, 1e-3);
		chg = chg * eb + ((rr > 1.3 || rr < .77) && dt < .12 && dt > .02 ? 1 : 0) * (1 - eb);
		// sustained rolls: single notes ROLLS_GAP apart or less running one way over the keys for 3+
		// notes, turn after turn (1234 567 654 321): each run is hit like a chord. In a stretch made
		// mostly of them (recent share ROLLS_SHARE+) they count ROLLS_W, density and jack
		int rc = chord == 1 ? col[i] : -9;
		int rd = (rc >= 0 && rollCol >= 0 && rc != rollCol) ? (rc > rollCol ? 1 : -1) : 0;
		rollLen = rd == 0 ? 0 : rd == rollDir ? rollLen + 1 : 1;
		rollDir = rd; rollCol = rc;
		rollf = rollf * ec + (rollLen >= 2 ? under(dt, P[ROLLS_GAP]) : 0) * (1 - ec);
		double wRolls = chord == 1 ? under(dt, P[ROLLS_GAP]) * over(rollf, P[ROLLS_SHARE]) * (1 - wCyc) : 0;
		// how many rows in a row (RUN3_GAP apart or less) each column was hit
		for (int c = 0; c < 7; c++) crow[c] = (mask >> c) & 1 ? (dt < P[RUN3_GAP] ? crow[c] + 1 : 1) : 0;

		// --- the row's weight in the densities: every rule multiplies, in this order ---
		// burst wins over delay, delay wins over sweep (one rhythm reading per row)
		double sBurst = wBurst, sDelay = wDelay * (1 - wBurst), sSweep = wSweep * (1 - wDelay) * (1 - wBurst);
		double rf = apply(P[SWEEP_W], sSweep) * apply(delayW, sDelay) * apply(P[BURST_W], sBurst)
			* apply(P[FAST_W], wFast) * apply(P[STEADY_W], wSteady) * apply(P[STAIR_W], wStair)
			* (same ? P[SAME_DENS] : 1) * apply(P[CJ_DENS] * cjm, wCj) * csw * apply(P[MASH_W], wMash) * apply(P[CYC_W], wCyc)
			* apply(P[ALT_W], wAltS) * apply(P[BTW_S], wBs) * apply(P[BTW_C], wBc) * apply(P[ROLLS_W], wRolls) * (1 + P[TRANS_W] * chg)
			// faster rows need more than their share of the density (chordjacks have CJ_SLOW for this)
			* pow(P[SPEED_REF] / fmin(fmax(dt, .04), .16), P[SPEED_EXP] * (1 - wCj));
		double a = P[CHORD_EXP] + P[CHSL_E] * slow;
		int plain = a == P[CHORD_EXP] && chord < 8;
		double rw = (plain ? powA[2 * chord] : pow(chord, a)) * rf;
		ds += rw; dl += rw;
		fat = fat * exp(-dt / P[FAT_T]) + rw;
		if (hc[0] > 0) hs[0] += rf * (plain ? powA[(int)(2 * hc[0])] : pow(hc[0], a));
		if (hc[1] > 0) hs[1] += rf * (plain ? powA[(int)(2 * hc[1])] : pow(hc[1], a));
		double base = (1 - P[LONG_SHARE]) * ds / ts + P[LONG_SHARE] * dl / tl;
		double jc = (chord >= P[JACK_CHORD] ? (chord < 8 ? powJ[chord] : pow(chord, P[JACK_EXP] - 1)) : 1) * (same ? P[SAME_JACK] : 1)
			* apply(P[CJ_JACK] * cjm, wCj);
		double jf = P[JACK_GAP];
		for (int k = i; k < j; k++) {
			int c = col[k];
			double h = c < 3 ? hs[0] : c > 3 ? hs[1] : .5 * (hs[0] + hs[1]);
			double gap = t[k] - lastCol[c];
			double jack = pow(jf / fmax(gap, jf), P[JACK_CURVE]) / jf;
			// a roll / sweep row: the column comes back inside a rolling motion
			jack *= apply(P[ROLL_JACK], wSweep);
			// a one-hand block jack (see ohb above): speed, not control
			if (c != 3 && ohb[c > 3]) jack *= apply(P[OHB_W], under(gap, P[OHB_GAP]));
			// a column hit again in the very next row, outside a chordjack: RJ_W of the jack
			if (pmask > 0 && ((pmask >> c) & 1)) jack *= apply(P[RJ_W], (1 - wCj) * under(dt, P[CJ_GAP]));
			// sustained rolls (see wRolls above)
			jack *= apply(P[ROLLS_W], wRolls);
			// the third hit in a row or later, outside a chordjack
			if (crow[c] >= 3) jack *= apply(P[RUN3_W], 1 - wCj);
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
			lastGap[c] = gap;
			lastCol[c] = t[k];
			double rest = base + P[HAND_W] * h / ts + P[CHORD_W] * (chord - 1);
			double jk = P[JACK_W] * jack * jc;
			if (jk > P[JACK_CAP] * rest) jk = P[JACK_CAP] * rest + P[JACK_OVER] * (jk - P[JACK_CAP] * rest);
			d[k] = rest + jk;
			// fatigue: a hard part after a rest is easier than one at the end of a long hard stretch
			d[k] *= pow(fmin(fmax(fat / P[FAT_T] / base, .15), 1.2), P[FAT_EXP]);
			rjn[k] = pmask > 0 && ((pmask >> c) & 1);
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
		prevMask2 = prevMask; prevMask = mask; prevChord2 = prevChord; prevChord = chord; prevDt = dt;
		prevI = i;
		i = j;
	}
	// luck: a note over LUCK_SPIKE x the chart's median note (LUCK_FLOW x for a note whose column
	// was not in the row just before: a stream or trill note) keeps LUCK_KEEP of the excess
	if (n > 10) {
		double* tmp = malloc(sizeof(double) * n);
		memcpy(tmp, d, sizeof(double) * n);
		double med = kth(tmp, n, n / 2);
		free(tmp);
		for (int k = 0; k < n; k++) {
			double cp = (P[LUCK_FLOW] > 0 && !rjn[k] ? P[LUCK_FLOW] : P[LUCK_SPIKE]) * med;
			if (d[k] > cp) d[k] = cp + P[LUCK_KEEP] * (d[k] - cp);
		}
	}
	// stamina: the seconds with at least half the notes of a busy second (the mean of the busier
	// half of all seconds). A chart that keeps going is harder than one with breaks
	if (n > 1 && P[STAM_EXP] != 0) {
		int S = (int)floor(t[n - 1] - t[0]) + 1;
		double* sec = calloc(S, sizeof(double)); double* srt = malloc(sizeof(double) * S);
		for (int k = 0; k < n; k++) sec[(int)floor(t[k] - t[0])]++;
		memcpy(srt, sec, sizeof(double) * S);
		qsort(srt, S, sizeof(double), cmpd);
		int half = S / 2 > 1 ? S / 2 : 1, act = 0;
		double busy = 0;
		for (int q = 0; q < half; q++) busy += srt[S - 1 - q];
		busy /= half;
		for (int q = 0; q < S; q++) act += sec[q] >= .5 * busy;
		double f = pow(fmax(act, 10) / P[STAM_REF], P[STAM_EXP]);
		for (int k = 0; k < n; k++) d[k] *= f;
		free(sec); free(srt);
	}
	// a short chart (under SHORT_LEN s of notes) can be mashed through: (length / SHORT_LEN)^SHORT_EXP
	if (n > 1 && t[n - 1] - t[0] < P[SHORT_LEN]) {
		double f = pow(fmax(t[n - 1] - t[0], 1.0) / P[SHORT_LEN], P[SHORT_EXP]);
		for (int k = 0; k < n; k++) d[k] *= f;
	}
	free(rjn);
}

// does the expected gauge clear with skill lnS. ld: every note's ln difficulty; sum: the whole
// chart counted evenly (no cap)
static int clears(int n, const double* ld, int g, double lnS, double gain, double poor, int sum)
{
	double k = P[MISS_K], v = g == 2 ? 100 : 20, var = 0;
	for (int i = 0; i < n; i++) {
		double p = 1.0 / (1.0 + exp(-k * (ld[i] - lnS)));
		if (g == 2) {
			if (p > P[HARD_MISS_MAX]) p = P[HARD_MISS_MAX];
			// HARD takes less damage under 32%
			double dmg = poor * (v < 32 ? .6 : 1.0);
			v += (1 - p) * gain + p * dmg;
			var += p * (1 - p) * (gain - dmg) * (gain - dmg);
			if (v > 100) { v = 100; var = 0; }
			if (v - P[HARD_Z] * sqrt(var) < 2) return 0;
		} else {
			v += (1 - p) * gain + p * poor;
			if (!sum && v > 100) v = 100;
			if (v < 2) v = 2;
		}
	}
	if (g == 2) return 1;
	return v >= (sum ? 80 : P[TARGET]);
}

// SPEED: the search below halves lo .. hi SEARCH_STEPS times. Asking clears() at every step is what
// the calc used to spend 90% of its time on, so quick_* do the same sums with a fast exp() (right to
// about 12 digits) and clears() itself is only asked where that could matter. The search ends on the
// same number either way:
//  * EASY, GROOVE: more skill never ends on a lower gauge, so there is one point where the chart
//    starts to clear. clear_point() finds it, clears() confirms the two ends of the last step
//  * HARD: the spread starts over whenever the gauge is full, so a little more skill can turn a clear
//    into a fail and the steps themselves matter: all of them are taken, on quick_hard()
#define SEARCH_STEPS 32

// (built twice where the compiler can: the AVX2 one is used on processors that have it)
#if defined(__x86_64__) && defined(__linux__) && defined(__GNUC__) && !defined(__clang__)
#define FAST_LOOP __attribute__((target_clones("avx2", "default"), optimize("no-trapping-math")))
#else
#define FAST_LOOP
#endif
// 1 / (1 + exp(-k * (ld - lnS))) of every note
FAST_LOOP static void miss_chances(int n, const double* ld, double lnS, double k, double* p)
{
	for (int i = 0; i < n; i++) {
		double x = k * (lnS - ld[i]);
		x = x < -600 ? -600 : x;
		x = x > 600 ? 600 : x;
		// x = q ln 2 + r; adding 1.5 * 2^52 rounds, and leaves q in the low bits
		union { double d; unsigned long long u; } q, e;
		q.d = x * 1.4426950408889634 + 6755399441055744.0;
		double r = x - (q.d - 6755399441055744.0) * 0.6931471805599453;
		e.u = (q.u + 1023) << 52;
		double y = 1 + r * (1 + r * (1. / 2 + r * (1. / 6 + r * (1. / 24 + r * (1. / 120 + r * (1. / 720
			+ r * (1. / 5040 + r * (1. / 40320 + r * (1. / 362880 + r * (1. / 3628800))))))))));
		p[i] = 1.0 / (1.0 + y * e.d);
	}
}

// EASY, GROOVE: how far over (or, negative, under) its target the gauge ends with skill lnS, and how
// fast that grows with lnS (slope); p: work space
static double quick_margin(int n, const double* ld, double* p, double lnS, double gain, double poor, int sum, double* slope)
{
	double v = 20, top = sum ? 1e300 : 100, dv = 0, w = gain - poor;
	miss_chances(n, ld, lnS, P[MISS_K], p);
	for (int i = 0; i < n; i++) {
		double q = p[i];
		v += gain - q * w;
		dv += q * (1 - q);
		dv = v > top || v < 2 ? 0 : dv;
		v = v > top ? top : v;
		v = v < 2 ? 2 : v;
	}
	*slope = dv * w * P[MISS_K];
	return v - (sum ? 80 : P[TARGET]);
}

// HARD: 1 clears, 0 fails, -1 too close to call (something came within NEAR of one of the limits)
#define NEAR 1e-7
static int quick_hard(int n, const double* ld, double* p, double lnS, double gain, double poor)
{
	double v = 100, var = 0, cap = P[HARD_MISS_MAX], z = P[HARD_Z];
	for (int from = 0; from < n; from += 256) {
		int m = n - from < 256 ? n - from : 256;
		miss_chances(m, ld + from, lnS, P[MISS_K], p);
		for (int i = 0; i < m; i++) {
			double q = p[i] > cap ? cap : p[i];
			if (fabs(v - 32) < NEAR) return -1;
			double dmg = v < 32 ? poor * .6 : poor;
			v += (1 - q) * gain + q * dmg;
			var += q * (1 - q) * (gain - dmg) * (gain - dmg);
			if (v > 100 - NEAR) {
				if (v < 100 + NEAR) return -1;
				v = 100; var = 0;
				continue;
			}
			// v - z * sqrt(var) against 2, squared: the root is only needed close to it
			double over2 = v - 2, zz = z * z * var;
			if (over2 > 0 && over2 * over2 > zz * 1.001) continue;
			double low = over2 - z * sqrt(var);
			if (fabs(low) < NEAR) return -1;
			if (low < 0) return 0;
		}
	}
	return 1;
}

// where quick_margin crosses 0 between a and b, looked for around x (Newton's method, kept between the
// points already known to be under and over it)
static double clear_point(int n, const double* ld, double* p, double gain, double poor, int sum, double a, double b, double x)
{
	for (int it = 0; it < 80 && b - a > 1e-10; it++) {
		double slope, f = quick_margin(n, ld, p, x, gain, poor, sum, &slope);
		if (f != f) return f;
		if (f >= 0) b = x; else a = x;
		double step = slope > 1e-3 ? -f / slope : f >= 0 ? -.5 : .5;
		step = step > .5 ? .5 : step < -.5 ? -.5 : step;
		if (fabs(step) < 1e-10) return x + step;
		x += step;
		// (a step out of a .. b, or many small ones: halve it instead)
		if (!(x > a && x < b) || it % 8 == 7) x = .5 * (a + b);
	}
	return .5 * (a + b);
}

static double search(int n, const double* ld, double* p, int g, double gain, double poor, int sum, double guess)
{
	const double lo0 = log(0.05), hi0 = log(500.0);
	double lo = lo0, hi = hi0;
	if (g < 2) {
		double x = clear_point(n, ld, p, gain, poor, sum, lo, hi, guess);
		if (x == x) {
			for (int it = 0; it < SEARCH_STEPS; it++) {
				double mid = .5 * (lo + hi);
				if (mid >= x) hi = mid; else lo = mid;
			}
			if ((hi == hi0 || clears(n, ld, g, hi, gain, poor, sum)) && (lo == lo0 || !clears(n, ld, g, lo, gain, poor, sum)))
				return .5 * (lo + hi);
			lo = lo0; hi = hi0;
		}
	}
	for (int it = 0; it < SEARCH_STEPS; it++) {
		double mid = .5 * (lo + hi);
		int ok = g == 2 ? quick_hard(n, ld, p, mid, gain, poor) : -1;
		if (ok < 0) ok = clears(n, ld, g, mid, gain, poor, sum);
		if (ok) hi = mid; else lo = mid;
	}
	return .5 * (lo + hi);
}

// out[0..2]: the (ln) skill EASY, GROOVE and HARD need
static void gauges(int n, const double* ld, double total, double* out)
{
	double* p = malloc(sizeof(double) * n);
	double notes = n, guess = 0;
	for (int k = 0; k < n; k++) guess += ld[k] / notes;
	if (total <= 0) total = 160 + (notes + fmin(fmax(notes - 400, 0), 200)) * .16;
	for (int g = 0; g < 3; g++) {
		double gain, poor;
		if (g < 2) {
			// a TOTAL over TOTAL_CAP per note only counts TOTAL_KEEP of the excess
			double r = total / notes;
			if (P[TOTAL_CAP] > 0 && r > P[TOTAL_CAP]) r = P[TOTAL_CAP] + P[TOTAL_KEEP] * (r - P[TOTAL_CAP]);
			// the TOTAL per note matters less in play than on paper: pulled toward a normal .21
			r = .21 * pow(r / .21, 1 - P[TOTAL_PULL]);
			gain = GAIN[g] * r;
			poor = POOR[g] + P[EPOOR_SHARE] * EPOOR[g];
		} else {
			gain = GAIN[2];
			poor = (POOR[2] + P[EPOOR_SHARE] * EPOOR[2]) * lr2_damage_scale(total, notes);
		}
		out[g] = guess = search(n, ld, p, g, gain, poor, 0, guess);
		if (g < 2 && P[SUM_W] > 0) out[g] = (1 - P[SUM_W]) * out[g] + P[SUM_W] * search(n, ld, p, g, gain, poor, 1, guess);
	}
	free(p);
}

void calc(int n, const double* t, const int* col, double total, double* out)
{
	double* ld = malloc(sizeof(double) * n);
	note_diff(n, t, col, ld, NULL);
	for (int k = 0; k < n; k++) ld[k] = log(ld[k]);
	gauges(n, ld, total, out);
	free(ld);
}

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
	note_diff(n, t, col, ld, lab);
	tech_labels(n, t, lab);
	for (int k = 0; k < n; k++) ld[k] = log(ld[k]);
}

// calc and labels of one chart together: the notes are gone over once for both
void calc_labels(int n, const double* t, const int* col, double total, double* out, int* lab, double* ld)
{
	labels(n, t, col, lab, ld);
	gauges(n, ld, total, out);
}

void calc_all(int m, const int* off, const double* t, const int* col, const double* totals, double* out)
{
	#pragma omp parallel for schedule(dynamic)
	for (int i = 0; i < m; i++)
		calc(off[i + 1] - off[i], t + off[i], col + off[i], totals[i], out + 3 * i);
}

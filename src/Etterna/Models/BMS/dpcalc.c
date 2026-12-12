// The DP clear calc: how hard a DP chart (14K with a scratch lane per side, res extensa kb7-double14)
// is to EASY, GROOVE and HARD clear. The 7k clear calc's note model (leaderboard/site/tools/clearcalc.c,
// v57) made for two sides: each hand plays one side (its scratch and 7 keys), so the hand densities,
// one-hand jacks and block jacks are per side, and a scratch note has its own weight. Same LR2 gauges.
// Settings: tools/dpcalc/dpmodel.json (gen_dp.py writes the list below and the game's header).
// Columns: 0 1P scratch, 1-7 1P keys, 8-14 2P keys, 15 2P scratch (the game's order).
//
// Build: gcc -O2 -fopenmp -shared -fPIC -o dpcalc.so dpcalc.c -lm
#include <math.h>
#include <stdlib.h>
#include <string.h>
#define CYC_MAXP 8
#define NC 16

// BEGIN PARAMS (written by gen_dp.py from dpmodel.json, do not edit by hand)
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
	ALT_KEYS, ALT_W, ALT_SHARE, SCR_W, SCR_JACK, SCR_MIX, SCR_MIX_GAP, SIDE_EXP,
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
	"ALT_KEYS", "ALT_W", "ALT_SHARE", "SCR_W", "SCR_JACK", "SCR_MIX", "SCR_MIX_GAP", "SIDE_EXP",
};
// END PARAMS

static double P[NPARAM];
int dp_param_count(void) { return NPARAM; }
const char* dp_param_name(int i) { return i >= 0 && i < NPARAM ? PARAM_NAMES[i] : ""; }
void dp_set_params(const double* p, int n) { memcpy(P, p, sizeof(double) * (n < NPARAM ? n : NPARAM)); }

// gauges 0 EASY, 1 GROOVE, 2 HARD (this fork's LR2 values)
static const double GAIN[3] = { 1.2, 1.0, 0.1 };
static const double POOR[3] = { -4.8, -6.0, -10.0 };
static const double EPOOR[3] = { -1.6, -2.0, -2.0 };

static int side_of(int c) { return c < 8 ? 0 : 1; }
static int is_scr(int c) { return c == 0 || c == 15; }
static int popc(unsigned v) { int n = 0; for (; v; v &= v - 1) n++; return n; }
// a side's notes in a row mask (8 bits: its scratch and keys)
static unsigned side_mask(unsigned m, int s) { return (m >> (8 * s)) & 0xFF; }
static const unsigned SCR_BITS[2] = { 1u << 0, 1u << 7 }; // in side_mask: 1P scratch bit 0, 2P scratch bit 7

static double under(double x, double g)
{
	double r = P[RAMP];
	if (r <= 0) return x < g ? 1.0 : 0.0;
	double v = (g * (1 + r) - x) / (2 * g * r);
	return v < 0 ? 0 : v > 1 ? 1 : v;
}
static double over(double x, double g) { return P[RAMP] <= 0 ? (x > g ? 1.0 : 0.0) : 1 - under(x, g); }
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

// Every note's difficulty d (not ln). Notes sorted by time, then column.
static void note_diff(int n, const double* t, const int* col, double* d)
{
	char* rjn = calloc(n, 1);
	double ts = P[TS], tl = P[TL];
	double ds = 0, dl = 0, hs[2] = { 0, 0 }, last = t[0];
	double lastCol[NC], lastGap[NC], lastScrKey[2] = { -1e9, -1e9 }, lastSideKey[2] = { -1e9, -1e9 };
	int dirty[NC];
	for (int c = 0; c < NC; c++) { lastCol[c] = -1e9; lastGap[c] = 1e9; dirty[c] = 9; }
	int prevMask = -1, prevMask2 = -2, prevChord = 0, steady = 0, stairCol = -9, stairDir = 0;
	int hist[CYC_MAXP + 1], crun[CYC_MAXP + 1];
	for (int p = 0; p <= CYC_MAXP; p++) { hist[p] = -1; crun[p] = 0; }
	double prevDt = 1e9, cavg = 0, cjf = 0, altf = 0;
	int i = 0;
	while (i < n) {
		int j = i;
		while (j < n && t[j] - t[i] < fmax(P[CHORD_GAP], 1e-4)) j++;
		double dt = t[i] - last;
		last = t[i];
		double es = exp(-dt / ts), el = exp(-dt / tl);
		ds *= es; dl *= el; hs[0] *= es; hs[1] *= es;
		int chord = j - i, mask = 0, rowS[2] = { 0, 0 };
		for (int k = i; k < j; k++) { mask |= 1 << col[k]; rowS[side_of(col[k])]++; }
		int ov = popc(prevMask > 0 ? (unsigned)(mask & prevMask) : 0u);
		int same = chord >= 2 && mask == prevMask;
		int pmask = prevMask;
		int ohb[2] = { 0, 0 };
		for (int s = 0; s < 2; s++) {
			unsigned hm = side_mask(mask, s);
			ohb[s] = prevMask > 0 && mask != prevMask && popc(hm) >= 2 && hm == side_mask(prevMask, s);
		}
		double wAlt = (prevMask > 0 && (mask & prevMask) == 0 && popc(mask | prevMask) >= P[ALT_KEYS]) ? under(dt, P[ALT_GAP]) : 0;

		double wSweep = under(dt, P[SWEEP_GAP]);
		double wDelay = under(dt, P[DELAY_GAP]) * (1 - under(prevDt, P[DELAY_GAP]));
		double wBurst = under(dt, P[DELAY_GAP]) * (1 - under(cavg, P[BURST_AVG]));
		double wFast = (1 - wSweep) * under(dt, P[FAST_GAP]) * under(prevDt, P[FAST_GAP]);
		double wCj = (chord >= 3 && ov >= 2) ? under(dt, P[CJ_GAP]) : 0;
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
		int sc = (chord == 1 && !is_scr(col[i])) ? col[i] : -9;
		int sdir = (sc >= 0 && stairCol >= 0 && abs(sc - stairCol) == 1 && side_of(sc) == side_of(stairCol)) ? sc - stairCol : 0;
		double wStair = (sdir != 0 && sdir == stairDir) ? under(dt, P[STAIR_GAP]) : 0;
		stairCol = sc; stairDir = sdir;

		double ec = exp(-dt / P[CS_MEM]);
		cjf = cjf * ec + wCj * (1 - ec);
		cavg = cavg * ec + chord * (1 - ec);
		altf = altf * ec + wAlt * (1 - ec);
		double wAltS = wAlt * (1 - wCj) * (P[ALT_SHARE] > 0 ? over(altf, P[ALT_SHARE]) : 1.0);

		double cjm = fmax(P[CJ_RUN_MIN], 1 - P[CJ_RUN] * cjf);
		if (chord <= P[CJ_MIXED_MAX]) cjm *= apply(P[CJ_MIXED_W], under(cjf, P[CJ_MIXED]));
		if (dt > P[CJ_SLOW]) cjm *= pow(P[CJ_SLOW] / dt, P[CJ_SLOW_EXP]);
		double delayW = P[DELAY_W];
		if (prevChord >= 2 && chord <= P[GRACE_MAX]) delayW += (P[GRACE_W] - P[DELAY_W]) * fmin(1.0, cjf / P[GRACE_CJ]);
		double csw = 1;
		if (chord >= 3 && !same && cavg > P[CS_AVG])
			csw = apply(fmax(P[CS_MIN], 1 - P[CS_SLOPE] * (cavg - P[CS_AVG])), under(dt, P[CS_GAP]) * (1 - wCj));

		double sBurst = wBurst, sDelay = wDelay * (1 - wBurst), sSweep = wSweep * (1 - wDelay) * (1 - wBurst);
		double rf = apply(P[SWEEP_W], sSweep) * apply(delayW, sDelay) * apply(P[BURST_W], sBurst)
			* apply(P[FAST_W], wFast) * apply(P[STEADY_W], wSteady) * apply(P[STAIR_W], wStair)
			* (same ? P[SAME_DENS] : 1) * apply(P[CJ_DENS] * cjm, wCj) * csw * apply(P[MASH_W], wMash) * apply(P[CYC_W], wCyc)
			* apply(P[ALT_W], wAltS);
		double a = P[CHORD_EXP];
		// the row in the densities: each side's notes are one hand's chord (SIDE_EXP: how much a
		// row split over both hands counts as one chord, 1 = like 7k)
		double rw = pow(pow(rowS[0], a) + pow(rowS[1], a), P[SIDE_EXP]) * pow(chord, a * (1 - P[SIDE_EXP])) * rf;
		ds += rw; dl += rw;
		for (int s = 0; s < 2; s++) if (rowS[s] > 0) hs[s] += rf * pow(rowS[s], a);
		double base = (1 - P[LONG_SHARE]) * ds / ts + P[LONG_SHARE] * dl / tl;
		double jc = (chord >= P[JACK_CHORD] ? pow(chord, P[JACK_EXP] - 1) : 1) * (same ? P[SAME_JACK] : 1)
			* apply(P[CJ_JACK] * cjm, wCj);
		double jf = P[JACK_GAP];
		for (int k = i; k < j; k++) {
			int c = col[k], s = side_of(c), scr = is_scr(c);
			double h = hs[s];
			double gap = t[k] - lastCol[c];
			double jack = pow(jf / fmax(gap, jf), P[JACK_CURVE]) / jf;
			jack *= apply(P[ROLL_JACK], wSweep);
			if (!scr && ohb[s]) jack *= apply(P[OHB_W], under(gap, P[OHB_GAP]));
			double miniR = lastGap[c] / gap, wMini = over(miniR, P[MINI_RATIO]);
			jack *= apply(P[MINI_W], wMini);
			if (!scr && dirty[c] <= P[OH_FILL] && rowS[s] <= 1 + P[OH_FILL]) {
				double inCs = 1 - under(cavg, P[OH_AVG]);
				double wOh = under(gap, P[OH_GAP]);
				jack *= apply(P[OH_ST_W] + (P[OH_CS_W] - P[OH_ST_W]) * inCs, wOh);
			}
			if (scr) jack *= P[SCR_JACK];
			lastGap[c] = gap;
			lastCol[c] = t[k];
			double rest = base + P[HAND_W] * h / ts + P[CHORD_W] * (chord - 1);
			double jk = P[JACK_W] * jack * jc;
			if (jk > P[JACK_CAP] * rest) jk = P[JACK_CAP] * rest + P[JACK_OVER] * (jk - P[JACK_CAP] * rest);
			d[k] = rest + jk;
			// scratch: the hand leaves its keys for it. A scratch note counts SCR_W; one with keys of
			// its side close by (in the row, or SCR_MIX_GAP before / after) SCR_MIX more
			if (scr) {
				double near = rowS[s] > 1 ? 1.0 : under(t[k] - lastSideKey[s], P[SCR_MIX_GAP]);
				d[k] *= P[SCR_W] * apply(P[SCR_MIX], near);
			} else if (!(side_mask(mask, s) & SCR_BITS[s])) {
				// a key note just after a scratch of its side
				double near = under(t[k] - lastScrKey[s], P[SCR_MIX_GAP]);
				d[k] *= apply(P[SCR_MIX], .5 * near);
			}
			rjn[k] = pmask > 0 && ((pmask >> c) & 1);
		}
		for (int k = i; k < j; k++) {
			int c = col[k], s = side_of(c);
			if (is_scr(c)) lastScrKey[s] = t[k]; else lastSideKey[s] = t[k];
			if (is_scr(c)) continue;
			for (int c2 = 8 * s + 1 - s; c2 < 8 * s + 8 - s; c2++) if (c2 != c) dirty[c2]++;
		}
		for (int k = i; k < j; k++) dirty[col[k]] = 0;
		prevMask2 = prevMask; prevMask = mask; prevChord = chord; prevDt = dt;
		i = j;
	}
	if (n > 10) {
		double* tmp = malloc(sizeof(double) * n);
		memcpy(tmp, d, sizeof(double) * n);
		qsort(tmp, n, sizeof(double), cmpd);
		double med = tmp[n / 2];
		free(tmp);
		for (int k = 0; k < n; k++) {
			double cp = (P[LUCK_FLOW] > 0 && !rjn[k] ? P[LUCK_FLOW] : P[LUCK_SPIKE]) * med;
			if (d[k] > cp) d[k] = cp + P[LUCK_KEEP] * (d[k] - cp);
		}
	}
	if (n > 1 && t[n - 1] - t[0] < P[SHORT_LEN]) {
		double f = pow(fmax(t[n - 1] - t[0], 1.0) / P[SHORT_LEN], P[SHORT_EXP]);
		for (int k = 0; k < n; k++) d[k] *= f;
	}
	free(rjn);
}

static int clears(int n, const double* d, int g, double lnS, double gain, double poor, int sum)
{
	double k = P[MISS_K], v = g == 2 ? 100 : 20, var = 0;
	for (int i = 0; i < n; i++) {
		double p = 1.0 / (1.0 + exp(-k * (log(d[i]) - lnS)));
		if (g == 2) {
			if (p > P[HARD_MISS_MAX]) p = P[HARD_MISS_MAX];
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

static double search(int n, const double* d, int g, double gain, double poor, int sum)
{
	double lo = log(0.05), hi = log(500.0);
	for (int it = 0; it < 32; it++) {
		double mid = .5 * (lo + hi);
		if (clears(n, d, g, mid, gain, poor, sum)) hi = mid; else lo = mid;
	}
	return .5 * (lo + hi);
}

// out[0..2]: the (ln) skill EASY, GROOVE and HARD need
void dp_calc(int n, const double* t, const int* col, double total, double* out)
{
	double* d = malloc(sizeof(double) * n);
	note_diff(n, t, col, d);
	double notes = n;
	if (total <= 0) total = 160 + (notes + fmin(fmax(notes - 400, 0), 200)) * .16;
	for (int g = 0; g < 3; g++) {
		double gain, poor;
		if (g < 2) {
			double r = total / notes;
			if (P[TOTAL_CAP] > 0 && r > P[TOTAL_CAP]) r = P[TOTAL_CAP] + P[TOTAL_KEEP] * (r - P[TOTAL_CAP]);
			gain = GAIN[g] * r;
			poor = POOR[g] + P[EPOOR_SHARE] * EPOOR[g];
		} else {
			gain = GAIN[2];
			poor = (POOR[2] + P[EPOOR_SHARE] * EPOOR[2]) * lr2_damage_scale(total, notes);
		}
		out[g] = search(n, d, g, gain, poor, 0);
		if (g < 2 && P[SUM_W] > 0) out[g] = (1 - P[SUM_W]) * out[g] + P[SUM_W] * search(n, d, g, gain, poor, 1);
	}
	free(d);
}

// every note's ln difficulty (for the debug view)
void dp_note_diffs(int n, const double* t, const int* col, double* ld)
{
	note_diff(n, t, col, ld);
	for (int k = 0; k < n; k++) ld[k] = log(ld[k]);
}

void dp_calc_all(int m, const int* off, const double* t, const int* col, const double* totals, double* out)
{
	#pragma omp parallel for schedule(dynamic)
	for (int i = 0; i < m; i++)
		dp_calc(off[i + 1] - off[i], t + off[i], col + off[i], totals[i], out + 3 * i);
}

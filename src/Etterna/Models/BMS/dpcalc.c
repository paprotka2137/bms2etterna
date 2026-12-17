// The DP clear calc: how hard a DP chart (14K with a scratch lane per side, res extensa kb7-double14)
// is to EASY, GROOVE and HARD clear. The 7k clear calc's note model (leaderboard/site/tools/clearcalc.c,
// v57) made for two hands: in DP each hand plays one side (its scratch and 7 keys, more keys than it has
// fingers), so (v3) every pattern rule of the 7k calc (delays, bursts, sweeps, steady runs, stairs,
// cycles, trills, chordjacks, chordstreams, jacks) looks at one side's rows on their own: two hands
// each running its own steady stream at another tempo is two easy streams, not a stream of delays.
// The densities count both hands, each side's rows with that side's weight. DP rules on top: a chord
// stretched wide in one hand (SPAN_*), a hand that has to move over more keys than it has fingers in a
// short time (MOVE_*), both hands hitting chords together (BOTH_W), and the scratch (SCR_*); (v4, from
// the player's notes) the keys where the hand is asymmetric (HK_*: left 2/3, right 5/6), the two rows
// of keys (ROWMIX_W: a chord on 1357 and 246 at once), stairs of one hand: single notes, chord shapes
// moving ("double stairs", STAIR_C) and stairs next to held keys (STAIR_A), and a hand looping one
// figure (REP_*).
// Same LR2 gauges. Settings: tools/dpmodel.json (gen_dp.py writes the list below and the game's header).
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
	LUCK_KEEP, LUCK_FLOW, CYC_GAP, CYC_W, CYC_REPS, ALT_GAP, ALT_KEYS, ALT_W,
	ALT_SHARE, SCR_W, SCR_JACK, SCR_MIX, SCR_MIX_GAP, SPAN_MIN, SPAN_W, MOVE_T,
	MOVE_KEYS, MOVE_W, BOTH_W, REP_W, ODD_W, REP_C, BAL_W, JUMP_MIN,
	JUMP_GAP, JUMP_W, HK_W, HK_C, ROWMIX_W, ROWSAME_W, STAIR_C, STAIR_A,
	STAIR_ROLL, STAIR_RW, FAM_W, CPX_W, CPX_C, CPX_K0, CPX_K1, CPX_K2, CPX_K3, CPX_K4, CPX_K5,
	CPX_K6, CPX_K7, CPX_K8, CPX_K9, CPX_K10, CPX_K11, CPX_K12, CPX_K13,
	FW0, FW1, FW2, FW3, FW4, FW5, FW6, FW7, FW8,
	FW9, FW10, FW11, FW12, FW13, FW14, FW15, FW16, FW17,
	FW18, FW19, FW20, FW21, FW22, FW23, FW24, FW25, FW26,
	FW27, FW28, FW29, FW30, FW31, FW32, FW33, FW34, FW35,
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
	"LUCK_KEEP", "LUCK_FLOW", "CYC_GAP", "CYC_W", "CYC_REPS", "ALT_GAP", "ALT_KEYS", "ALT_W",
	"ALT_SHARE", "SCR_W", "SCR_JACK", "SCR_MIX", "SCR_MIX_GAP", "SPAN_MIN", "SPAN_W", "MOVE_T",
	"MOVE_KEYS", "MOVE_W", "BOTH_W", "REP_W", "ODD_W", "REP_C", "BAL_W", "JUMP_MIN",
	"JUMP_GAP", "JUMP_W", "HK_W", "HK_C", "ROWMIX_W", "ROWSAME_W", "STAIR_C", "STAIR_A",
	"STAIR_ROLL", "STAIR_RW", "FAM_W", "CPX_W", "CPX_C", "CPX_K0", "CPX_K1", "CPX_K2", "CPX_K3", "CPX_K4", "CPX_K5",
	"CPX_K6", "CPX_K7", "CPX_K8", "CPX_K9", "CPX_K10", "CPX_K11", "CPX_K12", "CPX_K13",
	"FW0", "FW1", "FW2", "FW3", "FW4", "FW5", "FW6", "FW7", "FW8",
	"FW9", "FW10", "FW11", "FW12", "FW13", "FW14", "FW15", "FW16", "FW17",
	"FW18", "FW19", "FW20", "FW21", "FW22", "FW23", "FW24", "FW25", "FW26",
	"FW27", "FW28", "FW29", "FW30", "FW31", "FW32", "FW33", "FW34", "FW35",
};
// END PARAMS

// BEGIN FAMILIES (written by tools/dpcalc/famtable.py from src/patterns.json, do not edit by hand)
// the pattern families of the site's #/patterns page: feature means / spreads over all fragments and each
// family's centre in spread units (the same 14 features as complexity())
#define NFAM 36
static const double FAM_MU[14] = {9.7502, 1.21419, 0.199574, 0.0727986, 0.111275, 0.554989, 2.09008, 1.87208, 0.284825, 0.231776, 0.0539645, 0.0152868, 0.0667675, 0.261032};
static const double FAM_SD[14] = {2.46235, 0.325919, 0.253425, 0.134358, 0.147198, 0.197158, 0.78253, 1.96842, 0.125991, 0.182168, 0.132136, 0.0887935, 0.167084, 0.223808};
static const double FAM_C[NFAM][14] = {
	{-0.17, 1.3, 1.42, 1.57, 0.66, -0.38, -0.83, 0.91, -0.12, -0.69, -0.2, -0.13, -0.34, -0.36}, // 0
	{-0.15, -0.35, -0.4, -0.34, -0.27, 0.17, 0.29, -0.3, 0.11, 0.07, -0.11, -0.09, 4.57, 1.21}, // 1
	{0.69, -0.64, -0.76, -0.53, 1.37, -0.67, -0.55, -0.9, -0.76, 0.59, -0.34, -0.15, -0.35, -0.8}, // 2
	{-0.39, 0.32, 0.35, 0.19, 1.55, -0.99, -0.84, 1.06, -0.14, -0.57, -0.01, -0.06, -0.17, 0.48}, // 3
	{-0.2, -0.64, -0.75, -0.53, -0.57, 0.52, 0.68, -0.88, 0.22, -0.49, -0.3, -0.13, -0.36, 0.32}, // 4
	{-0.49, 2.23, 2.46, -0.11, 0.29, -1.25, -1.51, 0.78, 0.02, 0.14, 0.38, -0.1, -0.24, -0.21}, // 5
	{-0.43, -0.5, -0.58, -0.49, -0.7, 1.07, 1.71, -0.7, 0.64, 1.44, -0.34, -0.16, -0.34, -0.17}, // 6
	{-0.17, -0.64, -0.75, -0.53, -0.46, 0.43, 0.24, -0.89, -1.16, 1.16, -0.16, -0.12, -0.32, 0.02}, // 7
	{1.03, -0.63, -0.74, -0.53, -0.56, 1.02, 0.12, -0.87, 1.34, 1.79, -0.39, -0.16, -0.36, -1.01}, // 8
	{-0.43, 0.14, 0.16, -0.04, -0.21, 0.09, -0.33, 1.44, -1.35, 0.61, 0.04, -0.11, -0.29, 0.14}, // 9
	{-0.27, 1.83, 1.95, 2.72, -0.44, 0.81, 0.24, 0.66, -0.3, -0.48, -0.06, -0.16, -0.29, -0.43}, // 10
	{-0.33, -0.63, -0.73, -0.52, 2.66, -1.5, -0.91, -0.84, 0.43, -0.3, -0.17, -0.09, -0.16, 0.19}, // 11
	{-0.66, -1.32, -0.29, -0.3, -0.46, -1.82, -1.42, 0, 0.08, -0.78, -0.12, 4, 0.26, 0.72}, // 12
	{-0.31, 0.07, 0.07, -0.05, -0.28, 0.4, -0.18, 1.19, 0.82, 0.63, -0.12, -0.12, -0.3, 0.18}, // 13
	{-0.48, 0.21, 0.26, 0.03, -0.59, 0.84, 1.16, 0.56, -0.36, -0.16, -0.17, -0.15, -0.26, 0.35}, // 14
	{-0.66, -0.53, -0.58, -0.49, -0.38, -1.05, -0.88, -0.6, 0.13, 0.36, 2.29, -0.05, 0.05, 0.34}, // 15
	{0.96, -0.64, -0.76, -0.53, -0.16, -0.21, 0.29, -0.9, 0.16, -0.16, -0.39, -0.15, -0.36, -1.03}, // 16
	{-0.75, 1.28, 1.25, 0.86, -0, -0.08, -0.49, 0.95, -0.41, -0.35, 2.63, -0.12, -0.08, 0.3}, // 17
	{-0.52, 2.45, 2.41, 3.51, 0.67, -0.26, -1.01, 0.86, -0.06, -0.63, 0.43, -0.14, -0.2, -0.29}, // 18
	{1.14, -0.62, -0.74, -0.53, -0.7, 1.03, 1.26, -0.87, 0.12, -0.28, -0.4, -0.17, -0.36, -0.98}, // 19
	{3.79, -0.56, -0.67, -0.46, -0.19, -0.19, 0.44, -0.68, 0.06, -0.1, -0.37, -0.16, 0.28, -0.02}, // 20
	{-0.5, 0.93, 0.99, 1.2, -0.31, 0.51, 0.09, 0.81, -0.23, -0.7, -0.07, -0.15, -0.32, 0.28}, // 21
	{-0.38, 0.26, 0.34, -0.2, -0.31, -0.3, -0.24, 0.95, -0.09, -0.77, -0.1, -0.01, -0.3, 0.49}, // 22
	{-0.5, -0.39, -0.45, -0.35, -0.71, 1.19, 2.32, -0.45, -1.86, 1.92, -0.25, -0.15, -0.34, -0.6}, // 23
	{0.72, 0.27, 0.34, 0.23, -0.5, 0.65, 0.47, 0.76, -0.05, -0.45, -0.39, -0.17, -0.36, -1.03}, // 24
	{-0.35, -0.65, -0.76, -0.53, -0.39, 0.52, 0.03, -0.9, 1.52, 1.1, -0.13, -0.09, -0.25, 0.34}, // 25
	{-0.57, 0.46, 0.46, 0.29, -0.09, -0.04, -0.17, 1.01, -0.21, -0.51, 0.2, -0.08, 1.98, 1.17}, // 26
	{0.8, 0.14, 0.17, 0.09, 0.72, -0.42, -0.55, 1.18, -0.08, -0.2, -0.38, -0.15, -0.35, -1}, // 27
	{1.52, -0.64, -0.76, -0.52, 2.52, -1.28, -0.86, -0.88, 0.85, -0, -0.39, -0.16, -0.32, -0.98}, // 28
	{-0.33, -0.63, -0.66, -0.5, 0.85, -1.12, -0.54, -0.67, -0.08, -0.3, -0.02, 0.12, 1.66, 2.36}, // 29
	{-0.3, -0.66, -0.75, -0.53, 0.46, -0.64, -0.26, -0.88, 0.33, -0.15, -0.17, -0.04, -0.31, 0.37}, // 30
	{-0.74, 3.72, 2.65, 3.24, 0.03, -1.13, -1.64, 1.05, -0.29, 0.45, 5.76, -0.1, -0.25, -0.56}, // 31
	{-0.87, 0.17, 0.24, -0.34, -0.62, -2.03, -1.98, -0.04, -0.03, 1.61, 5.88, -0.06, -0.12, -0.5}, // 32
	{-0.24, -3.15, -0.71, -0.5, -0.75, -2.8, -2.59, -0.72, -1.53, -1.24, -0.36, 10.18, 0.04, 0.31}, // 33
	{-0.36, 1.78, 2.08, -0.14, -0.47, 0.79, 0.52, 0.42, -0.1, 0.43, -0.03, -0.15, -0.31, -0.31}, // 34
	{-0.45, -0.61, -0.7, -0.52, -0.45, 0.24, 0.41, -0.8, 0.16, 0.09, -0.21, -0.09, 1.65, 1.25}, // 35
};
// END FAMILIES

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
// a column's place on its side: 0 the scratch, 1..7 the keys from the outside in for 1P, from the
// inside out for 2P (key 1 of each side is the leftmost key of that side)
static int local_of(int c) { return c < 8 ? c : c == 15 ? 0 : c - 7; }
// a key's place in its hand from the outside (next to the scratch) in: 1P key k is k, 2P key k is 8 - k.
// 2 and 3 of the left hand / 5 and 6 of the right hand sit where the hand is asymmetric: the middle
// finger has to reach over for them, or the ring finger takes both
static int hard_key(int c) { int l = c < 8 ? c : c == 15 ? 0 : c - 7; int h = c < 8 ? l : 8 - l; return l > 0 && (h == 2 || h == 3); }
static int ctz8(unsigned v) { int n = 0; while (n < 8 && !((v >> n) & 1)) n++; return n; }
static int top8(unsigned v) { int n = 7; while (n > 0 && !((v >> n) & 1)) n--; return n; }
static int popc(unsigned v) { int n = 0; for (; v; v &= v - 1) n++; return n; }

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

// How complex the hand's last few rows look to a player (v5): a linear score of the same 14 fragment
// features as tools/dpcalc/patterns.py (density, keys per row, chords, both key rows, stairs, zigzag,
// hand travel, span, keys 2/3 5/6, loops, jacks, scratch, odd rhythm, uneven gaps), the weights
// (CPX_K*, CPX_C) fitted on a DP player's names, verdicts and "which is harder" picks for the pattern
// families (tools/dpcalc/cpx.py). wt / wm / ws: the window's rows (time, key bits 1..7, scratch), w rows.
static double complexity(const double* wt, const int* wm, const int* ws, int w, int side, int* famOut)
{
	*famOut = -1;
	if (w < 4) return 0;
	double dur = fmax(wt[w - 1] - wt[0], 0.05), f[14];
	int nk = 0, ch = 0, both = 0, hardn = 0, sc = 0, spanN = 0, spanS = 0;
	for (int i = 0; i < w; i++) {
		int m = wm[i], k = popc(m);
		nk += k; ch += k >= 2; both += (m & 0xAA) && (m & 0x54); sc += ws[i];
		for (int b = 1; b < 8; b++) if ((m >> b) & 1 && (side == 0 ? (b == 2 || b == 3) : (b == 5 || b == 6))) hardn++;
		if (k >= 2) { spanN++; spanS += top8(m) - ctz8(m); }
	}
	if (nk == 0) nk = 1;
	int st = 0, zz = 0, pdir = 0; double trav = 0;
	for (int i = 1; i < w; i++) {
		if (!wm[i] || !wm[i - 1]) continue;
		double a = 0, b2 = 0; int na = 0, nb = 0;
		for (int q = 1; q < 8; q++) { if ((wm[i - 1] >> q) & 1) { a += q; na++; } if ((wm[i] >> q) & 1) { b2 += q; nb++; } }
		double d = b2 / nb - a / na; trav += fabs(d);
		int sd = (d > 0) - (d < 0);
		if (sd && fabs(d) <= 1.5 && sd == pdir) st++;
		if (sd && pdir && sd != pdir) zz++;
		if (sd) pdir = sd;
	}
	int odd = 0; double gs = 0, gs2 = 0;
	for (int i = 1; i < w; i++) { double g = wt[i] - wt[i - 1]; gs += g; gs2 += g * g; }
	for (int i = 2; i < w; i++) {
		double g0 = wt[i - 1] - wt[i - 2], g1 = wt[i] - wt[i - 1];
		if (g0 > 0 && g1 > 0) {
			double rr = log(g1 / g0), best = 1e9;
			static const double SIMPLE[5] = { 1, 2, .5, 4, .25 };
			for (int q = 0; q < 5; q++) best = fmin(best, fabs(rr - log(SIMPLE[q])));
			if (best > .08) odd++;
		}
	}
	double mg = gs / (w - 1), cv = mg > 0 ? sqrt(fmax(0, gs2 / (w - 1) - mg * mg)) / mg : 0;
	int loops = 0, jacks = 0;
	for (int i = 2; i < w; i++) {
		if (!wm[i]) continue;
		for (int q = i - 4 < 0 ? 0 : i - 4; q < i - 1; q++) if (wm[q] == wm[i]) { loops++; break; }
	}
	for (int i = 1; i < w; i++) if (wm[i] & wm[i - 1]) jacks++;
	f[0] = w / dur; f[1] = (double)nk / w; f[2] = (double)ch / w; f[3] = (double)both / w;
	f[4] = (double)st / (w - 1); f[5] = (double)zz / (w - 1); f[6] = trav / (w - 1); f[7] = spanN ? (double)spanS / spanN : 0;
	f[8] = (double)hardn / nk; f[9] = (double)loops / w; f[10] = (double)jacks / (w - 1); f[11] = (double)sc / w;
	f[12] = (double)odd / (w - 2 > 1 ? w - 2 : 1); f[13] = cv;
	double h = P[CPX_C];
	for (int q = 0; q < 14; q++) h += P[CPX_K0 + q] * f[q];
	// the nearest family (v6): FW<family> on the note, FAM_W of the way
	double best = 1e18;
	for (int a = 0; a < NFAM; a++) {
		double dd = 0;
		for (int q = 0; q < 14; q++) { double z = (f[q] - FAM_MU[q]) / FAM_SD[q] - FAM_C[a][q]; dd += z * z; }
		if (dd < best) { best = dd; *famOut = a; }
	}
	return h < -2.5 ? -2.5 : h > 2.5 ? 2.5 : h;
}

// the debug view's numbers per note (dp_note_debug), NULL when not asked: DBG_N values a note
#define DBG_N 11
enum { DB_ROW, DB_HAND, DB_CPX, DB_STAIR, DB_ROWTYPE, DB_HARD, DB_BASE, DB_HANDD, DB_JACK, DB_D, DB_FAM };
static double* dbg = NULL;

// One side (hand) at a time: every note of that side gets its row weight in the densities (rf), its
// jack part (jk, before the cap), its chord size in the side (sc), a hand factor (hf: span, moves)
// and whether its column was in the side's row just before (rj).
static void side_pass(int n, const double* t, const int* col, int s, double* rf, double* jk, int* sc, double* hf, char* rj)
{
	int* idx = malloc(sizeof(int) * n);
	int m = 0;
	for (int k = 0; k < n; k++) if (side_of(col[k]) == s) idx[m++] = k;
	if (m == 0) { free(idx); return; }
	double lastCol[8], lastGap[8];
	int dirty[8];
	for (int c = 0; c < 8; c++) { lastCol[c] = -1e9; lastGap[c] = 1e9; dirty[c] = 9; }
	int prevMask = -1, prevMask2 = -2, prevChord = 0, steady = 0, stairCol = -9, stairDir = 0;
	int hist[CYC_MAXP + 1], crun[CYC_MAXP + 1];
	for (int p = 0; p <= CYC_MAXP; p++) { hist[p] = -1; crun[p] = 0; }
	double prevDt = 1e9, cavg = 0, cjf = 0, altf = 0, repf = 0, last = t[idx[0]];
	int prevKey = -9; // the key of the side's last row when it was one key
	int prevRow = 0;  // the row type of the side's last row with keys (1 front, 2 back, 3 both)
	// the side's recent key hits for MOVE (time and key), a ring
	double mvT[64]; int mvK[64], mvN = 0, mvH = 0;
	// the side's last 8 rows for complexity(): time, key bits 1..7 (key number from the left), scratch
	double cwT[8]; int cwM[8], cwS[8], cwN = 0;
	int a0 = 0;
	while (a0 < m) {
		int a1 = a0;
		while (a1 < m && t[idx[a1]] - t[idx[a0]] < fmax(P[CHORD_GAP], 1e-4)) a1++;
		double now = t[idx[a0]];
		double dt = now - last;
		last = now;
		int chord = a1 - a0, mask = 0, keys = 0, lo = 9, hi = -1;
		for (int q = a0; q < a1; q++) {
			int l = local_of(col[idx[q]]);
			mask |= 1 << l;
			if (l > 0) { keys++; if (l < lo) lo = l; if (l > hi) hi = l; }
		}
		int ov = popc(prevMask > 0 ? (unsigned)(mask & prevMask) : 0u);
		int same = chord >= 2 && mask == prevMask;
		int pmask = prevMask;
		double wAlt = (prevMask > 0 && (mask & prevMask) == 0 && popc(mask | prevMask) >= P[ALT_KEYS]) ? under(dt, P[ALT_GAP]) : 0;
		double wSweep = under(dt, P[SWEEP_GAP]);
		double wDelay = under(dt, P[DELAY_GAP]) * (1 - under(prevDt, P[DELAY_GAP]));
		double wBurst = under(dt, P[DELAY_GAP]) * (1 - under(cavg, P[BURST_AVG]));
		double wFast = (1 - wSweep) * under(dt, P[FAST_GAP]) * under(prevDt, P[FAST_GAP]);
		double wCj = (chord >= 3 && ov >= 2) ? under(dt, P[CJ_GAP]) : 0;
		double wCyc = 0;
		for (int p = CYC_MAXP; p >= 1; p--) hist[p] = p > 1 ? hist[p - 1] : prevMask;
		for (int p = 2; p <= CYC_MAXP; p++) {
			crun[p] = (hist[p] >= 0 && mask == hist[p]) ? crun[p] + 1 : 0;
			if (crun[p] == 0 || chord > 3) continue;
			int u = mask, ok = 1;
			for (int q = 1; q < p && ok; q++) { if (hist[q] < 0 || (u & hist[q])) ok = 0; else u |= hist[q]; }
			if (!ok) continue;
			double sv = fmin(1.0, crun[p] / (p * P[CYC_REPS]));
			if (sv > wCyc) wCyc = sv;
		}
		wCyc *= under(dt, P[CYC_GAP]);
		// DP: a hand looping one figure (the side's rows repeat the rows p back, p 2..8, for a whole
		// turn of p rows or more): learned once, played on repeat. REP_W (REP_C more for chords)
		double wRep = 0;
		for (int p = 2; p <= CYC_MAXP; p++) if (crun[p] > 0) wRep = fmax(wRep, fmin(1.0, crun[p] / (double)p));
		// a rhythm at an odd ratio to the gap before (not 1, 2 or 4 times it): ODD_W
		double wOdd = 0;
		if (dt > 0 && prevDt > 0 && dt < .5 && prevDt < .5) {
			double rr = log(dt / prevDt), best = 1e9;
			static const double SIMPLE[5] = { 1, 2, 4, .5, .25 };
			for (int q = 0; q < 5; q++) best = fmin(best, fabs(rr - log(SIMPLE[q])));
			wOdd = best > .08 ? 1 : 0;
		}
		double wMash = (prevMask2 >= 0 && mask == prevMask2 && (mask & prevMask) == 0 && chord <= P[MASH_MAX]) ? under(dt, P[MASH_GAP]) : 0;
		if (dt < P[STEADY_GAP] * (1 + P[RAMP]) && fabs(dt - prevDt) <= P[STEADY_TOL] * dt) steady++; else steady = 0;
		double wSteady = (steady >= P[STEADY_RUN] && chord >= P[STEADY_CHORD]) ? under(dt, P[STEADY_GAP]) : 0;
		// stairs: the hand's keys move one key on from the row before, the same way as the step before.
		// A single note (STAIR_W), a chord shape moving as a whole ("double stairs", STAIR_C more) or a
		// moving part next to keys held in place (STAIR_A more: the stair has to be played a set way)
		int kmask = mask & 0xFE, pk = prevMask > 0 ? (prevMask & 0xFE) : 0;
		int common = kmask & pk, mv = kmask & ~common, pmv = pk & ~common;
		int sdir = 0;
		if (mv && pmv && popc(mv) == popc(pmv)) {
			if (((pmv << 1) & 0xFE) == mv) sdir = 1;
			else if ((pmv >> 1) == mv) sdir = -1;
		}
		// two voices of chords both stepping the same way (lowest and highest key one or two keys on,
		// "double stairs"): 4+7 -> 3+5 -> 2+6 -> 1+4
		if (!sdir && popc(kmask) >= 2 && popc(pk) >= 2 && !common) {
			int plo = ctz8(pk), phi = top8(pk), clo = ctz8(kmask), chi = top8(kmask);
			int dlo = clo - plo, dhi = chi - phi;
			if (dlo != 0 && dhi != 0 && (dlo > 0) == (dhi > 0) && abs(dlo) <= 2 && abs(dhi) <= 2) sdir = dlo > 0 ? 1 : -1;
		}
		// a stair up to STAIR_GAP s a step is played key by key (stairK); one faster than STAIR_ROLL is
		// swept through like a roll instead (STAIR_RW)
		double wStair0 = (sdir != 0 && sdir == stairDir) ? under(dt, P[STAIR_GAP]) : 0;
		double wRoll = wStair0 * under(dt, P[STAIR_ROLL]);
		double wStair = wStair0 - wRoll;
		double stairK = P[STAIR_W] * (popc(mv) >= 2 ? P[STAIR_C] : 1) * (common ? P[STAIR_A] : 1);
		stairDir = sdir; (void)stairCol;
		double ec = exp(-dt / P[CS_MEM]);
		cjf = cjf * ec + wCj * (1 - ec);
		cavg = cavg * ec + chord * (1 - ec);
		altf = altf * ec + wAlt * (1 - ec);
		repf = repf * ec + wRep * (1 - ec);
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
		double rw = apply(P[SWEEP_W], sSweep) * apply(delayW, sDelay) * apply(P[BURST_W], sBurst)
			* apply(P[FAST_W], wFast) * apply(P[STEADY_W], wSteady) * apply(stairK, wStair) * apply(P[STAIR_RW], wRoll)
			* (same ? P[SAME_DENS] : 1) * apply(P[CJ_DENS] * cjm, wCj) * csw * apply(P[MASH_W], wMash) * apply(P[CYC_W], wCyc)
			* apply(P[ALT_W], wAltS) * apply(chord >= 2 ? P[REP_W] * P[REP_C] : P[REP_W], wRep) * apply(P[ODD_W], wOdd * (1 - wSweep));
		double jc = (chord >= P[JACK_CHORD] ? pow(chord, P[JACK_EXP] - 1) : 1) * (same ? P[SAME_JACK] : 1)
			* apply(P[CJ_JACK] * cjm, wCj);
		// DP: a chord stretched over SPAN_MIN+ keys of the hand (key 1 and 6 at once), and a hand that
		// hit MOVE_KEYS+ different keys in the last MOVE_T s (it can't keep a finger on each)
		double wSpan = keys >= 2 ? over(hi - lo, P[SPAN_MIN]) : 0;
		for (int q = a0; q < a1; q++) {
			int l = local_of(col[idx[q]]);
			if (l == 0) continue;
			mvT[mvH] = now; mvK[mvH] = l; mvH = (mvH + 1) & 63; if (mvN < 64) mvN++;
		}
		int seen = 0;
		for (int q = 0; q < mvN; q++) {
			int at = (mvH - 1 - q) & 63;
			if (now - mvT[at] > P[MOVE_T]) break;
			seen |= 1 << mvK[at];
		}
		double wMove = fmin(1.0, fmax(0.0, popc(seen) - P[MOVE_KEYS] + 1) / 2.0);
		// a single key JUMP_MIN+ keys from the single key just before (JUMP_GAP or less ago): the hand travels
		int curKey = (keys == 1 && chord == 1) ? lo : -9;
		double wJump = (curKey > 0 && prevKey > 0 && abs(curKey - prevKey) >= P[JUMP_MIN]) ? under(dt, P[JUMP_GAP]) : 0;
		prevKey = keys >= 1 ? (keys == 1 ? lo : -9) : prevKey;
		// the two rows of the DP keys: 1357 (front) and 246 (back). A chord on both rows at once
		// (ROWMIX_W); a single note on the same row as the hand's row just before (ROWSAME_W: going
		// back and forth on one row is what the hand learns first)
		int odd = kmask & 0xAA, even = kmask & 0x54;
		int rowType = odd && even ? 3 : odd ? 1 : even ? 2 : 0;
		double wSame = (keys == 1 && rowType != 0 && rowType == prevRow) ? under(dt, P[FAST_GAP] * 3) : 0;
		prevRow = rowType ? rowType : prevRow;
		if (cwN == 8) { memmove(cwT, cwT + 1, 7 * sizeof(double)); memmove(cwM, cwM + 1, 7 * sizeof(int)); memmove(cwS, cwS + 1, 7 * sizeof(int)); cwN = 7; }
		cwT[cwN] = now; cwM[cwN] = kmask; cwS[cwN] = mask & 1; cwN++;
		int cw0 = 0;
		while (cw0 < cwN - 1 && now - cwT[cw0] > 1.2) cw0++;
		int fam = -1;
		double cpx = complexity(cwT + cw0, cwM + cw0, cwS + cw0, cwN - cw0, s, &fam);
		double famw = fam >= 0 ? apply(P[FW0 + fam], P[FAM_W]) : 1;
		double hand = exp(P[CPX_W] * cpx) * famw * apply(P[SPAN_W], wSpan) * apply(P[MOVE_W], wMove) * apply(P[JUMP_W], wJump)
			* (rowType == 3 ? P[ROWMIX_W] : 1) * apply(P[ROWSAME_W], wSame);
		double jf = P[JACK_GAP];
		for (int q = a0; q < a1; q++) {
			int k = idx[q], l = local_of(col[k]);
			double gap = t[k] - lastCol[l];
			double jack = pow(jf / fmax(gap, jf), P[JACK_CURVE]) / jf;
			jack *= apply(P[ROLL_JACK], wSweep);
			double miniR = lastGap[l] / gap, wMini = over(miniR, P[MINI_RATIO]);
			jack *= apply(P[MINI_W], wMini);
			if (l > 0 && dirty[l] <= P[OH_FILL] && keys <= 1 + P[OH_FILL]) {
				double inCs = 1 - under(cavg, P[OH_AVG]);
				jack *= apply(P[OH_ST_W] + (P[OH_CS_W] - P[OH_ST_W]) * inCs, under(gap, P[OH_GAP]));
			}
			if (l == 0) jack *= P[SCR_JACK];
			lastGap[l] = gap;
			lastCol[l] = t[k];
			rf[k] = rw;
			if (dbg) {
				double* o = dbg + (size_t)k * DBG_N;
				o[DB_ROW] = rw; o[DB_CPX] = cpx; o[DB_STAIR] = wStair * stairK; o[DB_ROWTYPE] = rowType; o[DB_HARD] = hard_key(col[k]); o[DB_FAM] = fam;
			}
			jk[k] = P[JACK_W] * jack * jc;
			sc[k] = chord;
			hf[k] = hand * (hard_key(col[k]) ? P[HK_W] * (keys >= 2 ? P[HK_C] : 1) : 1);
			if (dbg) dbg[(size_t)k * DBG_N + DB_HAND] = hf[k];
			rj[k] = pmask > 0 && ((pmask >> l) & 1);
		}
		for (int q = a0; q < a1; q++) {
			int l = local_of(col[idx[q]]);
			if (l == 0) continue;
			for (int l2 = 1; l2 < 8; l2++) if (l2 != l) dirty[l2]++;
		}
		for (int q = a0; q < a1; q++) dirty[local_of(col[idx[q]])] = 0;
		prevMask2 = prevMask; prevMask = mask; prevChord = chord; prevDt = dt;
		a0 = a1;
	}
	free(idx);
}

// Every note's difficulty d (not ln). Notes sorted by time, then column.
static void note_diff(int n, const double* t, const int* col, double* d)
{
	double* rf = malloc(sizeof(double) * n);
	double* jk = malloc(sizeof(double) * n);
	double* hf = malloc(sizeof(double) * n);
	int* sc = malloc(sizeof(int) * n);
	char* rjn = calloc(n, 1);
	for (int s = 0; s < 2; s++) side_pass(n, t, col, s, rf, jk, sc, hf, rjn);
	double ts = P[TS], tl = P[TL], a = P[CHORD_EXP];
	double ds = 0, dl = 0, hs[2] = { 0, 0 }, last = t[0];
	double lastScr[2] = { -1e9, -1e9 }, lastKey[2] = { -1e9, -1e9 };
	int i = 0;
	while (i < n) {
		int j = i;
		while (j < n && t[j] - t[i] < fmax(P[CHORD_GAP], 1e-4)) j++;
		double dt = t[i] - last;
		last = t[i];
		double es = exp(-dt / ts), el = exp(-dt / tl);
		ds *= es; dl *= el; hs[0] *= es; hs[1] *= es;
		int rowS[2] = { 0, 0 }, rowK[2] = { 0, 0 };
		double rfS[2] = { 0, 0 };
		for (int k = i; k < j; k++) {
			int s = side_of(col[k]);
			rowS[s]++; rfS[s] += rf[k];
			if (!is_scr(col[k])) rowK[s]++;
		}
		// each side's notes with that side's row weight; both hands on a chord at once BOTH_W
		double rw = 0;
		for (int s = 0; s < 2; s++) if (rowS[s] > 0) {
			rfS[s] /= rowS[s];
			double c = rfS[s] * pow(rowS[s], a);
			hs[s] += c;
			rw += c;
		}
		if (rowS[0] >= 2 && rowS[1] >= 2) rw *= P[BOTH_W];
		ds += rw; dl += rw;
		double base = (1 - P[LONG_SHARE]) * ds / ts + P[LONG_SHARE] * dl / tl;
		for (int k = i; k < j; k++) {
			int c = col[k], s = side_of(c);
			// BAL_W: both hands busy at once (the less busy hand's density)
			double rest = (base + P[HAND_W] * hs[s] / ts + P[BAL_W] * fmin(hs[0], hs[1]) / ts + P[CHORD_W] * (sc[k] - 1)) * hf[k];
			double jj = jk[k];
			if (jj > P[JACK_CAP] * rest) jj = P[JACK_CAP] * rest + P[JACK_OVER] * (jj - P[JACK_CAP] * rest);
			d[k] = rest + jj;
			if (dbg) {
				double* o = dbg + (size_t)k * DBG_N;
				o[DB_BASE] = base * hf[k]; o[DB_HANDD] = (P[HAND_W] * hs[s] / ts + P[CHORD_W] * (sc[k] - 1)) * hf[k]; o[DB_JACK] = jj;
			}
			// scratch: the hand leaves its keys for it. A scratch note counts SCR_W; one with keys of
			// its side close by (in the row, or SCR_MIX_GAP before) SCR_MIX more
			if (is_scr(c)) {
				double near = rowK[s] > 0 ? 1.0 : under(t[k] - lastKey[s], P[SCR_MIX_GAP]);
				d[k] *= P[SCR_W] * apply(P[SCR_MIX], near);
			} else {
				double near = under(t[k] - lastScr[s], P[SCR_MIX_GAP]);
				d[k] *= apply(P[SCR_MIX], .5 * near);
			}
		}
		for (int k = i; k < j; k++) {
			int s = side_of(col[k]);
			if (is_scr(col[k])) lastScr[s] = t[k]; else lastKey[s] = t[k];
		}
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
	free(rf); free(jk); free(hf); free(sc); free(rjn);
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

// every note's numbers for the debug view and the lab (tools/dpcalc/drivers.py): row weight in the
// densities, hand factor, pattern complexity, stair weight, key row type, asymmetric key, density part,
// hand density part, jack part (all of d before luck / short), final d; out: n * DBG_N values
void dp_note_debug(int n, const double* t, const int* col, double* out)
{
	double* d = malloc(sizeof(double) * n);
	memset(out, 0, sizeof(double) * (size_t)n * DBG_N);
	dbg = out;
	note_diff(n, t, col, d);
	dbg = NULL;
	for (int k = 0; k < n; k++) out[(size_t)k * DBG_N + DB_D] = d[k];
	free(d);
}

// The DP clear calc: how hard a DP chart (14K with a scratch lane per side, res extensa kb7-double14)
// is to EASY, GROOVE and HARD clear. In DP each hand plays one side: its scratch and 7 keys, more keys
// than it has fingers. In order:
//   finger_pass  which finger plays every note, the cheapest way through the chart for each hand, and what
//                that costs: far reaches, fingers that have to jump to another key or repeat one, crossed
//                fingers, chords on both rows of keys (1357 and 246 at once)
//   side_pass    one hand's rows: chords repeated in place or a figure looped are lighter, jacks
//   note_diff    every note's difficulty: notes a second of both hands and of its own hand, times its
//                fingering, plus its jack; scratch notes, and keys right around a scratch, on top
//   clears       a player of some skill misses each note with a chance that grows with its difficulty; the
//                gauge is followed as a spread of runs, and the chart needs the skill where CLEAR_P of the
//                runs clear EASY / GROOVE (HARD: where the gauge stays off 0, HARD_Z spreads down)
// LR2 gauges. There are no rules for named patterns (stairs, trills ...): they come out hard or easy
// through the fingers they need. dp_debug gives all of it per note for the game's debug view (F5 in song
// select). Settings: tools/dpmodel.json (fitted in tools/dpcalc, see its README.txt).
// Columns: 0 1P scratch, 1-7 1P keys, 8-14 2P keys, 15 2P scratch (the game's order).
//
// Build: gcc -O2 -fopenmp -shared -fPIC -o dpcalc.so dpcalc.c -lm
#include <math.h>
#include <stdlib.h>
#include <string.h>
#define LOOP_MAX 8
#define NC 16

// BEGIN PARAMS (written by gen_dp.py from dpmodel.json, do not edit by hand)
enum {
	TS, TL, LONG_SHARE, HAND_W, HAND_Q, CHORD_EXP, CHORD_GAP, SAME_W,
	LOOP_W, STAY_W, JACK_W, JACK_GAP, JACK_CURVE, JACK_CAP, JACK_OVER, CJ_GAP,
	CJ_JACK, ROLL_W, ROLL_GAP, SCR_W, SCR_JACK, SCR_MIX, SCR_MIX_GAP, FG_W,
	FG_D, FG_T, FT_SLIDE, FT_FAR, FT_JACK, FT_MR, FO_T2, FO_ALT,
	FO_M5, FO_M6, FO_ROWS, FO_FAR, FO_SCR, FO_X, RUN_W, FO_PALM,
	SHORT_LEN, SHORT_EXP, RAMP, MISS_K, EPOOR_SHARE, TOTAL_CAP, TOTAL_KEEP, TARGET,
	CLEAR_P, CLEAR_SD, HARD_Z, HARD_MISS_MAX,
	NPARAM
};
static const char* PARAM_NAMES[NPARAM] = {
	"TS", "TL", "LONG_SHARE", "HAND_W", "HAND_Q", "CHORD_EXP", "CHORD_GAP", "SAME_W",
	"LOOP_W", "STAY_W", "JACK_W", "JACK_GAP", "JACK_CURVE", "JACK_CAP", "JACK_OVER", "CJ_GAP",
	"CJ_JACK", "ROLL_W", "ROLL_GAP", "SCR_W", "SCR_JACK", "SCR_MIX", "SCR_MIX_GAP", "FG_W",
	"FG_D", "FG_T", "FT_SLIDE", "FT_FAR", "FT_JACK", "FT_MR", "FO_T2", "FO_ALT",
	"FO_M5", "FO_M6", "FO_ROWS", "FO_FAR", "FO_SCR", "FO_X", "RUN_W", "FO_PALM",
	"SHORT_LEN", "SHORT_EXP", "RAMP", "MISS_K", "EPOOR_SHARE", "TOTAL_CAP", "TOTAL_KEEP", "TARGET",
	"CLEAR_P", "CLEAR_SD", "HARD_Z", "HARD_MISS_MAX",
};
// END PARAMS

static double P[NPARAM];
int dp_param_count(void) { return NPARAM; }
const char* dp_param_name(int i) { return i >= 0 && i < NPARAM ? PARAM_NAMES[i] : ""; }
static double clear_z; // CLEAR_P of a normal distribution is under this many spreads
static void find_all_ways(void);
void dp_set_params(const double* p, int n)
{
	memcpy(P, p, sizeof(double) * (n < NPARAM ? n : NPARAM));
	find_all_ways();
	double lo = -8, hi = 8;
	for (int it = 0; it < 60; it++) {
		clear_z = .5 * (lo + hi);
		if (0.5 * erfc(-clear_z / 1.4142135623730951) >= P[CLEAR_P]) hi = clear_z; else lo = clear_z;
	}
}

// gauges 0 EASY, 1 GROOVE, 2 HARD (this fork's LR2 values)
static const double GAIN[3] = { 1.2, 1.0, 0.1 };
static const double POOR[3] = { -4.8, -6.0, -10.0 };
static const double EPOOR[3] = { -1.6, -2.0, -2.0 };

static int side_of(int c) { return c < 8 ? 0 : 1; }
static int is_scr(int c) { return c == 0 || c == 15; }
// a column's place on its side: 0 the scratch, 1..7 the keys from the outside in for 1P, from the
// inside out for 2P (key 1 of each side is the leftmost key of that side)
static int local_of(int c) { return c < 8 ? c : c == 15 ? 0 : c - 7; }
static int popc(unsigned v) { int n = 0; for (; v; v &= v - 1) n++; return n; }

static double under(double x, double g)
{
	double r = P[RAMP];
	if (r <= 0) return x < g ? 1.0 : 0.0;
	double v = (g * (1 + r) - x) / (2 * g * r);
	return v < 0 ? 0 : v > 1 ? 1 : v;
}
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


// ---- the finger model ----
// DP is 7 keys and a scratch per hand with 5 fingers (iidx.org/dp, ereter's finger placement). Keys are
// counted from the thumb side: 1 the innermost key, 7 the outermost, 8 the scratch. Base placement: thumb
// 1 and 3, index 2 and 3, middle 4, ring 5 and 6, pinky 7 (and the scratch); other reaches cost more
// (middle-5, middle-6, thumb-5 / pinky-5, index-4 ...). For each hand the calc finds the cheapest way to
// finger all its rows (Viterbi over the rows: every row's possible finger assignments, the cost of each
// and of going to it from the row before), then every note gets the cost of how it is played: its reach,
// plus a finger moving from another key (FT_SLIDE: ring 5-6, index 2-3 ..., FT_FAR more for each key it
// jumps over) or repeating its key (FT_JACK) shortly after, by 1 / (1 + (gap / FG_T)^2), plus crossed
// fingers in a chord (FO_X, middle-6 is crossed) and chords on both rows of keys (FO_ROWS).
enum { FT, FI, FM, FR, FP };
// reach cost of key k (1..8, from the thumb side) with finger f, < 0: can't
static double reach(int k, int f)
{
	switch (k) {
		case 1: return f == FT ? 0 : f == FI ? P[FO_FAR] : -1;
		case 2: return f == FI ? 0 : f == FT ? P[FO_T2] : f == FM ? P[FO_FAR] : -1;
		case 3: return f == FT || f == FI ? 0 : f == FM ? P[FO_FAR] : -1;
		case 4: return f == FM ? 0 : f == FI ? P[FO_ALT] : f == FR ? P[FO_FAR] : -1;
		case 5: return f == FR ? 0 : f == FM ? P[FO_M5] : f == FT || f == FP ? P[FO_FAR] : -1;
		case 6: return f == FR ? 0 : f == FM ? P[FO_M6] : -1;
		case 7: return f == FP ? 0 : f == FR ? P[FO_FAR] : -1;
		case 8: return f == FP ? P[FO_SCR] : f == FR ? P[FO_FAR] : -1;
	}
	return -1;
}
#define FMAXA 12
#define RUN_KEYS 3
typedef struct { int nk; int key[8]; int fin[8]; double run, cost, cross; } FAssign;
// every way to finger each set of keys (bit k - 1: key k from the thumb side), the cheapest FMAXA of them,
// worked out once per set of settings (dp_set_params)
static FAssign ways[256][FMAXA];
static int nways[256];
static void find_ways(int mask)
{
	FAssign* out = ways[mask];
	int keys[8], nk = 0, n = 0;
	for (int k = 1; k <= 8; k++) if ((mask >> (k - 1)) & 1) keys[nk++] = k;
	int fin[8], used = 0, q = 0;
	fin[0] = -1;
	// depth first over the keys, every finger once
	while (nk > 0 && nk <= 5 && q >= 0) {
		fin[q]++;
		if (fin[q] > FP) { if (q > 0) used &= ~(1 << fin[q - 1]); q--; continue; }
		if (((used >> fin[q]) & 1) || reach(keys[q], fin[q]) < 0) continue;
		if (q < nk - 1) { used |= 1 << fin[q]; q++; fin[q] = -1; continue; }
		FAssign A;
		int cross = 0;
		A.nk = nk; A.cost = 0;
		// a chord of RUN_KEYS or more keys, all side by side: the hand is put down on them as it is, so only
		// RUN_W of the fingers' reaches and of being on both rows counts
		double run = nk >= RUN_KEYS && keys[nk - 1] < 8 && keys[nk - 1] - keys[0] == nk - 1 ? P[RUN_W] : 1;
		for (int a = 0; a < nk; a++) {
			A.key[a] = keys[a]; A.fin[a] = fin[a];
			A.cost += run * reach(keys[a], fin[a]);
			for (int b = a + 1; b < nk; b++) if (fin[b] < fin[a]) cross++;
		}
		// crossed fingers, and a chord on both rows of keys (1357 and 246: two heights)
		int odd = 0, even = 0;
		for (int a = 0; a < nk; a++) if (keys[a] < 8) { if (keys[a] & 1) odd = 1; else even = 1; }
		A.run = run;
		A.cross = cross * P[FO_X] + (odd && even ? run * P[FO_ROWS] : 0);
		A.cost += A.cross;
		// kept in order, cheapest first
		int at = n < FMAXA ? n++ : FMAXA - 1;
		if (at == FMAXA - 1 && n == FMAXA && out[at].nk && out[at].cost <= A.cost) continue;
		while (at > 0 && out[at - 1].cost > A.cost) { out[at] = out[at - 1]; at--; }
		out[at] = A;
	}
	if (n == 0) {
		// more keys than fingers (or a set no placement reaches): palmed, FO_PALM a key
		out[0].nk = nk; out[0].cost = nk * P[FO_PALM]; out[0].cross = 0; out[0].run = 1;
		for (int a = 0; a < nk; a++) { out[0].key[a] = keys[a]; out[0].fin[a] = -1; }
		n = 1;
	}
	nways[mask] = n;
}
static void find_all_ways(void)
{
	memset(ways, 0, sizeof(ways));
	for (int m = 1; m < 256; m++) find_ways(m);
}

// every note's finger cost (fc), one hand (side s) at a time: a beam search over the rows that keeps, for
// each candidate way of playing so far, every finger's last key and time, so a finger moving or repeating
// counts from its own last note (several rows back), not only from the row before
#define FBEAM 8
#define PALM_KEYS 5
typedef struct { double cost, lt[5]; int lk[5], back, opt; } FState;
// how much each finger is held up at a moment: g[f] by its own last note, w[f] by its weak neighbour's
static void finger_wait(const FState* s, double now, double* g, double* w)
{
	double h[5];
	for (int f = 0; f < 5; f++) {
		double x = (now - s->lt[f]) / P[FG_T];
		g[f] = s->lk[f] > 0 ? 1.0 / (1.0 + x * x) : 0;
		h[f] = now - s->lt[f] > 1e-6 ? g[f] : 0;
		w[f] = 0;
	}
	// middle and ring right after each other hold each other back
	w[FR] = P[FT_MR] * h[FM];
	w[FM] = P[FT_MR] * h[FR];
}
static double finger_move(const FState* s, const double* g, const double* w, int key, int f)
{
	if (f < 0) return 0;
	double c = w[f];
	if (s->lk[f] > 0) c += s->lk[f] == key ? P[FT_JACK] * g[f] : P[FT_SLIDE] * g[f] * (1 + P[FT_FAR] * (abs(s->lk[f] - key) - 1));
	return c;
}
// a column's key from the thumb side: 1 innermost .. 7 outermost, 8 the scratch
static int thumb_key(int c) { return is_scr(c) ? 8 : c < 8 ? 8 - c : c - 7; }
static void finger_pass(int n, const double* t, const int* col, int s, double* fc, int* fing, char* stay)
{
	int* idx = malloc(sizeof(int) * n);
	int m = 0;
	for (int k = 0; k < n; k++) if (side_of(col[k]) == s) idx[m++] = k;
	if (!m) { free(idx); return; }
	int* r0 = malloc(sizeof(int) * (m + 1));
	int* set = malloc(sizeof(int) * m);
	int R = 0, a0 = 0;
	while (a0 < m) {
		int a1 = a0, mask = 0;
		while (a1 < m && t[idx[a1]] - t[idx[a0]] < fmax(P[CHORD_GAP], 1e-4)) mask |= 1 << (thumb_key(col[idx[a1++]]) - 1);
		set[R] = mask; r0[R++] = a0; a0 = a1;
	}
	r0[R] = m;
	FState* beam = malloc(sizeof(FState) * FBEAM * (R + 1));
	int* nb = malloc(sizeof(int) * (R + 1));
	nb[0] = 1; beam[0].cost = 0; beam[0].back = beam[0].opt = -1;
	for (int f = 0; f < 5; f++) { beam[0].lk[f] = 0; beam[0].lt[f] = -1e9; }
	for (int r = 0; r < R; r++) {
		const FAssign* W = ways[set[r]];
		int na = nways[set[r]], nc = 0;
		double now = t[idx[r0[r]]], cost[FBEAM * FMAXA];
		const FState* prev = beam + (size_t)r * FBEAM;
		for (int b = 0; b < nb[r]; b++) {
			double g[5], w[5];
			finger_wait(prev + b, now, g, w);
			for (int a = 0; a < na; a++) {
				double x = prev[b].cost + W[a].cost;
				for (int q = 0; q < W[a].nk; q++) x += finger_move(prev + b, g, w, W[a].key[q], W[a].fin[q]);
				cost[nc++] = x;
			}
		}
		// keep the FBEAM cheapest, one per finger layout (last keys)
		FState* next = beam + (size_t)(r + 1) * FBEAM;
		// (low[b]: the cheapest one left that comes from way b)
		int kept = 0, low[FBEAM];
		for (int b = 0; b < nb[r]; b++) {
			low[b] = b * na;
			for (int x = b * na + 1; x < (b + 1) * na; x++) if (cost[x] < cost[low[b]]) low[b] = x;
		}
		for (int pass = 0; pass < nc && kept < FBEAM; pass++) {
			int best = low[0];
			for (int b = 1; b < nb[r]; b++) if (cost[low[b]] < cost[best]) best = low[b];
			if (cost[best] > 1e17) break;
			const FAssign* A = W + best % na;
			FState S = prev[best / na];
			S.cost = cost[best]; S.back = best / na; S.opt = best % na;
			for (int q = 0; q < A->nk; q++) if (A->fin[q] >= 0) { S.lk[A->fin[q]] = A->key[q]; S.lt[A->fin[q]] = now; }
			cost[best] = 1e18;
			low[S.back] = S.back * na;
			for (int x = S.back * na + 1; x < (S.back + 1) * na; x++) if (cost[x] < cost[low[S.back]]) low[S.back] = x;
			int dup = 0;
			for (int y = 0; y < kept && !dup; y++) dup = !memcmp(next[y].lk, S.lk, sizeof(S.lk));
			if (!dup) next[kept++] = S;
		}
		nb[r + 1] = kept;
	}
	// back through the cheapest way: each note's reach, moves and crossed fingers
	int b = 0;
	for (int r = R; r >= 1; r--) {
		const FState* S = beam + (size_t)r * FBEAM + b;
		const FState* V = beam + (size_t)(r - 1) * FBEAM + S->back;
		const FAssign* A = ways[set[r - 1]] + S->opt;
		double g[5], w[5];
		finger_wait(V, t[idx[r0[r - 1]]], g, w);
		// keys struck one after another faster than ROLL_GAP: the hand rolls over them, no finger has to
		// aim. The whole hand down again on the same 5 to 7 keys: palmed, nothing to finger
		double ease = r > 1 && !(set[r - 1] & set[r - 2]) ? apply(P[ROLL_W], under(t[idx[r0[r - 1]]] - t[idx[r0[r - 2]]], P[ROLL_GAP])) : 1;
		if (r > 1 && set[r - 1] == set[r - 2] && popc(set[r - 1] & 127) >= PALM_KEYS) ease = 0;
		for (int q = r0[r - 1]; q < r0[r]; q++) {
			int k = thumb_key(col[idx[q]]);
			for (int x = 0; x < A->nk; x++) if (A->key[x] == k) {
				int f = A->fin[x];
				fc[idx[q]] = (f >= 0 ? A->run * reach(k, f) : P[FO_PALM]) + finger_move(V, g, w, k, f) + A->cross / A->nk;
				fc[idx[q]] *= ease;
				fing[idx[q]] = f;
				stay[idx[q]] = f >= 0 && V->lk[f] == k;
				break;
			}
		}
		b = S->back;
	}
	free(idx); free(r0); free(set); free(beam); free(nb);
}

// two hands' densities together (HAND_Q): 1 adds them up, higher counts the busier hand more
static double hands(double a, double b)
{
	double q = P[HAND_Q];
	return q == 1 || a <= 0 || b <= 0 ? a + b : pow(pow(a, q) + pow(b, q), 1 / q);
}

// One side (hand) at a time: every note gets its row's weight in the densities (rf) and its jack part (jk,
// before the cap)
static void side_pass(int n, const double* t, const int* col, int s, const double* fc, const char* stay, double* rf, double* jk)
{
	int* idx = malloc(sizeof(int) * n);
	int m = 0;
	for (int k = 0; k < n; k++) if (side_of(col[k]) == s) idx[m++] = k;
	double lastCol[8], last = m ? t[idx[0]] : 0;
	for (int c = 0; c < 8; c++) lastCol[c] = -1e9;
	int prev = -1, hist[LOOP_MAX + 1], run[LOOP_MAX + 1];
	for (int p = 0; p <= LOOP_MAX; p++) { hist[p] = -1; run[p] = 0; }
	for (int a0 = 0, a1; a0 < m; a0 = a1) {
		int mask = 0;
		for (a1 = a0; a1 < m && t[idx[a1]] - t[idx[a0]] < fmax(P[CHORD_GAP], 1e-4); a1++) mask |= 1 << local_of(col[idx[a1]]);
		double dt = t[idx[a0]] - last;
		last = t[idx[a0]];
		int chord = a1 - a0;
		// the hand's chord again: nothing to move, SAME_W
		int same = chord >= 2 && mask == prev;
		// the hand loops one figure (its rows repeat the rows p back, p 2..8, for a whole turn or more):
		// learned once, played on repeat, LOOP_W
		double loop = 0;
		for (int p = LOOP_MAX; p >= 1; p--) hist[p] = p > 1 ? hist[p - 1] : prev;
		for (int p = 2; p <= LOOP_MAX; p++) {
			run[p] = hist[p] >= 0 && mask == hist[p] ? run[p] + 1 : 0;
			loop = fmax(loop, fmin(1.0, run[p] / (double)p));
		}
		// 5 to 7 keys again: the palm goes down once more, one hit however many keys it takes
		int palm = same && popc(mask & 254) >= PALM_KEYS;
		// rolled over (see finger_pass): the keys of a roll are nearly one chord
		double roll = prev > 0 && !(mask & prev) ? under(dt, P[ROLL_GAP]) : 0;
		// a chordjack: 3+ notes of the hand, 2+ of them in its row before too
		double cj = !palm && chord >= 3 && prev > 0 && popc(mask & prev) >= 2 ? under(dt, P[CJ_GAP]) : 0;
		// how awkward the row is to finger goes into the densities (a stretch of it adds up), and
		// fingers that stay on the key they hit last count STAY_W
		double fr = 0, st = 0;
		for (int q = a0; q < a1; q++) { fr += fc[idx[q]]; st += stay[idx[q]]; }
		double rw = (same ? P[SAME_W] : 1) * apply(P[LOOP_W], loop) * exp(P[FG_D] * fr / chord) * apply(P[STAY_W], st / chord) * apply(P[ROLL_W], roll);
		if (palm) rw /= pow(chord, P[CHORD_EXP]);
		for (int q = a0; q < a1; q++) {
			int k = idx[q], l = local_of(col[k]);
			double gap = fmax(t[k] - lastCol[l], P[JACK_GAP]);
			lastCol[l] = t[k];
			rf[k] = rw;
			jk[k] = P[JACK_W] * pow(P[JACK_GAP] / gap, P[JACK_CURVE]) / P[JACK_GAP] * (l == 0 ? P[SCR_JACK] : 1) * apply(P[CJ_JACK], cj);
		}
		prev = mask;
	}
	free(idx);
}

// Every note's difficulty d (not ln). Notes sorted by time, then column. parts (4 a note) and fing: for the
// debug view, or NULL.
static void note_diff(int n, const double* t, const int* col, double* d, double* parts, int* fing)
{
	double* rf = malloc(sizeof(double) * n);
	double* jk = malloc(sizeof(double) * n);
	double* fc = calloc(n, sizeof(double));
	int* fg = malloc(sizeof(int) * n);
	char* stay = calloc(n, 1);
	for (int s = 0; s < 2; s++) {
		finger_pass(n, t, col, s, fc, fg, stay);
		side_pass(n, t, col, s, fc, stay, rf, jk);
	}
	double ts = P[TS], tl = P[TL];
	double dl[2] = { 0, 0 }, hs[2] = { 0, 0 }, last = t[0];
	double lastScr[2] = { -1e9, -1e9 }, lastKey[2] = { -1e9, -1e9 };
	for (int i = 0, j; i < n; i = j) {
		double dt = t[i] - last;
		last = t[i];
		double es = exp(-dt / ts), el = exp(-dt / tl);
		int rowS[2] = { 0, 0 }, rowK[2] = { 0, 0 };
		double rfS[2] = { 0, 0 };
		for (int s = 0; s < 2; s++) {
			dl[s] *= el; hs[s] *= es;
		}
		for (j = i; j < n && t[j] - t[i] < fmax(P[CHORD_GAP], 1e-4); j++) {
			int s = side_of(col[j]);
			rowS[s]++; rfS[s] += rf[j];
			if (!is_scr(col[j])) rowK[s]++;
		}
		for (int s = 0; s < 2; s++) if (rowS[s] > 0) {
			// a hand's chord of c notes counts as c^CHORD_EXP
			double c = rfS[s] / rowS[s] * pow(rowS[s], P[CHORD_EXP]);
			hs[s] += c; dl[s] += c;
		}
		double base = (1 - P[LONG_SHARE]) * hands(hs[0], hs[1]) / ts + P[LONG_SHARE] * hands(dl[0], dl[1]) / tl;
		for (int k = i; k < j; k++) {
			int s = side_of(col[k]);
			double own = P[HAND_W] * hs[s] / ts;
			double rest = (base + own) * exp(P[FG_W] * fc[k]), jj = jk[k];
			if (jj > P[JACK_CAP] * rest) jj = P[JACK_CAP] * rest + P[JACK_OVER] * (jj - P[JACK_CAP] * rest);
			d[k] = rest + jj;
			// scratch: the hand leaves its keys for it. A scratch note counts SCR_W; one with keys of its
			// side close by (in the row, or SCR_MIX_GAP before) SCR_MIX more, and a key right after a
			// scratch half of that
			if (is_scr(col[k]))
				d[k] *= P[SCR_W] * apply(P[SCR_MIX], rowK[s] > 0 ? 1.0 : under(t[k] - lastKey[s], P[SCR_MIX_GAP]));
			else
				d[k] *= apply(P[SCR_MIX], .5 * under(t[k] - lastScr[s], P[SCR_MIX_GAP]));
			if (parts) {
				double f = d[k] / (rest + jj), *o = parts + 4 * (size_t)k;
				o[0] = base * f; o[1] = own * f; o[2] = (rest - base - own) * f; o[3] = jj * f;
			}
		}
		for (int k = i; k < j; k++) {
			if (is_scr(col[k])) lastScr[side_of(col[k])] = t[k]; else lastKey[side_of(col[k])] = t[k];
		}
	}
	// a short chart (under SHORT_LEN s of notes) can be scraped through: (length / SHORT_LEN)^SHORT_EXP
	if (n > 1 && t[n - 1] - t[0] < P[SHORT_LEN]) {
		double f = pow(fmax(t[n - 1] - t[0], 1.0) / P[SHORT_LEN], P[SHORT_EXP]);
		for (int k = 0; k < n; k++) d[k] *= f;
	}
	if (fing) memcpy(fing, fg, sizeof(int) * n);
	free(rf); free(jk); free(fc); free(fg); free(stay);
}

// moments of min(X, c) / max(X, f) for X normal with mean *m and variance *v (the gauge's edges)
static void clip_hi(double* m, double* v, double c)
{
	double s = sqrt(*v);
	if (s < 1e-9) { if (*m > c) *m = c; return; }
	double a = (c - *m) / s, Ph = 0.5 * erfc(-a / 1.4142135623730951), ph = exp(-a * a / 2) / 2.5066282746310002;
	double e1 = *m * Ph - s * ph + c * (1 - Ph);
	double e2 = (*m * *m + *v) * Ph - s * (c + *m) * ph + c * c * (1 - Ph);
	*m = e1; *v = fmax(0, e2 - e1 * e1);
}
static void clip_lo(double* m, double* v, double f)
{
	double s = sqrt(*v);
	if (s < 1e-9) { if (*m < f) *m = f; return; }
	double b = (f - *m) / s, Pb = 0.5 * erfc(-b / 1.4142135623730951), pb = exp(-b * b / 2) / 2.5066282746310002;
	double e1 = *m * (1 - Pb) + s * pb + f * Pb;
	double e2 = (*m * *m + *v) * (1 - Pb) + s * (f + *m) * pb + f * f * Pb;
	*m = e1; *v = fmax(0, e2 - e1 * e1);
}

// does a player of skill lnS clear, p: work space, ld: every note's ln difficulty; margin (EASY, GROOVE):
// how far over (or, negative, under) clearing the gauge is, in spreads
static int clears(int n, const double* ld, double* p, int g, double lnS, double gain, double poor, double* margin)
{
	double k = P[MISS_K];
	for (int i = 0; i < n; i++) p[i] = 1.0 / (1.0 + exp(-k * (ld[i] - lnS)));
	if (g == 2) {
		double v = 100, var = 0;
		for (int i = 0; i < n; i++) {
			double q = p[i] > P[HARD_MISS_MAX] ? P[HARD_MISS_MAX] : p[i];
			// HARD takes less damage under 32%
			double dmg = poor * (v < 32 ? .6 : 1.0);
			v += (1 - q) * gain + q * dmg;
			var += q * (1 - q) * (gain - dmg) * (gain - dmg);
			if (v > 100) { v = 100; var = 0; }
			if (v - P[HARD_Z] * sqrt(var) < 2) return 0;
		}
		return 1;
	}
	// the gauge as a spread of runs (mean v, variance var), kept inside 2..100 by the moments of a clipped
	// normal near the edges; clears when at least CLEAR_P of the runs end at or over TARGET
	// (CLEAR_SD: more spread for good / bad days)
	double v = 20, var = 0;
	for (int i = 0; i < n; i++) {
		double q = p[i];
		v += (1 - q) * gain + q * poor;
		var += q * (1 - q) * (gain - poor) * (gain - poor);
		double hi = 100 - v, lo = v - 2;
		if (hi < 0 || hi * hi < 16 * var) clip_hi(&v, &var, 100);
		if (lo < 0 || lo * lo < 16 * var) clip_lo(&v, &var, 2);
	}
	double sd = sqrt(var + P[CLEAR_SD] * P[CLEAR_SD]);
	*margin = (v - P[TARGET]) / sd - clear_z;
	return 0.5 * erfc((P[TARGET] - v) / (sd * 1.4142135623730951)) >= P[CLEAR_P];
}

// SPEED: the search halves lo .. hi 22 times, and asking clears() at every step is what the calc used to
// spend most of its time on. EASY and GROOVE start to clear at one point (more skill means a fuller gauge,
// but for tiny bumps where the gauge starts to touch an edge), so that is looked up first (clear_point)
// and only the steps closer to it than BUMP are asked, the last ones always. The search ends on the same
// number.
#define BUMP 3e-5
// EASY, GROOVE: the skill whose margin is 0, looked for from x on (secant method); -100: not found
static double clear_point(int n, const double* ld, double* p, int g, double gain, double poor, double x)
{
	double f, x0 = 0, f0 = 0, a = -50, b = 50;
	for (int it = 0; it < 16; it++) {
		clears(n, ld, p, g, x, gain, poor, &f);
		if (f < 0) a = x; else b = x;
		double slope = it ? (f - f0) / (x - x0) : 0, step = -f / slope;
		if (slope > 1 && fabs(step) < 1e-5) return x + step;
		x0 = x; f0 = f;
		// (hardly any slope: the gauge is empty or full all the way)
		x += slope > 1 && fabs(step) < 1 ? step : f < 0 ? .4 : -.4;
		if (x <= a || x >= b) x = .5 * (a + b);
	}
	return -100;
}

// guess: about where the answer is
static double search(int n, const double* ld, double* p, int g, double gain, double poor, double guess)
{
	double lo = log(0.05), hi = log(20000.0), f;
	double x = g < 2 ? clear_point(n, ld, p, g, gain, poor, guess) : -100;
	int known = x > lo + 1 && x < hi - 1;
	for (int it = 0; it < 22; it++) {
		double mid = .5 * (lo + hi);
		int ok = known && fabs(mid - x) > BUMP ? mid > x : clears(n, ld, p, g, mid, gain, poor, &f);
		if (ok) hi = mid; else lo = mid;
	}
	return .5 * (lo + hi);
}

static void gauge_changes(int g, double total, double notes, double* gain, double* poor)
{
	if (g < 2) {
		// a TOTAL over TOTAL_CAP per note only counts TOTAL_KEEP of the excess
		double r = total / notes;
		if (P[TOTAL_CAP] > 0 && r > P[TOTAL_CAP]) r = P[TOTAL_CAP] + P[TOTAL_KEEP] * (r - P[TOTAL_CAP]);
		*gain = GAIN[g] * r;
		*poor = POOR[g] + P[EPOOR_SHARE] * EPOOR[g];
	} else {
		*gain = GAIN[2];
		*poor = (POOR[2] + P[EPOOR_SHARE] * EPOOR[2]) * lr2_damage_scale(total, notes);
	}
}
static double default_total(double total, double notes)
{
	return total > 0 ? total : 160 + (notes + fmin(fmax(notes - 400, 0), 200)) * .16;
}

// gauges: bit g set for each gauge wanted (the lab leaves out the ones it has nothing to compare with)
static void calc_gauges(int n, const double* t, const int* col, double total, int gauges, double* out)
{
	double* ld = malloc(sizeof(double) * n);
	double* p = malloc(sizeof(double) * n);
	note_diff(n, t, col, ld, NULL, NULL);
	for (int k = 0; k < n; k++) ld[k] = log(ld[k]);
	total = default_total(total, n);
	double guess = .8;
	for (int k = 0; k < n; k++) guess += ld[k] / n;
	for (int g = 0; g < 3; g++) {
		double gain, poor;
		if (!((gauges >> g) & 1)) { out[g] = 0; continue; }
		gauge_changes(g, total, n, &gain, &poor);
		out[g] = search(n, ld, p, g, gain, poor, guess);
		guess = out[g] + .2;
	}
	free(ld); free(p);
}

// out[0..2]: the (ln) skill EASY, GROOVE and HARD need
void dp_calc(int n, const double* t, const int* col, double total, double* out)
{
	calc_gauges(n, t, col, total, 7, out);
}

// The debug view: every note's difficulty in 4 parts (both hands' density, the hand's own, its fingering,
// jacks: parts[4 * k ..]), the finger it is played with (fing: 0 thumb .. 4 pinky, -1 palmed), its miss
// chance for a player who just clears each gauge (miss[3 * k + g]) and that player's expected gauge after
// it (gauge[3 * k + g]); out as dp_calc.
void dp_debug(int n, const double* t, const int* col, double total, double* out, double* parts, int* fing, double* miss, double* gauge)
{
	double* ld = malloc(sizeof(double) * n);
	note_diff(n, t, col, ld, parts, fing);
	// the short chart rule is on the whole note: its parts keep their shares
	for (int k = 0; k < n; k++) {
		double* o = parts + 4 * (size_t)k;
		double f = ld[k] / fmax(o[0] + o[1] + o[2] + o[3], 1e-9);
		for (int q = 0; q < 4; q++) o[q] *= f;
		ld[k] = log(ld[k]);
	}
	double* p = malloc(sizeof(double) * n);
	total = default_total(total, n);
	for (int g = 0; g < 3; g++) {
		double gain, poor, v = g == 2 ? 100 : 20;
		gauge_changes(g, total, n, &gain, &poor);
		out[g] = search(n, ld, p, g, gain, poor, g ? out[g - 1] + .2 : 3);
		for (int k = 0; k < n; k++) {
			double q = 1.0 / (1.0 + exp(-P[MISS_K] * (ld[k] - out[g])));
			if (g == 2 && q > P[HARD_MISS_MAX]) q = P[HARD_MISS_MAX];
			v += (1 - q) * gain + q * poor * (g == 2 && v < 32 ? .6 : 1.0);
			v = v > 100 ? 100 : v < 2 ? 2 : v;
			miss[3 * (size_t)k + g] = q; gauge[3 * (size_t)k + g] = v;
		}
	}
	free(ld); free(p);
}

void dp_calc_all(int m, const int* off, const double* t, const int* col, const double* totals, const int* gauges, double* out)
{
	#pragma omp parallel for schedule(dynamic)
	for (int i = 0; i < m; i++)
		calc_gauges(off[i + 1] - off[i], t + off[i], col + off[i], totals[i], gauges ? gauges[i] : 7, out + 3 * i);
}

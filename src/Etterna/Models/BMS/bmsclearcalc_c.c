// The site's clear calc (clearcalc.c, a copy of leaderboard/site/tools/clearcalc.c kept by
// tools/gen_calc.py) built into the game, its functions renamed so they can't clash with
// anything else linked in.
#define param_count bmscc_param_count
#define param_name bmscc_param_name
#define set_params bmscc_set_params
#define calc bmscc_calc
#define labels bmscc_labels
#define calc_all bmscc_calc_all
// MSVC has no __builtin_popcount (clearcalc.c uses it for the row masks)
#ifdef _MSC_VER
static int
bmscc_popcount(unsigned int v)
{
	int n = 0;
	for (; v; v &= v - 1)
		n++;
	return n;
}
#define __builtin_popcount bmscc_popcount
#endif
#include "clearcalc.c"

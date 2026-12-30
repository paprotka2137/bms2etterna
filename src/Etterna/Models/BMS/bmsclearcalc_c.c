// The site's clear calc (clearcalc.c, a copy of leaderboard/site/tools/clearcalc.c kept by
// tools/gen_calc.py) built into the game, its functions renamed so they can't clash with
// anything else linked in.
#define param_count bmscc_param_count
#define param_name bmscc_param_name
#define set_params bmscc_set_params
#define calc bmscc_calc
#define labels bmscc_labels
#define calc_labels bmscc_calc_labels
#define calc_all bmscc_calc_all
#include "msvc_popcount.h"
#include "clearcalc.c"

// The O2Jam level calc (o2jamcalc.c, a copy of tools/o2jamcalc/o2calc.c) built into the game, its
// functions renamed so they can't clash with the BMS clear calc (bmsclearcalc_c.c) or anything else.
#define param_count o2jc_param_count
#define param_name o2jc_param_name
#define set_params o2jc_set_params
#define labels o2jc_labels
#define o2calc o2jc_calc
#define o2calc_all o2jc_calc_all
#define o2notes o2jc_notes
#define o2shape o2jc_shape
#define o2shape_all o2jc_shape_all
#define shape_n o2jc_shape_n
#include "msvc_popcount.h"
#include "o2jamcalc.c"

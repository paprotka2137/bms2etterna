#pragma once
// MSVC has no __builtin_popcount, which the built-in calcs (clearcalc.c,
// o2jamcalc.c) use for their row masks. Included by the C wrappers
// (bmsclearcalc_c.c, o2jamcalc_c.c) before the calc they build in; static,
// so each of them keeps its own copy.
#ifdef _MSC_VER
static int
bms_msvc_popcount(unsigned int v)
{
	int n = 0;
	for (; v; v &= v - 1)
		n++;
	return n;
}
#define __builtin_popcount bms_msvc_popcount
#endif

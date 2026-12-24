#pragma once
// res extensa: the DP clear calc (tools/dpcalc, dpcalc.c here): the BMS clear calc's note model made
// for DP 14K (kb7-double14: a scratch lane and 7 keys per side, one hand each), fitted on the DP
// tables (δ, DP insane ★). Run on every DP chart while songs load like the 7k calc; the numbers go
// in the same song cache field (steps.BMSCLEAR, "D<version>;e,g,h"). The themes read them with
// Steps:GetDPClearSkills(rate) and put them on the δ / ★ scales (Scripts/DPClearCalc.lua).

#include <string>
#include <vector>

struct NoteInfo;
struct BMSClearResult;
class Steps;

// everything the DP calc saw in a chart, for the song select's debug view (F5): per note its time, column,
// difficulty in 4 parts (both hands' density, the hand's own, its fingering, jacks), the finger the calc
// plays it with (0 thumb .. 4 pinky, -1 palmed), and per gauge (EASY, GROOVE, HARD) the miss chance and
// expected gauge of a player who just clears it
struct DPClearDebug
{
	bool ok = false;
	double skill[3] = { 0, 0, 0 };
	double total = 0;
	std::vector<double> t, parts, miss, gauge;
	std::vector<int> col, finger;
};

namespace DPClearCalc {
auto Version() -> int;
auto IsDPSteps(const Steps* steps) -> bool;
// rows: serialized notes (bit c set: a note in column c, 16 columns); total: the chart's TOTAL
// (<= 0 for the LR2 default). result.dp is set, version 0 when it has too few notes to rate.
auto Compute(const std::vector<NoteInfo>& rows, float total, float rate = 1.F) -> BMSClearResult;
auto Debug(const std::vector<NoteInfo>& rows, float total, float rate) -> DPClearDebug;
} // namespace DPClearCalc

#pragma once
// The BMS clear calc (Themes/_fallback/Scripts/BMSClearCalc.lua), in C, run on every 7k chart
// while songs load, the way Etterna works out MSD. The numbers are kept in the song cache
// (steps.BMSCLEAR) with the calc version that made them; a cache from another version is
// worked out again from the cached notes the next time the game starts, without reloading
// the song files. The themes read them with Steps:GetBMSClearCache().

#include <string>
#include <vector>

#include <cstdint>

struct NoteInfo;

struct BMSClearResult
{
	int version = 0;	// calc version that made these numbers, 0: none
	bool rated = false; // false: too few notes to rate
	float skill[3] = { 0.F, 0.F, 0.F }; // (ln) skill EASY, GROOVE, HARD need
	// per pattern label (the Lua's LABELS order): the sum of exp(2 * ln
	// difficulty) of the notes with that label, for the main skillsets
	float labelW[7] = { 0.F, 0.F, 0.F, 0.F, 0.F, 0.F, 0.F };
	// res extensa: the O2Jam level calc (O2JamCalc.h) at rate 1, worked out
	// when the song file is read and kept in the same cache entry, so the
	// song wheel never has to load notes for it. o2Version 0: none.
	int o2Version = 0;
	float o2Level = -1.F; // -1: too few notes
	// res extensa: numbers of the DP calc (DPClearCalc.h) on a DP 14K chart, version is then the
	// DP calc's; kept as "D<version>;e,g,h" (no label weights, no O2Jam level)
	bool dp = false;
	// res extensa: the chart's row in the song cache's steps table, -1: not read from the cache
	int64_t cacheRow = -1;
};

namespace BMSClearCalc {
auto Version() -> int;
// rows: serialized notes (bit c set: a tap or long note head in column c);
// total: the chart's TOTAL (<= 0 for the LR2 default); rate: music rate (the
// note times are divided by it, like the Lua's readNotes)
auto Compute(const std::vector<NoteInfo>& rows, float total, float rate = 1.F)
  -> BMSClearResult;
auto ToString(const BMSClearResult& r) -> std::string;
auto FromString(const std::string& s) -> BMSClearResult;
} // namespace BMSClearCalc

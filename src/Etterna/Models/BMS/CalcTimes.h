#pragma once
#include <cmath>
#include <vector>

/** The BMS, DP and O2Jam calcs count notes per second of the chart, in arrays
 * as long as the chart. A broken chart can have notes at times such an array
 * can't have (a BPM of 0.0001, a stop of a million seconds, negative BPMs).
 * True if the times, in seconds, are ones the calcs can work with. */
inline auto
CalcTimesUsable(const std::vector<double>& t) -> bool
{
	const auto longest = 24.0 * 60 * 60;
	if (t.empty() || !std::isfinite(t.front()) || !std::isfinite(t.back()) ||
		t.back() - t.front() > longest)
		return false;
	for (const auto x : t)
		if (!(x >= t.front() && x <= t.back()))
			return false;
	return true;
}

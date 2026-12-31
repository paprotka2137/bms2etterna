#ifndef O2JAM_JUDGE_H
#define O2JAM_JUDGE_H

#include "Etterna/Models/Misc/TimingData.h"

#include <algorithm>
#include <cmath>

/** @brief O2Jam's judging, as the DMJam client (OTwo.exe with O2Hook2.dll)
 * does it.
 *
 * O2Jam judges in distance on the chart, in 1/192 of a measure (1/48 beat):
 * COOL within 6, GOOD within 18, BAD within 25, and only 24 for letting go of
 * a long note. The distance runs through the bpm changes between the key and
 * the note, it is not the time at the note's own bpm. */
namespace O2JamJudge {
constexpr float COOL = 6.F;
constexpr float GOOD = 18.F;
constexpr float BAD = 25.F;
constexpr float BAD_RELEASE = 24.F;
// a very slow section would make the windows huge
constexpr float MIN_BPM = 30.F;

// the gauge: from 100 to 0, a play is failed at 0 and stays failed
constexpr float GAUGE_START = 100.F;
constexpr float GAUGE_COOL = .1F;
constexpr float GAUGE_GOOD = 0.F;
constexpr float GAUGE_BAD = -.5F;
constexpr float GAUGE_MISS = -3.F;
// every so many COOLs in a row give a pill
constexpr int PILL_COOLS = 15;
constexpr int MAX_PILLS = 5;

/** The rules a score was judged on, saved with it (HighScore's O2JamRules).
 * 0 or nothing: 0.3.0 and before, windows by the bpm at the note. 2: the
 * DMJam client's rules in this file. */
constexpr int RULES_VERSION = 2;

enum class Judged
{
	None,
	Cool,
	Good,
	Bad,
	Miss
};

/** COOL, GOOD or BAD by the distance from a note, None outside bad. */
inline auto
JudgeUnits(float units, float bad) -> Judged
{
	units = std::fabs(units);
	return units <= COOL   ? Judged::Cool
		   : units <= GOOD ? Judged::Good
		   : units <= bad  ? Judged::Bad
						   : Judged::None;
}

/** Pills: every 15 COOLs in a row give one, 5 at most. A BAD uses a pill up
 * and counts as a COOL instead (it does not add to the streak). Anything but
 * a COOL starts the streak over. */
inline auto
PillStep(Judged j, int& pills, int& streak) -> Judged
{
	if (j == Judged::Bad && pills > 0) {
		--pills;
		streak = 0;
		return Judged::Cool;
	}
	if (j == Judged::Cool) {
		if (++streak >= PILL_COOLS) {
			streak = 0;
			pills = std::min(pills + 1, MAX_PILLS);
		}
	} else if (j != Judged::None) {
		streak = 0;
	}
	return j;
}

/** The gauge after a judgment. */
inline auto
GaugeStep(float gauge, Judged j) -> float
{
	if (gauge <= 0.F || j == Judged::None)
		return gauge;
	const auto change = j == Judged::Cool	? GAUGE_COOL
						: j == Judged::Good ? GAUGE_GOOD
						: j == Judged::Bad	? GAUGE_BAD
											: GAUGE_MISS;
	return std::clamp(gauge + change, 0.F, GAUGE_START);
}

/** Song seconds of one unit at a bpm. */
inline auto
UnitSeconds(float bpm) -> float
{
	return 1.25F / std::max(std::fabs(bpm), MIN_BPM);
}

/** Units from a note to a time, positive when the time is late. The note is
 * in bpm segment seg of count; timeAt(i) and bpmAt(i) are the start and the
 * bpm of a segment. Stops count at the bpm around them, warps take no time
 * and so no distance. Gives up far outside every window. */
template<typename TimeAt, typename BpmAt>
auto
DistanceOver(int count,
			 int seg,
			 float noteSeconds,
			 float seconds,
			 TimeAt timeAt,
			 BpmAt bpmAt) -> float
{
	constexpr float FAR_AWAY = 1000.F;
	auto units = 0.F;
	auto at = noteSeconds;
	if (seconds >= noteSeconds) {
		for (auto i = seg; at < seconds && units < FAR_AWAY; ++i) {
			const auto to =
			  i + 1 < count ? std::min(seconds, timeAt(i + 1)) : seconds;
			if (to > at) {
				units += (to - at) / UnitSeconds(bpmAt(i));
				at = to;
			}
		}
		return units;
	}
	for (auto i = seg; at > seconds && units < FAR_AWAY; --i) {
		const auto to = i > 0 ? std::max(seconds, timeAt(i)) : seconds;
		if (to < at) {
			units += (at - to) / UnitSeconds(bpmAt(i));
			at = to;
		}
	}
	return -units;
}

/** The time a note is late by some units, the other way round. */
template<typename TimeAt, typename BpmAt>
auto
LateAtOver(int count,
		   int seg,
		   float noteSeconds,
		   float units,
		   TimeAt timeAt,
		   BpmAt bpmAt) -> float
{
	auto at = noteSeconds;
	for (auto i = seg; i + 1 < count; ++i) {
		const auto len = std::max(timeAt(i + 1) - at, 0.F);
		const auto here = len / UnitSeconds(bpmAt(i));
		if (here >= units) {
			return at + units * UnitSeconds(bpmAt(i));
		}
		units -= here;
		at += len;
	}
	return at + units * UnitSeconds(bpmAt(std::max(count - 1, seg)));
}

/** Units from the note at a row to a time in song seconds. */
inline auto
Distance(const TimingData& td, int row, float seconds) -> float
{
	const auto& segs = td.GetTimingSegments(SEGMENT_BPM);
	return DistanceOver(
	  static_cast<int>(segs.size()),
	  std::max(td.GetSegmentIndexAtRow(SEGMENT_BPM, row), 0),
	  td.GetTimeFromRowFast(row),
	  seconds,
	  [&](int i) { return td.GetTimeFromRowFast(segs[i]->GetRow()); },
	  [&](int i) { return static_cast<BPMSegment*>(segs[i])->GetBPM(); });
}

/** Song seconds at which the note at a row is late by some units. */
inline auto
LateAt(const TimingData& td, int row, float units) -> float
{
	const auto& segs = td.GetTimingSegments(SEGMENT_BPM);
	return LateAtOver(
	  static_cast<int>(segs.size()),
	  std::max(td.GetSegmentIndexAtRow(SEGMENT_BPM, row), 0),
	  td.GetTimeFromRowFast(row),
	  units,
	  [&](int i) { return td.GetTimeFromRowFast(segs[i]->GetRow()); },
	  [&](int i) { return static_cast<BPMSegment*>(segs[i])->GetBPM(); });
}

/** Which of two notes of a lane a press takes: the one it is closer to. late
 * is how far the last note before the press is behind it, early how far the
 * next one is ahead. */
inline auto
TakesNext(float late, float early) -> bool
{
	return late > early;
}
} // namespace O2JamJudge

#endif

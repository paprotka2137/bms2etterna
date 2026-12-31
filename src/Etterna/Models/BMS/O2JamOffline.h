#ifndef O2JAM_OFFLINE_H
#define O2JAM_OFFLINE_H

#include "Etterna/Models/BMS/O2JamJudge.h"

#include <algorithm>
#include <cmath>
#include <vector>

/** @brief Judges an O2Jam play again from its recorded keys, without playing
 * it. Player.cpp's rules, but in exact time order: a note is missed at the
 * moment its BAD window ends. In a song the game looks for misses once per
 * frame, so there a miss and a BAD close to each other can swap places (and
 * with them the COOL streak and a pill); here they can't. */
namespace O2JamJudge {
/** The bpm segments of a chart, times in chart seconds. */
struct Timeline
{
	std::vector<int> rows;
	std::vector<float> times;
	std::vector<float> bpms;

	[[nodiscard]] auto SegmentAt(int row) const -> int
	{
		const auto it = std::upper_bound(rows.begin(), rows.end(), row);
		return std::max(static_cast<int>(it - rows.begin()) - 1, 0);
	}
};

struct OfflineNote
{
	int row = 0;
	int length = 0; // rows of a long note, 0 for a tap
	float time = 0.F;
	float tailTime = 0.F;
};

struct OfflineKey
{
	int lane = 0;
	bool press = false;
	float time = 0.F;
};

/** One judgment: a tap, a long note's head or its tail. */
struct OfflineEvent
{
	float time = 0.F; // when it was judged
	int lane = 0;
	int row = 0; // of the note, or of the tail
	bool tail = false;
	bool head = false; // of a long note
	Judged judged = Judged::None; // after the pills
	float late = 0.F;			  // chart seconds, 0 for a miss
	float gauge = 0.F;			  // after it
};

class OfflineJudge
{
  public:
	/** oldRules: the ones of 0.3.0 and before. Lanes sorted by row. */
	OfflineJudge(const Timeline& timeline,
				 const std::vector<std::vector<OfflineNote>>& lanes,
				 float rate,
				 bool oldRules)
	  : tl(timeline)
	  , lanes(lanes)
	  , rate(rate)
	  , old(oldRules)
	  , next(lanes.size(), 0)
	  , held(lanes.size())
	{
	}

	/** Keys sorted by time, in the chart's seconds. */
	auto Run(const std::vector<OfflineKey>& keys) -> std::vector<OfflineEvent>
	{
		// every head by the time it is missed
		for (auto l = 0; l < static_cast<int>(lanes.size()); ++l) {
			std::vector<Head> v;
			v.reserve(lanes[l].size());
			for (const auto& n : lanes[l]) {
				Head h;
				h.note = &n;
				h.seg = tl.SegmentAt(n.row);
				h.lapse = LateBy(n.time, h.seg);
				v.push_back(h);
			}
			heads.push_back(std::move(v));
		}
		for (const auto& k : keys) {
			Lapses(k.time);
			if (k.lane < 0 || k.lane >= static_cast<int>(lanes.size()))
				continue;
			if (k.press)
				Press(k);
			else
				Release(k);
		}
		Lapses(1e9F);
		return std::move(out);
	}

  private:
	struct Head
	{
		const OfflineNote* note = nullptr;
		int seg = 0;
		float lapse = 0.F;
		bool judged = false;
	};
	struct Held
	{
		const OfflineNote* note = nullptr;
		int seg = 0;
		float lapse = 0.F;
	};

	const Timeline& tl;
	const std::vector<std::vector<OfflineNote>>& lanes;
	float rate;
	bool old;
	std::vector<size_t> next; // first head of a lane not judged yet
	std::vector<std::vector<Held>> held;
	std::vector<std::vector<Head>> heads;
	std::vector<OfflineEvent> out;
	int pills = 0;
	int streak = 0;
	float gauge = GAUGE_START;

	[[nodiscard]] auto Units(float noteTime, int seg, float at) const -> float
	{
		if (old)
			return (at - noteTime) / UnitSeconds(tl.bpms[seg]);
		return DistanceOver(
		  static_cast<int>(tl.rows.size()),
		  seg,
		  noteTime,
		  at,
		  [&](int i) { return tl.times[i]; },
		  [&](int i) { return tl.bpms[i]; });
	}
	[[nodiscard]] auto LateBy(float noteTime, int seg) const -> float
	{
		if (old)
			return noteTime + BAD * UnitSeconds(tl.bpms[seg]);
		return LateAtOver(
		  static_cast<int>(tl.rows.size()),
		  seg,
		  noteTime,
		  BAD,
		  [&](int i) { return tl.times[i]; },
		  [&](int i) { return tl.bpms[i]; });
	}

	auto Add(float time, int lane, int row, bool tail, bool head, Judged j,
			 float late) -> Judged
	{
		j = PillStep(j, pills, streak);
		gauge = GaugeStep(gauge, j);
		out.push_back({ time, lane, row, tail, head, j, late, gauge });
		return j;
	}
	void MissTail(float time, int lane, const OfflineNote& n)
	{
		Add(time, lane, n.row + n.length, true, false, Judged::Miss, 0.F);
	}

	// everything whose BAD window ends before a time, in the order it ends
	void Lapses(float until)
	{
		for (;;) {
			auto best = until;
			auto lane = -1;
			auto tail = -1;
			auto row = 0;
			for (auto l = 0; l < static_cast<int>(lanes.size()); ++l) {
				for (auto i = 0; i < static_cast<int>(held[l].size()); ++i) {
					const auto& h = held[l][i];
					const auto r = h.note->row + h.note->length;
					if (h.lapse < best ||
						(h.lapse == best && lane >= 0 && r < row)) {
						best = h.lapse;
						lane = l;
						tail = i;
						row = r;
					}
				}
				auto& n = next[l];
				while (n < heads[l].size() && heads[l][n].judged)
					++n;
				if (n < heads[l].size()) {
					const auto& h = heads[l][n];
					if (h.lapse < best ||
						(h.lapse == best && lane >= 0 && h.note->row < row)) {
						best = h.lapse;
						lane = l;
						tail = -1;
						row = h.note->row;
					}
				}
			}
			if (lane < 0)
				return;
			if (tail >= 0) {
				const auto h = held[lane][tail];
				held[lane].erase(held[lane].begin() + tail);
				MissTail(best, lane, *h.note);
				continue;
			}
			auto& h = heads[lane][next[lane]];
			h.judged = true;
			Add(best, lane, row, false, h.note->length > 0, Judged::Miss, 0.F);
			if (h.note->length > 0)
				MissTail(best, lane, *h.note);
		}
	}

	void Release(const OfflineKey& k)
	{
		auto& hs = held[k.lane];
		if (hs.empty())
			return;
		const auto h = hs.back();
		hs.pop_back();
		auto j = JudgeUnits(Units(h.note->tailTime, h.seg, k.time),
							old ? BAD : BAD_RELEASE);
		if (j == Judged::None)
			j = Judged::Miss;
		Add(k.time, k.lane, h.note->row + h.note->length, true, false, j,
			k.time - h.note->tailTime);
	}

	void Press(const OfflineKey& k)
	{
		auto& hs = heads[k.lane];
		Head* pick = nullptr;
		auto late = 0.F;
		for (auto i = next[k.lane]; i < hs.size(); ++i) {
			auto& h = hs[i];
			if (h.judged)
				continue;
			const auto units = Units(h.note->time, h.seg, k.time);
			if (units > BAD)
				continue;
			if (old) {
				// the first note that is not missed yet
				if (-units <= BAD)
					pick = &h;
				break;
			}
			if (units > 0.F) {
				pick = &h;
				late = units;
				continue;
			}
			// the next note
			if (pick != nullptr && !TakesNext(late, -units))
				break;
			pick = -units <= BAD ? &h : nullptr;
			break;
		}
		if (pick == nullptr)
			return;
		const auto& n = *pick->note;
		if (old && n.length == 0 && InsideHold(k, *pick) &&
			std::fabs(n.time - k.time) / rate > OLD_TAP_IN_HOLD)
			return;
		const auto raw =
		  JudgeUnits(Units(n.time, pick->seg, k.time), BAD);
		if (raw == Judged::None)
			return;
		pick->judged = true;
		const auto j = Add(
		  k.time, k.lane, n.row, false, n.length > 0, raw, k.time - n.time);
		if (n.length == 0)
			return;
		// a BAD head loses the long note; on the old rules not when a pill
		// saved it
		if ((old ? j : raw) == Judged::Bad) {
			MissTail(k.time, k.lane, n);
			return;
		}
		Held h;
		h.note = &n;
		h.seg = tl.SegmentAt(n.row + n.length);
		h.lapse = LateBy(n.tailTime, h.seg);
		held[k.lane].push_back(h);
	}

	// old rules: the last long note begun before the press is not over yet
	[[nodiscard]] auto InsideHold(const OfflineKey& k, const Head& pick) const
	  -> bool
	{
		const auto& hs = heads[k.lane];
		for (auto i = &pick - hs.data() - 1; i >= 0; --i) {
			const auto& n = *hs[i].note;
			if (n.length > 0)
				return n.time <= k.time && n.tailTime > k.time;
		}
		return false;
	}
	static constexpr float OLD_TAP_IN_HOLD = .135F;
};
} // namespace O2JamJudge

#endif

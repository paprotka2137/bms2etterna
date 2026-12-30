#include "Etterna/Globals/global.h"
#include "O2JamCalc.h"
#include "O2JamCalcModel.h"
#include "CalcTimes.h"
#include "Etterna/Models/NoteData/NoteData.h"
#include "Etterna/Models/Misc/TimingData.h"
#include "Etterna/Models/Misc/NoteTypes.h"

#include <algorithm>
#include <cmath>
#include <mutex>
#include <string>
#include <tuple>
#include <vector>

extern "C" {
int o2jc_param_count(void);
void o2jc_set_params(const double* p, int n);
void o2jc_calc(int n, const double* t, const int* col, const int* kind,
			   const double* hs, const double* ho, const double* dur, double* out);
}

namespace {
std::once_flag paramsSet;
bool paramsOk = false;
void
SetParams()
{
	std::call_once(paramsSet, [] {
		paramsOk = o2jc_param_count() == O2J_CALC_NPARAM;
		if (paramsOk)
			o2jc_set_params(O2J_CALC_PARAMS, O2J_CALC_NPARAM);
	});
}

// ln skill -> level (tools/o2jamcalc/o2rate.py to_level)
double
ToLevel(double v)
{
	const auto n = O2J_MAP_N;
	double y;
	if (v < O2J_MAP[0][0])
		y = O2J_MAP[0][1] + (v - O2J_MAP[0][0]) * (O2J_MAP[1][1] - O2J_MAP[0][1]) /
							  (O2J_MAP[1][0] - O2J_MAP[0][0]);
	else if (v > O2J_MAP[n - 1][0])
		y = O2J_MAP[n - 1][1] + (v - O2J_MAP[n - 1][0]) *
								  (O2J_MAP[n - 1][1] - O2J_MAP[n - 2][1]) /
								  (O2J_MAP[n - 1][0] - O2J_MAP[n - 2][0]);
	else {
		auto i = 1;
		while (i < n - 1 && O2J_MAP[i][0] < v)
			i++;
		const auto x0 = O2J_MAP[i - 1][0], x1 = O2J_MAP[i][0];
		const auto f = x1 > x0 ? (v - x0) / (x1 - x0) : 0.0;
		y = O2J_MAP[i - 1][1] + f * (O2J_MAP[i][1] - O2J_MAP[i - 1][1]);
	}
	return std::exp(y);
}
} // namespace

auto
O2JamCalc::Version() -> int
{
	return O2J_CALC_VERSION;
}

auto
O2JamCalc::Level(const NoteData& nd, const TimingData* td, float rate) -> float
{
	SetParams();
	if (!paramsOk || td == nullptr || nd.GetNumTracks() < 7)
		return -1.F;
	if (rate <= 0.F)
		rate = 1.F;
	// the events like tools/o2jamcalc/o2rate.py: taps (kind 0), long note heads (2) and
	// releases (1), by time, releases first at the same time, then by column
	struct Ev
	{
		double t;
		int col, kind;
		double start, end; // a long note's head and release times
	};
	std::vector<Ev> ev;
	for (auto c = 0; c < 7; c++) {
		FOREACH_NONEMPTY_ROW_IN_TRACK(nd, c, row)
		{
			const auto& tn = nd.GetTapNote(c, row);
			if (tn.type != TapNoteType_Tap && tn.type != TapNoteType_HoldHead &&
				tn.type != TapNoteType_Lift)
				continue;
			const double t = td->GetTimeFromRowFastNoOffset(row) / rate;
			if (tn.type == TapNoteType_HoldHead && tn.iDuration > 0) {
				const double e =
				  td->GetTimeFromRowFastNoOffset(row + tn.iDuration) / rate;
				ev.push_back({ t, c, 2, t, e });
				ev.push_back({ e, c, 1, t, e });
			} else
				ev.push_back({ t, c, 0, t, -1 });
		}
	}
	if (ev.size() < 20)
		return -1.F;
	// (also: times that aren't numbers can't be sorted)
	for (const auto& e : ev)
		if (!std::isfinite(e.t) || !std::isfinite(e.end))
			return -1.F;
	std::sort(ev.begin(), ev.end(), [](const Ev& a, const Ev& b) {
		return std::make_tuple(a.t, a.kind != 1, a.col) <
			   std::make_tuple(b.t, b.kind != 1, b.col);
	});
	const auto n = ev.size();
	std::vector<double> t(n), hs(n), ho(n), dur(n);
	std::vector<int> col(n), kind(n);
	// the last long note seen in each column (its head and release)
	double hStart[7], hEnd[7];
	for (auto c = 0; c < 7; c++)
		hStart[c] = hEnd[c] = -1e9;
	for (size_t k = 0; k < n; k++) {
		const auto& e = ev[k];
		if (e.kind == 2) {
			hStart[e.col] = e.start;
			hEnd[e.col] = e.end;
		}
		double same = 0, other = 0, all = 0;
		for (auto c2 = 0; c2 < 7; c2++) {
			if (c2 == e.col || !(hStart[c2] < e.t - 1e-4 && hEnd[c2] > e.t + 1e-4))
				continue;
			all += 1;
			if (e.col == 3)
				continue;
			if (c2 == 3)
				same += .5;
			else if ((c2 < 3) == (e.col < 3))
				same += 1;
		}
		if (e.col == 3)
			same = other = all * .5;
		else
			other = all - same;
		t[k] = e.t;
		col[k] = e.col;
		kind[k] = e.kind;
		hs[k] = same;
		ho[k] = other;
		dur[k] = e.kind == 0 ? 0.0 : e.end - e.start; // a long note's length
	}
	if (!CalcTimesUsable(t))
		return -1.F;
	double out[3];
	o2jc_calc(static_cast<int>(n), t.data(), col.data(), kind.data(), hs.data(),
			  ho.data(), dur.data(), out);
	if (!std::isfinite(out[0]))
		return -1.F;
	return static_cast<float>(ToLevel(out[0]));
}

auto
O2JamCalc::NoteText(const NoteData& nd, const TimingData* td) -> std::string
{
	if (td == nullptr || nd.GetNumTracks() < 7)
		return "";
	// time, column, long note end (-1: a tap)
	std::vector<std::tuple<long long, int, long long>> notes;
	const auto at = [&](int row) {
		return std::llround(
		  static_cast<double>(td->GetTimeFromRowFastNoOffset(row)) * 1e5);
	};
	for (auto c = 0; c < 7; c++) {
		FOREACH_NONEMPTY_ROW_IN_TRACK(nd, c, row)
		{
			const auto& tn = nd.GetTapNote(c, row);
			if (tn.type != TapNoteType_Tap && tn.type != TapNoteType_HoldHead &&
				tn.type != TapNoteType_Lift)
				continue;
			const auto t = at(row);
			if (t < 0)
				return "";
			const auto isLN = tn.type == TapNoteType_HoldHead && tn.iDuration > 0;
			notes.emplace_back(
			  t, c, isLN ? std::max(t + 1, at(row + tn.iDuration)) : -1LL);
		}
	}
	if (notes.size() < 20)
		return "";
	std::sort(notes.begin(), notes.end());
	std::string out;
	out.reserve(notes.size() * 16);
	for (const auto& [t, c, end] : notes) {
		out += std::to_string(t) + " " + std::to_string(c);
		if (end >= 0)
			out += " " + std::to_string(end);
		out += "\n";
	}
	return out;
}

#include "Etterna/Globals/global.h"
#include "DPClearCalc.h"
#include "BMSClearCalc.h"
#include "DPCalcModel.h"
#include "CalcTimes.h"
#include "Etterna/Models/NoteData/NoteDataStructures.h"
#include "Etterna/Models/StepsAndStyles/Steps.h"

#include <cmath>
#include <mutex>

extern "C" {
int dp_param_count(void);
void dp_set_params(const double* p, int n);
void dp_calc(int n, const double* t, const int* col, double total, double* out);
void dp_debug(int n, const double* t, const int* col, double total, double* out, double* parts, int* fing, double* miss, double* gauge);
}

namespace {
std::once_flag paramsSet;
bool paramsOk = false;
void
SetParams()
{
	std::call_once(paramsSet, [] {
		// the header and dpcalc.c come from the same gen_dp.py run
		paramsOk = dp_param_count() == DP_CALC_NPARAM;
		if (paramsOk)
			dp_set_params(DP_CALC_PARAMS, DP_CALC_NPARAM);
	});
}
// the chart's notes at a rate: times and columns, in the serialized rows' order
void
ReadNotes(const std::vector<NoteInfo>& rows, float rate, std::vector<double>& t, std::vector<int>& col)
{
	t.reserve(rows.size() * 2);
	col.reserve(rows.size() * 2);
	for (const auto& row : rows) {
		for (auto c = 0; c < 16; c++) {
			if ((row.notes & (1u << c)) != 0u) {
				t.push_back(row.rowTime / rate);
				col.push_back(c);
			}
		}
	}
}
} // namespace

auto
DPClearCalc::Version() -> int
{
	return DP_CALC_VERSION;
}

auto
DPClearCalc::IsDPSteps(const Steps* steps) -> bool
{
	return steps != nullptr && steps->m_StepsType == StepsType_kb7_double14;
}

auto
DPClearCalc::Compute(const std::vector<NoteInfo>& rows, float total, float rate)
  -> BMSClearResult
{
	BMSClearResult r;
	r.dp = true;
	SetParams();
	if (!paramsOk)
		return r; // version 0: not worked out
	r.version = DP_CALC_VERSION;
	if (rate <= 0.F)
		rate = 1.F;
	std::vector<double> t;
	std::vector<int> col;
	ReadNotes(rows, rate, t, col);
	const auto n = static_cast<int>(t.size());
	if (n < 2 || !CalcTimesUsable(t))
		return r;
	double out[3];
	dp_calc(n, t.data(), col.data(), total, out);
	for (auto i = 0; i < 3; i++)
		r.skill[i] = static_cast<float>(out[i]);
	r.rated = std::isfinite(out[0]) && std::isfinite(out[1]) &&
			  std::isfinite(out[2]);
	return r;
}

auto
DPClearCalc::Debug(const std::vector<NoteInfo>& rows, float total, float rate)
  -> DPClearDebug
{
	DPClearDebug r;
	SetParams();
	if (!paramsOk)
		return r;
	ReadNotes(rows, rate > 0.F ? rate : 1.F, r.t, r.col);
	const auto n = r.t.size();
	if (n < 2 || !CalcTimesUsable(r.t))
		return r;
	r.total = total;
	r.parts.resize(n * 4);
	r.finger.resize(n);
	r.miss.resize(n * 3);
	r.gauge.resize(n * 3);
	dp_debug(static_cast<int>(n), r.t.data(), r.col.data(), total, r.skill, r.parts.data(), r.finger.data(), r.miss.data(), r.gauge.data());
	r.ok = true;
	return r;
}

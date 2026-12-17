#include "Etterna/Globals/global.h"
#include "BMSClearCalc.h"
#include "BMSCalcModel.h"
#include "Etterna/Models/NoteData/NoteDataStructures.h"

#include <cmath>
#include <cstdio>
#include <cstdlib>
#include <mutex>

extern "C" {
int bmscc_param_count(void);
void bmscc_set_params(const double* p, int n);
void bmscc_calc(int n, const double* t, const int* col, double total, double* out);
void bmscc_labels(int n, const double* t, const int* col, int* lab, double* ld);
}

namespace {
std::once_flag paramsSet;
bool paramsOk = false;
void
SetParams()
{
	std::call_once(paramsSet, [] {
		// the header and clearcalc.c come from the same gen_calc.py run
		paramsOk = bmscc_param_count() == BMS_CALC_NPARAM;
		if (paramsOk)
			bmscc_set_params(BMS_CALC_PARAMS, BMS_CALC_NPARAM);
	});
}
} // namespace

auto
BMSClearCalc::Version() -> int
{
	return BMS_CALC_VERSION;
}

auto
BMSClearCalc::Compute(const std::vector<NoteInfo>& rows,
					  float total,
					  float rate) -> BMSClearResult
{
	BMSClearResult r;
	SetParams();
	if (!paramsOk)
		return r; // version 0: not worked out
	r.version = BMS_CALC_VERSION;
	if (rate <= 0.F)
		rate = 1.F;
	// the notes like the Lua's readNotes: by row, then column 0..6
	std::vector<double> t;
	std::vector<int> col;
	t.reserve(rows.size() * 2);
	col.reserve(rows.size() * 2);
	for (const auto& row : rows) {
		for (auto c = 0; c < 7; c++) {
			if ((row.notes & (1u << c)) != 0u) {
				t.push_back(row.rowTime / rate);
				col.push_back(c);
			}
		}
	}
	const auto n = static_cast<int>(t.size());
	if (n < 2)
		return r;
	double out[3];
	bmscc_calc(n, t.data(), col.data(), total, out);
	std::vector<int> lab(n);
	std::vector<double> ld(n);
	bmscc_labels(n, t.data(), col.data(), lab.data(), ld.data());
	double w[7] = { 0, 0, 0, 0, 0, 0, 0 };
	for (auto k = 0; k < n; k++)
		if (lab[k] >= 0 && lab[k] < 7)
			w[lab[k]] += std::exp(2 * ld[k]);
	for (auto i = 0; i < 3; i++)
		r.skill[i] = static_cast<float>(out[i]);
	for (auto i = 0; i < 7; i++)
		r.labelW[i] = static_cast<float>(w[i]);
	r.rated = std::isfinite(out[0]) && std::isfinite(out[1]) &&
			  std::isfinite(out[2]);
	return r;
}

// "53" (not rated) or "53;e,g,h;w1,...,w7"
auto
BMSClearCalc::ToString(const BMSClearResult& r) -> std::string
{
	if (r.version == 0)
		return "";
	if (r.dp) {
		char db[128];
		if (r.rated)
			snprintf(db, sizeof(db), "D%d;%.9g,%.9g,%.9g", r.version, r.skill[0], r.skill[1], r.skill[2]);
		else
			snprintf(db, sizeof(db), "D%d", r.version);
		return db;
	}
	// the O2Jam level goes after a '|': "53|2;74.5"
	char o2[64] = "";
	if (r.o2Version != 0)
		snprintf(o2, sizeof(o2), "|%d;%.9g", r.o2Version, r.o2Level);
	char buf[512];
	if (!r.rated) {
		snprintf(buf, sizeof(buf), "%d%s", r.version, o2);
		return buf;
	}
	snprintf(buf,
			 sizeof(buf),
			 "%d;%.9g,%.9g,%.9g;%.9g,%.9g,%.9g,%.9g,%.9g,%.9g,%.9g%s",
			 r.version,
			 r.skill[0],
			 r.skill[1],
			 r.skill[2],
			 r.labelW[0],
			 r.labelW[1],
			 r.labelW[2],
			 r.labelW[3],
			 r.labelW[4],
			 r.labelW[5],
			 r.labelW[6],
			 o2);
	return buf;
}

auto
BMSClearCalc::FromString(const std::string& s) -> BMSClearResult
{
	BMSClearResult r;
	if (s.empty())
		return r;
	if (s[0] == 'D') {
		r.dp = true;
		int v = 0;
		float a[3];
		const auto got = sscanf(s.c_str() + 1, "%d;%f,%f,%f", &v, &a[0], &a[1], &a[2]);
		if (got >= 1)
			r.version = v;
		if (got == 4) {
			r.rated = true;
			for (auto i = 0; i < 3; i++)
				r.skill[i] = a[i];
		}
		return r;
	}
	const auto bar = s.find('|');
	if (bar != std::string::npos) {
		int ov = 0;
		float ol = -1.F;
		if (sscanf(s.c_str() + bar + 1, "%d;%f", &ov, &ol) == 2) {
			r.o2Version = ov;
			r.o2Level = ol;
		}
	}
	int v = 0;
	float a[10];
	const auto got = sscanf(s.c_str(),
							"%d;%f,%f,%f;%f,%f,%f,%f,%f,%f,%f",
							&v,
							&a[0],
							&a[1],
							&a[2],
							&a[3],
							&a[4],
							&a[5],
							&a[6],
							&a[7],
							&a[8],
							&a[9]);
	if (got == 1) {
		r.version = v;
	} else if (got == 11) {
		r.version = v;
		r.rated = true;
		for (auto i = 0; i < 3; i++)
			r.skill[i] = a[i];
		for (auto i = 0; i < 7; i++)
			r.labelW[i] = a[3 + i];
	}
	return r;
}

#include "Etterna/Globals/global.h"
#include "HitchProfiler.h"
#include "Etterna/Models/Misc/Preference.h"
#include "Etterna/Singletons/LuaManager.h"
#include "Core/Services/Locator.hpp"

#include <fmt/format.h>

#include <algorithm>
#include <chrono>
#include <thread>
#include <unordered_map>
#include <utility>
#include <vector>

static Preference<float> g_fHitchLogMs("HitchLogMs", 0);

namespace {
using Clock = std::chrono::steady_clock;

double
NowMs()
{
	static const auto t0 = Clock::now();
	return std::chrono::duration<double, std::milli>(Clock::now() - t0)
	  .count();
}

struct LuaEntry
{
	double ms = 0;
	int calls = 0;
};

// only the game loop thread is timed (Lua runs there; loading threads may
// call into Lua too, but their time is not the frame's)
std::thread::id g_mainThread;
bool g_on = false;
double g_frameStart = 0;
double g_phaseStart = 0;
std::vector<std::pair<const char*, double>> g_phases;
std::unordered_map<std::string, LuaEntry> g_lua;
std::vector<std::pair<std::string, double>> g_notes;
// Lua time of the calls inside the call being timed, for its own time
double g_childMs = 0;
int g_depth = 0;
double g_luaTotal = 0;

// frames over the limit since the last summary, and the worst one
int g_hitches = 0;
int g_frames = 0;
double g_worst = 0;
double g_summaryAt = 0;

bool
OnMainThread()
{
	return std::this_thread::get_id() == g_mainThread;
}
} // namespace

bool
HitchProf::Enabled()
{
	return g_on;
}

void
HitchProf::BeginFrame()
{
	g_on = g_fHitchLogMs.Get() > 0;
	if (!g_on)
		return;
	g_mainThread = std::this_thread::get_id();
	g_frameStart = NowMs();
	g_phaseStart = g_frameStart;
	g_phases.clear();
	g_lua.clear();
	g_notes.clear();
	g_childMs = 0;
	g_depth = 0;
	g_luaTotal = 0;
}

void
HitchProf::EndPhase(const char* name)
{
	if (!g_on)
		return;
	const auto now = NowMs();
	g_phases.emplace_back(name, now - g_phaseStart);
	g_phaseStart = now;
}

void
HitchProf::EndFrame()
{
	if (!g_on)
		return;
	const auto now = NowMs();
	const auto total = now - g_frameStart;
	++g_frames;
	if (g_summaryAt == 0)
		g_summaryAt = now;

	if (total >= g_fHitchLogMs.Get()) {
		++g_hitches;
		g_worst = std::max(g_worst, total);

		std::string phases;
		for (auto& p : g_phases) {
			if (p.second >= 0.5)
				phases += fmt::format(" {} {:.1f}", p.first, p.second);
		}

		double gcKb = 0;
		{
			auto* L = LUA->Get();
			gcKb = lua_gc(L, LUA_GCCOUNT, 0);
			LUA->Release(L);
		}
		Locator::getLogger()->info(
		  "HITCH {:.1f}ms |{} | lua {:.1f}ms, lua heap {:.0f} KB",
		  total,
		  phases,
		  g_luaTotal,
		  gcKb);

		std::vector<std::pair<std::string, LuaEntry>> top(g_lua.begin(),
														  g_lua.end());
		std::sort(top.begin(), top.end(), [](auto& a, auto& b) {
			return a.second.ms > b.second.ms;
		});
		for (size_t i = 0; i < top.size() && i < 10; ++i) {
			if (top[i].second.ms < 0.3)
				break;
			Locator::getLogger()->info("HITCH   lua {:6.2f}ms x{} {}",
									   top[i].second.ms,
									   top[i].second.calls,
									   top[i].first);
		}
		for (auto& n : g_notes)
			Locator::getLogger()->info(
			  "HITCH   eng {:6.2f}ms {}", n.second, n.first);
	}

	// every 10 seconds: how many frames hitched
	if (now - g_summaryAt >= 10000) {
		if (g_hitches > 0)
			Locator::getLogger()->info(
			  "HITCH summary: {} of {} frames over {:.0f}ms, worst {:.1f}ms",
			  g_hitches,
			  g_frames,
			  g_fHitchLogMs.Get(),
			  g_worst);
		g_hitches = 0;
		g_frames = 0;
		g_worst = 0;
		g_summaryAt = now;
	}
}

void
HitchProf::Note(const std::string& what, double ms)
{
	if (!g_on || !OnMainThread())
		return;
	g_notes.emplace_back(what, ms);
}

HitchProf::LuaScope::LuaScope(lua_State* L, int funcIdx)
{
	if (!g_on || !OnMainThread())
		return;
	active = true;
	lua_Debug ar;
	lua_pushvalue(L, funcIdx);
	if (lua_getinfo(L, ">S", &ar) != 0) { // pops the copy
		key = fmt::format("{}:{}", ar.short_src, ar.linedefined);
	} else {
		key = "?";
	}
	start = NowMs();
	childAtStart = g_childMs;
	++g_depth;
}

HitchProf::LuaScope::~LuaScope()
{
	if (!active)
		return;
	const auto ms = NowMs() - start;
	const auto children = g_childMs - childAtStart;
	auto& e = g_lua[key];
	e.ms += ms - children;
	e.calls += 1;
	// to the caller this whole call is child time
	g_childMs = childAtStart + ms;
	--g_depth;
	if (g_depth == 0)
		g_luaTotal += ms;
}

HitchProf::Timer::Timer(std::string what_, double minMs_)
{
	if (!g_on || !OnMainThread())
		return;
	active = true;
	what = std::move(what_);
	minMs = minMs_;
	start = NowMs();
}

HitchProf::Timer::~Timer()
{
	Stop();
}

void
HitchProf::Timer::Stop()
{
	if (!active)
		return;
	active = false;
	const auto ms = NowMs() - start;
	if (ms >= minMs)
		g_notes.emplace_back(what, ms);
}

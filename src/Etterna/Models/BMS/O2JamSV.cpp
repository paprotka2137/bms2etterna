#include "Etterna/Globals/global.h"
#include "O2JamSV.h"
#include "Etterna/Models/HighScore/HighScore.h"
#include "Etterna/Models/Lua/LuaBinding.h"
#include "Etterna/Models/Misc/GamePreferences.h"
#include "Etterna/Models/Misc/PlayerState.h"
#include "Etterna/Models/Misc/Preference.h"
#include "Etterna/Models/Misc/TimingData.h"
#include "Etterna/Models/NoteLoaders/NotesLoaderOJN.h"
#include "Etterna/Models/StepsAndStyles/Steps.h"
#include "Etterna/Singletons/GameState.h"
#include "Etterna/Singletons/LuaManager.h"
#include "Etterna/Singletons/ReplayManager.h"
#include "Etterna/Singletons/ScreenManager.h"
#include "RageUtil/Utils/RageUtil.h"

#include <algorithm>
#include <cmath>
#include <map>
#include <string>
#include <utility>
#include <vector>

namespace O2JamSV {
namespace {
// the note on the first play it changes something for
Preference<bool> noteShown("O2JamSVNoteShown", false);

bool changed = false; // the options now
bool drawn = false;	  // the play now (or the one that just ended) had SV
std::string mainOf;	  // the chart these are for
float mainBPM = 0.F;
bool oneBPM = true;

// The time at each BPM between the first and the last note. Beats that are
// jumped over (warps) take none: O2Jam charts have such stretches at a few BPM,
// which would otherwise be minutes long and the notes 24 times too fast
// (o2ma2454). Stops aren't counted either.
auto
TimeAtBPMs(const Steps* steps) -> std::map<double, double>
{
	const auto* td = steps->GetTimingData();
	const auto first = td->GetBeatFromElapsedTime(steps->firstsecond);
	const auto last = td->GetBeatFromElapsedTime(steps->lastsecond);
	std::vector<std::pair<float, float>> warps; // from, to; not overlapping
	for (const auto* s : td->GetTimingSegments(SEGMENT_WARP)) {
		const auto from = s->GetBeat();
		const auto to =
		  from + static_cast<const WarpSegment*>(s)->GetLengthBeats();
		if (!warps.empty() && from <= warps.back().second)
			warps.back().second = std::max(warps.back().second, to);
		else
			warps.emplace_back(from, to);
	}
	const auto& segments = td->GetTimingSegments(SEGMENT_BPM);
	std::map<double, double> time;
	for (size_t i = 0; i < segments.size(); ++i) {
		const auto* s = static_cast<const BPMSegment*>(segments[i]);
		const auto from = std::max(s->GetBeat(), first);
		const auto to =
		  i + 1 < segments.size() ? std::min(segments[i + 1]->GetBeat(), last)
								  : last;
		const double bpm = s->GetBPM();
		if (bpm <= 0. || to <= from)
			continue;
		auto beats = to - from;
		for (const auto& w : warps)
			beats -=
			  std::max(0.F, std::min(to, w.second) - std::max(from, w.first));
		time[std::floor(bpm * 1000. + .5) / 1000.] +=
		  std::max(beats, 0.F) * 60. / bpm;
	}
	return time;
}

void
FindMainBPM(const Steps* steps)
{
	if (mainBPM > 0.F && mainOf == steps->GetChartKey())
		return;
	mainOf = steps->GetChartKey();
	const auto time = TimeAtBPMs(steps);
	auto most = -1.;
	mainBPM = 0.F;
	for (const auto& t : time)
		if (t.second >= most) {
			mainBPM = static_cast<float>(t.first);
			most = t.second;
		}
	oneBPM = time.size() < 2;
	const auto* td = steps->GetTimingData();
	if (mainBPM <= 0.F)
		mainBPM =
		  td->GetBPMAtBeat(td->GetBeatFromElapsedTime(steps->firstsecond));
	if (mainBPM <= 0.F)
		mainBPM = 120.F;
}
} // namespace

auto
Applies(const Steps* steps, int playMode) -> bool
{
	return OJNLoader::IsO2JamSteps(steps) &&
		   OJNLoader::PlaysByO2Jam(steps, playMode);
}

auto
MainBPM(const Steps* steps) -> float
{
	FindMainBPM(steps);
	return mainBPM;
}

auto
AppliesNow() -> bool
{
	const auto* ps = GAMESTATE->m_pPlayerState;
	const Steps* steps = GAMESTATE->m_pCurSteps;
	if (ps == nullptr || steps == nullptr ||
		!Applies(steps, ps->m_PlayerOptions.GetCurrent().m_BMSPlayMode))
		return false;
	if (GamePreferences::m_AutoPlay == PC_REPLAY ||
		ps->m_PlayerController == PC_REPLAY) {
		const auto* hs = REPLAYS->GetActiveReplayScore();
		return hs != nullptr && hs->GetO2JamSV() == State_On;
	}
	return true;
}

void
Update()
{
	drawn = AppliesNow();
	if (!drawn) {
		Restore();
		return;
	}
	auto& options = GAMESTATE->m_pPlayerState->m_PlayerOptions;
	const auto& own = options.GetStage();
	if (own.m_fTimeSpacing == 0.F)
		return; // X-mod or M-mod
	Steps* steps = GAMESTATE->m_pCurSteps;
	FindMainBPM(steps);
	const auto rate =
	  std::max(GAMESTATE->m_SongOptions.GetCurrent().m_fMusicRate, .01F);
	const auto x = own.m_fScrollBPM / (mainBPM * rate);
	for (const auto level : { ModsLevel_Song, ModsLevel_Current }) {
		auto& po = options.Get(level);
		po.m_fTimeSpacing = 0.F;
		po.m_fMaxScrollBPM = 0.F;
		po.m_fScrollSpeed = x;
	}
	changed = true;
	if (!oneBPM && !noteShown && GamePreferences::m_AutoPlay == PC_HUMAN) {
		noteShown.Set(true);
		SCREENMAN->SystemMessage(
		  ssprintf("O2Jam charts always play with SV: the notes follow the "
				   "BPM. Your speed is the one at %g BPM.",
				   std::round(mainBPM * 10.F) / 10.F));
	}
}

void
Restore()
{
	if (!changed)
		return;
	changed = false;
	if (GAMESTATE == nullptr || GAMESTATE->m_pPlayerState == nullptr)
		return;
	auto& options = GAMESTATE->m_pPlayerState->m_PlayerOptions;
	const auto own = options.GetStage();
	for (const auto level : { ModsLevel_Song, ModsLevel_Current }) {
		auto& po = options.Get(level);
		po.m_fTimeSpacing = own.m_fTimeSpacing;
		po.m_fMaxScrollBPM = own.m_fMaxScrollBPM;
		po.m_fScrollSpeed = own.m_fScrollSpeed;
		po.m_fScrollBPM = own.m_fScrollBPM;
	}
}

auto
PlayState() -> State
{
	const auto* ps = GAMESTATE->m_pPlayerState;
	if (ps == nullptr ||
		!Applies(GAMESTATE->m_pCurSteps,
				 ps->m_PlayerOptions.GetStage().m_BMSPlayMode))
		return State_Unknown;
	return drawn ? State_On : State_Off;
}

// O2JamForcesSV(): the chart that is picked or played now has SV on whatever
// the player's own setting is
LuaFunction(O2JamForcesSV, AppliesNow());

// BMSMainBPM(steps): MainBPM, for the theme's SV option
int
LuaFunc_BMSMainBPM(lua_State* L)
{
	lua_pushnumber(L, MainBPM(Luna<Steps>::check(L, 1)));
	return 1;
}
LUAFUNC_REGISTER_COMMON(BMSMainBPM);
} // namespace O2JamSV

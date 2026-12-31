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

namespace O2JamSV {
namespace {
// the note on the first play it changes something for
Preference<bool> noteShown("O2JamSVNoteShown", false);

bool changed = false; // the options now
bool drawn = false;	  // the play now (or the one that just ended) had SV
std::string mainOf;	  // the chart these are for
float mainBPM = 0.F;
bool oneBPM = true;

// the BPM the chart spends the most time at between its first and last note
// (as Scripts/BMSScrollSV.lua of the theme has it)
void
FindMainBPM(Steps* steps)
{
	if (mainBPM > 0.F && mainOf == steps->GetChartKey())
		return;
	mainOf = steps->GetChartKey();
	const auto* td = steps->GetTimingData();
	const auto first = td->GetBeatFromElapsedTime(steps->firstsecond);
	const auto last = td->GetBeatFromElapsedTime(steps->lastsecond);
	const auto& segments = td->GetTimingSegments(SEGMENT_BPM);
	std::map<double, double> time;
	for (size_t i = 0; i < segments.size(); ++i) {
		const auto* s = static_cast<const BPMSegment*>(segments[i]);
		const auto from = std::max(s->GetBeat(), first);
		const auto to =
		  i + 1 < segments.size() ? std::min(segments[i + 1]->GetBeat(), last)
								  : last;
		const double bpm = s->GetBPM();
		if (bpm > 0. && to > from)
			time[std::floor(bpm * 1000. + .5) / 1000.] += (to - from) * 60. / bpm;
	}
	auto most = -1.;
	mainBPM = 0.F;
	for (const auto& t : time)
		if (t.second >= most) {
			mainBPM = static_cast<float>(t.first);
			most = t.second;
		}
	oneBPM = time.size() < 2;
	if (mainBPM <= 0.F)
		mainBPM = td->GetBPMAtBeat(first);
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
} // namespace O2JamSV

#include "Etterna/Globals/global.h"
#include "O2JamRecalc.h"
#include "HighScore.h"
#include "KeyData.h"
#include "Replay.h"
#include "Core/Services/Locator.hpp"
#include "Etterna/Globals/HitchProfiler.h"
#include "Etterna/Globals/IdleWork.h"
#include "Etterna/MinaCalc/MinaCalc.h"
#include "Etterna/Models/BMS/O2JamOffline.h"
#include "Etterna/Models/Misc/Profile.h"
#include "Etterna/Models/Misc/TimingData.h"
#include "Etterna/Models/NoteData/NoteData.h"
#include "Etterna/Models/NoteLoaders/NotesLoaderOJN.h"
#include "Etterna/Models/Songs/Song.h"
#include "Etterna/Models/StepsAndStyles/Steps.h"
#include "Etterna/Singletons/CryptManager.h"
#include "Etterna/Singletons/DownloadManager.h"
#include "Etterna/Singletons/GameManager.h"
#include "Etterna/Singletons/GameState.h"
#include "Etterna/Singletons/PrefsManager.h"
#include "Etterna/Singletons/ProfileManager.h"
#include "Etterna/Singletons/ReplayManager.h"
#include "Etterna/Singletons/ScoreManager.h"
#include "Etterna/Singletons/ScreenManager.h"
#include "Etterna/Singletons/SongManager.h"
#include "RageUtil/File/RageFile.h"
#include "RageUtil/File/RageFileManager.h"
#include "RageUtil/Misc/RageTimer.h"
#include "RageUtil/Utils/RageUtil.h"

#include <algorithm>
#include <array>
#include <cmath>
#include <set>
#include <string>
#include <unordered_map>
#include <vector>

namespace O2JamRecalc {
namespace {
using O2JamJudge::Judged;

enum Mode
{
	Mode_Off,
	Mode_On,
	Mode_Report,
};
enum PassFail
{
	PassFail_Keep,	// a play stays passed or failed as it was
	PassFail_Gauge, // the gauge on the new rules decides
};

// How far the old rules may land from the saved counts: this many judgments,
// or this share of them. The game looks for misses once per frame, so its own
// counts are a few off the exact ones.
constexpr int MAX_AWAY = 20;
constexpr float MAX_AWAY_SHARE = .01F;
// the new rules this close and the old ones further away: played on the new
// rules by a version that did not write that down yet
constexpr int ALREADY_NEW = 2;

// seconds outside a song before it starts, and the share of the time it takes
constexpr float START_AFTER = 5.F;
constexpr float SHARE = .2F;
constexpr int SAVE_EVERY = 100;

// the ranking site gets one score at a time, this many seconds apart
constexpr float SEND_EVERY = .25F;
constexpr int SEND_SAVE_EVERY = 100;
constexpr int SEND_ERRORS = 3; // in a row, then a pause
constexpr float PAUSE = 600.F;	// each one twice as long as the one before
constexpr float MAX_PAUSE = 14400.F;

// how far it is, on the screen for a moment now and then
constexpr float SHOW_EVERY = 15.F;

const std::string BACKUP_DIR = "Save/O2JamRecalcBackup/";

struct Counts
{
	int cool = 0, good = 0, bad = 0, miss = 0;
	int held = 0, letGo = 0;
	int combo = 0, maxCombo = 0;
	float gauge = O2JamJudge::GAUGE_START;

	void Add(const O2JamJudge::OfflineEvent& e)
	{
		cool += static_cast<int>(e.judged == Judged::Cool);
		good += static_cast<int>(e.judged == Judged::Good);
		bad += static_cast<int>(e.judged == Judged::Bad);
		miss += static_cast<int>(e.judged == Judged::Miss);
		if (e.tail)
			++(e.judged == Judged::Miss ? letGo : held);
		combo =
		  e.judged == Judged::Cool || e.judged == Judged::Good ? combo + 1 : 0;
		maxCombo = std::max(maxCombo, combo);
		gauge = e.gauge;
	}
	[[nodiscard]] auto Total() const -> int { return cool + good + bad + miss; }
	[[nodiscard]] auto Away(const Counts& o) const -> int
	{
		return std::abs(cool - o.cool) + std::abs(good - o.good) +
			   std::abs(bad - o.bad) + std::abs(miss - o.miss);
	}
	[[nodiscard]] auto Text() const -> std::string
	{
		return ssprintf("%d/%d/%d/%d", cool, good, bad, miss);
	}
};

struct Outcome
{
	Counts counts;
	bool passed = false;
	bool rescored = false; // Play::rescored, for this outcome
	float wife = 0.F;
	size_t events = 0; // judged up to here
};

struct Play
{
	const char* why = nullptr; // why it is skipped
	Counts saved, old, oldAsNew;
	int away = 1 << 30; // how far the old rules are from the saved counts
	int newAway = 1 << 30; // and the new ones, over as many judgments
	int afterDeath = -1; // judgments saved after the old gauge died, -1 alive
	float keysAfterDeath = 0.F; // seconds of keys after that
	bool playedOn = false;	  // the song doesn't end when the gauge dies
	bool full = false;
	bool wasPassed = false;
	bool alreadyNew = false;
	// the saved percent also counts the lost long notes (RescoreToWife3); a few
	// failed plays only have the percent of the song itself
	bool rescored = false;
	float oldWife = 0.F;
	int notes = 0;
	float maxPoints = 0.F;
	float rate = 1.F;
	std::vector<O2JamJudge::OfflineEvent> events; // on the new rules
	std::vector<std::vector<TapNoteType>> types;
	std::array<Outcome, 2> out; // by PassFail
};

// seconds until the progress is shown again
float showIn = 0.F;

void
Show(const char* what, size_t done, size_t all, float fDeltaTime)
{
	showIn -= fDeltaTime;
	if (showIn > 0.F || done == 0)
		return;
	const std::string text = ssprintf(
	  "O2Jam: %s %d/%d", what, static_cast<int>(done), static_cast<int>(all));
	// (not again while it only waits for a quiet menu)
	static std::string shown;
	if (text == shown)
		return;
	shown = text;
	showIn = SHOW_EVERY;
	SCREENMAN->SystemMessage(text);
}

// the state of a run
// HighScore::GetO2JamRecalc
enum Recalc
{
	Recalc_Done = 1,
	Recalc_Answered,
	Recalc_Never,
};

bool running = false;
bool finished = false;
std::string profileId; // whose scores (Profile::m_sProfileID, its folder)
// its number, "00000000"
auto
ProfileNumber() -> std::string
{
	std::vector<std::string> parts;
	split(profileId, "/", parts, true);
	return parts.empty() ? "" : parts.back();
}
// null when it was deleted
auto
TheProfile() -> Profile*
{
	auto* profile = PROFILEMAN->GetLocalProfile(ProfileNumber());
	return profile != nullptr && profile->m_sProfileID == profileId ? profile
																	: nullptr;
}
float outside = 0.F; // seconds outside a song
float wait = 0.F;
std::vector<std::string> keys;
size_t at = 0;
int changed = 0, skipped = 0, marked = 0;
std::string backup; // this run's folder
bool backedUp = false;
bool broken = false; // no backup, nothing may be changed
std::string report;
std::set<std::string> charts; // changed since the last save
int touched = 0;			  // scores since then

// The replays written since the profile was last saved, "backup folder<tab>score
// key" per line. When the game is killed in between, the profile has the old
// numbers and these files the new ones: the next start puts the old files back.
std::string unsavedReplays;
auto
UnsavedFile() -> std::string
{
	return BACKUP_DIR + "unsaved_profile-" + ProfileNumber() + ".txt";
}

auto
SavedCounts(const HighScore& hs) -> Counts
{
	Counts c;
	c.cool = hs.GetTapNoteScore(TNS_W1) + hs.GetTapNoteScore(TNS_W2);
	c.good = hs.GetTapNoteScore(TNS_W3);
	c.bad = hs.GetTapNoteScore(TNS_W4) + hs.GetTapNoteScore(TNS_W5);
	c.miss = hs.GetTapNoteScore(TNS_Miss);
	c.held = hs.GetHoldNoteScore(HNS_Held);
	c.letGo = hs.GetHoldNoteScore(HNS_LetGo);
	c.maxCombo = static_cast<int>(hs.GetMaxCombo());
	return c;
}

auto
HasMod(const HighScore& hs, const std::string& mod) -> bool
{
	return (", " + make_lower(hs.GetModifiers()) + ",")
			 .find(", " + mod + ",") != std::string::npos;
}

// judge a play on both rules on one copy of its chart, change nothing
auto
JudgeOn(HighScore& hs, Steps* steps) -> Play
{
	Play p;
	p.saved = SavedCounts(hs);
	p.wasPassed = hs.GetWifeGrade() != Grade_Failed;
	p.rescored = p.wasPassed || hs.GetSSRNormPercent() != 0.F;
	p.rate = hs.GetMusicRate() > 0.F ? hs.GetMusicRate() : 1.F;
	HitchProf::Timer prof("O2Jam recalc: judge", 20.0);
	if (steps == nullptr) {
		p.why = "no chart";
		return p;
	}
	auto* td = steps->GetTimingData();
	auto* replay = hs.GetReplay();
	// (the input data comes first in there)
	if (td == nullptr || replay == nullptr || !replay->LoadReplayData() ||
		replay->GetInputDataVector().empty() ||
		replay->HasGeneratedInputData()) {
		p.why = "no keys";
		return p;
	}

	O2JamJudge::Timeline tl;
	for (const auto* seg : td->GetTimingSegments(SEGMENT_BPM)) {
		tl.rows.push_back(seg->GetRow());
		tl.times.push_back(td->GetTimeFromRowFastNoOffset(seg->GetRow()));
		tl.bpms.push_back(static_cast<const BPMSegment*>(seg)->GetBPM());
	}
	if (tl.rows.empty()) {
		p.why = "no bpm";
		return p;
	}

	// the notes as they were played: lane options and FLN / SLN
	NoteData nd;
	{
		HitchProf::Timer profNotes("  notes as played", 20.0);
		nd = replay->GetNoteData(steps, true);
	}
	p.maxPoints = static_cast<float>(nd.WifeTotalScoreCalc(td));
	std::vector<std::vector<O2JamJudge::OfflineNote>> lanes(nd.GetNumTracks());
	p.types.resize(nd.GetNumTracks());
	for (auto t = 0; t < nd.GetNumTracks(); ++t) {
		for (auto it = nd.begin(t); it != nd.end(t); ++it) {
			const auto& tn = it->second;
			const auto hold = tn.type == TapNoteType_HoldHead;
			if ((tn.type != TapNoteType_Tap && !hold) ||
				!td->IsJudgableAtRow(it->first))
				continue;
			O2JamJudge::OfflineNote n;
			n.row = it->first;
			n.length = hold ? tn.iDuration : 0;
			n.time = td->GetTimeFromRowFastNoOffset(n.row);
			n.tailTime =
			  hold ? td->GetTimeFromRowFastNoOffset(n.row + n.length) : n.time;
			lanes[t].push_back(n);
			p.notes += hold ? 2 : 1;
		}
	}

	// the keys were recorded on the chart's and the player's offsets of that day
	const auto shift = replay->GetSongOffset() - td->m_fBeat0OffsetInSeconds +
					   p.rate * replay->GetGlobalOffset();
	std::vector<O2JamJudge::OfflineKey> in;
	in.reserve(replay->GetInputDataVector().size());
	for (const auto& i : replay->GetInputDataVector())
		in.push_back({ i.column, i.is_press, i.songPositionSeconds + shift });
	std::stable_sort(in.begin(), in.end(), [](const auto& a, const auto& b) {
		return a.time < b.time;
	});

	const auto total = p.saved.Total();
	if (total <= 0) {
		p.why = "nothing judged";
		return p;
	}
	if (total > p.notes) {
		p.why = "other notes";
		return p;
	}
	p.full = total == p.notes;

	HitchProf::Timer profRun("  both rules", 20.0);
	const auto old = O2JamJudge::OfflineJudge(tl, lanes, p.rate, true).Run(in);
	p.events = O2JamJudge::OfflineJudge(tl, lanes, p.rate, false).Run(in);
	if (static_cast<int>(old.size()) != p.notes ||
		static_cast<int>(p.events.size()) != p.notes) {
		p.why = "other notes";
		return p;
	}
	const auto pointsOf = [&](const O2JamJudge::OfflineEvent& e) {
		return e.tail ? 0.F
			   : e.judged == Judged::Miss ? wife3_miss_weight
										  : wife3(e.late / p.rate, 1.F);
	};
	const auto percent = [&](float points, const Counts& c, bool rescored) {
		if (rescored)
			points += static_cast<float>(c.letGo) * wife3_hold_drop_weight;
		return p.maxPoints > 0.F ? points / p.maxPoints : 0.F;
	};
	// a play that ended early is only judged as far as it got
	auto died = 0.F;
	for (auto i = 0; i < total; ++i) {
		p.oldWife += pointsOf(old[i]);
		p.old.Add(old[i]);
		if (p.afterDeath < 0 && old[i].gauge <= 0.F) {
			p.afterDeath = total - 1 - i;
			died = old[i].time;
			p.keysAfterDeath = in.back().time - died;
		}
		p.oldAsNew.Add(p.events[i]);
	}
	p.oldWife = percent(p.oldWife, p.old, p.rescored);
	p.away = p.old.Away(p.saved);
	p.newAway = p.oldAsNew.Away(p.saved);
	// fail off, or a room without fails
	p.playedOn = HasMod(hs, "failoff") || (p.full && p.afterDeath > 50);
	if (p.away > std::max(MAX_AWAY,
						  static_cast<int>(static_cast<float>(total) *
										   MAX_AWAY_SHARE))) {
		p.alreadyNew = p.newAway <= ALREADY_NEW;
		p.why = p.alreadyNew ? "already on the new rules"
							 : "keys don't match the saved counts";
	}
	auto end = p.events.size();
	if (!p.full) {
		const auto last = old[total - 1].time;
		end = static_cast<size_t>(
		  std::upper_bound(p.events.begin(),
						   p.events.end(),
						   last,
						   [](float t, const auto& e) { return t < e.time; }) -
		  p.events.begin());
	}

	for (auto policy : { PassFail_Keep, PassFail_Gauge }) {
		auto& o = p.out[policy];
		auto points = 0.F;
		for (size_t i = 0; i < end; ++i) {
			const auto& e = p.events[i];
			o.counts.Add(e);
			points += pointsOf(e);
			o.events = i + 1;
			// The song would have ended here. What is judged at the same
			// moment (the tail of a lost long note) still counts.
			if (policy == PassFail_Gauge && !p.playedOn && e.gauge <= 0.F &&
				(i + 1 >= end || p.events[i + 1].time > e.time))
				break;
		}
		o.passed = p.wasPassed;
		if (policy == PassFail_Gauge) {
			// a play failed for another reason (given up) stays failed, and
			// one whose keys end where the old gauge died
			const auto gaugeFailed =
			  p.old.gauge <= 0.F && p.playedOn && p.keysAfterDeath > 0.F;
			o.passed = p.full && o.counts.gauge > 0.F &&
					   (p.wasPassed || gaugeFailed);
		}
		o.rescored = o.passed || p.rescored;
		o.wife = percent(points, o.counts, o.rescored);
	}
	return p;
}

std::unordered_multimap<std::string, Steps*> copies;
bool folderMode = false; // JudgeFolder: the charts are in no song

// The same chart can be loaded more than once, from an .ojn and converted from
// something else: the same notes and chart key, but other rows and another
// offset. A score only knows the key, so look for the copy its keys fit
// (recalculated: a score that is on the new rules already).
auto
Judge(HighScore& hs, bool recalculated = false) -> Play
{
	const auto& ck = hs.GetChartKey();
	auto* first = SONGMAN->GetStepsByChartkey(ck);
	auto best = JudgeOn(hs, first);
	if (first == nullptr ||
		(recalculated ? best.newAway == 0
					  : best.why == nullptr || best.alreadyNew) ||
		best.saved.Total() <= 0 || hs.GetReplay()->GetInputDataVector().empty())
		return best;
	if (copies.empty())
		for (auto* song : SONGMAN->GetAllSongs())
			for (auto* steps : song->GetAllSteps())
				copies.emplace(steps->GetChartKey(), steps);
	const auto range = copies.equal_range(ck);
	for (auto it = range.first; it != range.second; ++it) {
		if (it->second == first)
			continue;
		auto p = JudgeOn(hs, it->second);
		if (!folderMode && it->second != GAMESTATE->m_pCurSteps.Get())
			it->second->Compress();
		if (recalculated ? p.newAway < best.newAway : p.away < best.away)
			best = std::move(p);
	}
	return best;
}

auto
Lamp(bool passed, const Counts& c) -> const char*
{
	return !passed ? "FAILED" : c.bad + c.miss == 0 ? "FC" : "HARD";
}

void
Report(const std::string& sk, const HighScore* hs, const Play& p)
{
	const auto& k = p.out[PassFail_Keep];
	const auto& g = p.out[PassFail_Gauge];
	report += ssprintf(
	  "%s;%s;%s;%.2f;%s;%d;%d;%s;%s;%s;%s;%d;%d;%s;%s;%d;%.6f;%s;%s;%s;%d;%.6f;"
	  "%s;%.2f;%.2f;%d;%d;%.6f;%.6f;%d;%.2f;%d\n",
	  sk.c_str(),
	  hs != nullptr ? hs->GetChartKey().c_str() : "",
	  hs != nullptr ? hs->GetDateTime().GetString().c_str() : "",
	  p.rate,
	  p.why != nullptr ? p.why : "ok",
	  static_cast<int>(p.full),
	  p.notes,
	  p.saved.Text().c_str(),
	  Lamp(p.wasPassed, p.saved),
	  p.old.Text().c_str(),
	  p.oldAsNew.Text().c_str(),
	  p.saved.maxCombo,
	  p.old.maxCombo,
	  k.counts.Text().c_str(),
	  Lamp(k.passed, k.counts),
	  k.counts.maxCombo,
	  k.wife,
	  g.passed ? "passed" : "failed",
	  g.counts.Text().c_str(),
	  Lamp(g.passed, g.counts),
	  g.counts.maxCombo,
	  g.wife,
	  hs != nullptr && HasMod(*hs, "failoff") ? "failoff" : "",
	  p.old.gauge,
	  k.counts.gauge,
	  k.counts.held,
	  k.counts.letGo,
	  hs != nullptr ? hs->GetWifeScore() : 0.F,
	  p.oldWife,
	  p.afterDeath,
	  p.keysAfterDeath,
	  static_cast<int>(p.playedOn));
}

auto
WriteText(const std::string& path, const std::string& text) -> bool
{
	RageFile f;
	if (!f.Open(path, RageFile::WRITE))
		return false;
	const auto ok = f.Write(text) >= 0 && f.Flush() != -1;
	f.Close();
	return ok;
}

// the profile as it is on the disk, before the first change
auto
BackUpProfile() -> bool
{
	if (backedUp)
		return true;
	const auto dir = PROFILEMAN->GetProfileDir(ProfileSlot_Player1);
	const std::string file = "Etterna.xml";
	backedUp = !dir.empty() && FileCopy(dir + file, backup + file);
	return backedUp;
}

void
SetRatings(HighScore& hs, Steps* steps)
{
	HitchProf::Timer prof("O2Jam recalc: ratings", 20.0);
	FOREACH_ENUM(Skillset, ss)
	hs.SetSkillsetSSR(ss, 0.F);
	const auto percent = hs.GetSSRNormPercent();
	if (!hs.GetEtternaValid() || percent <= 0.F || percent > 1.F ||
		!steps->IsRecalcValid())
		return;
	// as ScoreManager::RecalculateSSRs, on the chart's own notes
	NoteData nd;
	steps->GetNoteData(nd);
	auto* td = steps->GetTimingData();
	const auto& notes = nd.SerializeNoteData2(td);
	const auto ssrs =
	  MinaSDCalc(notes,
				 hs.GetMusicRate(),
				 percent,
				 GAMEMAN->GetStepsTypeInfo(steps->m_StepsType).iNumTracks,
				 SONGMAN->calc.get());
	FOREACH_ENUM(Skillset, ss)
	hs.SetSkillsetSSR(ss, ssrs[ss]);
	hs.SetSSRCalcVersion(GetCalcVersion());
}

auto
Apply(HighScore& hs, const Play& p) -> bool
{
	const auto& o = p.out[PREFSMAN->O2JamRecalcPassFail == PassFail_Gauge
							? PassFail_Gauge
							: PassFail_Keep];
	if (o.wife <= SCOREMAN->minpercent)
		return false; // the profile would drop the score

	HitchProf::Timer prof("O2Jam recalc: apply", 20.0);
	const auto& sk = hs.GetScoreKey();
	const auto replayFile = FULL_REPLAY_DIR + sk;
	if (!BackUpProfile() ||
		(FILEMAN->IsAFile(replayFile) &&
		 !FileCopy(replayFile, backup + "ReplaysV2/" + sk))) {
		broken = true;
		return false;
	}

	std::vector<float> offsets;
	std::vector<int> rows, tracks;
	std::vector<TapNoteType> types;
	for (size_t i = 0; i < o.events; ++i) {
		const auto& e = p.events[i];
		if (e.tail)
			continue;
		offsets.push_back(e.judged == Judged::Miss ? 1.F : e.late / p.rate);
		rows.push_back(e.row);
		tracks.push_back(e.lane);
		types.push_back(e.head ? TapNoteType_HoldHead : TapNoteType_Tap);
	}
	unsavedReplays += backup + "\t" + sk + "\n";
	if (!WriteText(UnsavedFile(), unsavedReplays)) {
		broken = true;
		return false;
	}
	auto* replay = hs.GetReplay();
	replay->SetOffsetVector(offsets);
	replay->SetNoteRowVector(rows);
	replay->SetTrackVector(tracks);
	replay->SetTapNoteTypeVector(types);
	if (!rows.empty() && !replay->WriteReplayData()) {
		if (FILEMAN->IsAFile(backup + "ReplaysV2/" + sk))
			FileCopy(backup + "ReplaysV2/" + sk, replayFile);
		broken = true;
		return false;
	}

	FOREACH_ENUM(TapNoteScore, tns)
	{
		auto n = hs.GetTapNoteScore(tns);
		if (tns == TNS_W1)
			n = o.counts.cool;
		else if (tns == TNS_W3)
			n = o.counts.good;
		else if (tns == TNS_W4)
			n = o.counts.bad;
		else if (tns == TNS_Miss)
			n = o.counts.miss;
		else if (tns == TNS_W2 || tns == TNS_W5)
			n = 0;
		hs.SetTapNoteScore(tns, n);
		hs.SetTNSNormalized(tns, n);
	}
	hs.SetHoldNoteScore(HNS_Held, o.counts.held);
	hs.SetHoldNoteScore(HNS_LetGo, o.counts.letGo);
	hs.SetMaxCombo(o.counts.maxCombo);

	hs.SetWifeScore(o.wife);
	hs.SetWifePoints(o.wife * p.maxPoints);
	hs.SetWifeVersion(3);
	hs.SetSSRNormPercent(o.rescored ? o.wife : 0.F);
	hs.SetGrade(o.passed ? GetGradeFromPercent(o.wife) : Grade_Failed);
	if (!o.passed)
		hs.SetTopScore(0);
	// (StageStats' DetermineScoreEligibility, as far as it is about the counts)
	if (!o.passed || o.wife < .1F)
		hs.SetEtternaValid(false);
	else if (!p.wasPassed)
		hs.SetEtternaValid(rows.size() >= 200);
	SetRatings(hs, SONGMAN->GetStepsByChartkey(hs.GetChartKey()));
	hs.SetO2JamRules(O2JamJudge::RULES_VERSION);
	hs.SetO2JamRecalc(Recalc_Done);
	hs.GenerateValidationKeys();
	return true;
}

// (the player can have picked another profile since)
auto
SaveScores() -> bool
{
	if (PROFILEMAN->GetProfile(PLAYER_1)->m_sProfileID == profileId)
		return PROFILEMAN->SaveProfile(PLAYER_1);
	return TheProfile() != nullptr &&
		   PROFILEMAN->SaveLocalProfile(ProfileNumber());
}

void
Save()
{
	if (charts.empty())
		return;
	HitchProf::Timer prof("O2Jam recalc: save", 20.0);
	for (const auto& ck : charts)
		SCOREMAN->RefreshBests(ck, profileId);
	charts.clear();
	touched = 0;
	auto* profile = TheProfile();
	if (profile == nullptr) {
		broken = true;
		Locator::getLogger()->warn("O2Jam recalculation: the profile is gone");
		return;
	}
	SCOREMAN->CalcPlayerRating(
	  profile->m_fPlayerRating, profile->m_fPlayerSkillsets, profileId);
	if (!SaveScores()) {
		// goes on at the next start, from the keys again
		broken = true;
		Locator::getLogger()->warn("O2Jam recalculation: profile not saved");
		return;
	}
	if (!unsavedReplays.empty()) {
		unsavedReplays.clear();
		FILEMAN->Remove(UnsavedFile());
	}
}

// after a game that was killed between a replay and the profile
void
PutBackReplays()
{
	std::string list;
	if (!FILEMAN->IsAFile(UnsavedFile()) ||
		!GetFileContents(UnsavedFile(), list))
		return;
	auto put = 0;
	auto failed = 0;
	std::vector<std::string> lines;
	split(list, "\n", lines, true);
	for (const auto& line : lines) {
		const auto tab = line.find('\t');
		if (tab == std::string::npos)
			continue;
		const auto sk = line.substr(tab + 1);
		const auto old = line.substr(0, tab) + "ReplaysV2/" + sk;
		const auto& byKey = SCOREMAN->GetScoresByKey();
		const auto it = byKey.find(sk);
		// (saved after all, with the next play for example)
		if (it == byKey.end() || it->second == nullptr ||
			it->second->GetO2JamRules() >= O2JamJudge::RULES_VERSION)
			continue;
		it->second->UnloadReplayData();
		// without one in the backup there was none before
		const auto done = FILEMAN->IsAFile(old)
							? FileCopy(old, FULL_REPLAY_DIR + sk)
							: !FILEMAN->IsAFile(FULL_REPLAY_DIR + sk) ||
								FILEMAN->Remove(FULL_REPLAY_DIR + sk);
		++(done ? put : failed);
	}
	Locator::getLogger()->info(
	  "O2Jam recalculation: the game was closed before the profile was saved, "
	  "{} replays put back, {} failed",
	  put,
	  failed);
	if (failed == 0)
		FILEMAN->Remove(UnsavedFile());
	else
		broken = true; // not on top of these
}

const std::string REPORT_HEADER =
  "scorekey;chartkey;date;rate;status;full;notes;saved;saved_lamp;old_rules;"
  "new_rules_same_length;saved_combo;old_combo;keep;keep_lamp;keep_combo;"
  "keep_wife;gauge;gauge_counts;gauge_lamp;gauge_combo;gauge_wife;failoff;"
  "old_gauge_end;new_gauge_end;held;letgo;saved_wife;old_wife;"
  "judged_after_old_death;keys_after_old_death;played_on\n";

void
Start()
{
	running = true;
	at = 0;
	keys.clear();
	for (const auto* hs : SCOREMAN->GetAllProfileScores(profileId)) {
		if (hs->GetO2JamRules() >= O2JamJudge::RULES_VERSION ||
			hs->GetO2JamRecalc() == Recalc_Never || HasMod(*hs, "autoplay") ||
			// (its chart can come back later)
			SONGMAN->GetStepsByChartkey(hs->GetChartKey()) == nullptr ||
			!OJNLoader::IsO2JamScore(
			  *hs, SONGMAN->GetStepsByChartkey(hs->GetChartKey())))
			continue;
		keys.push_back(hs->GetScoreKey());
	}
	std::sort(keys.begin(), keys.end());
	backup = BACKUP_DIR + DateTime::GetNowDateTime().GetString() + "_profile-" +
			 ProfileNumber() + "/";
	std::replace(backup.begin(), backup.end(), ':', '-');
	std::replace(backup.begin(), backup.end(), ' ', '_');
	report = REPORT_HEADER;
	Locator::getLogger()->info("O2Jam recalculation: {} scores to look at",
							   keys.size());
}

void
Finish()
{
	running = false;
	finished = true;
	Save();
	if (keys.empty())
		return;
	WriteText(PREFSMAN->O2JamRecalcOldScores == Mode_Report || !backedUp
				? "Save/O2JamRecalc-report.csv"
				: backup + "report.csv",
			  report);
	report.clear();
	const auto text = ssprintf(
	  "O2Jam scores recalculated: %d, left as they are: %d", changed, skipped);
	Locator::getLogger()->info("{} (marked as new: {})", text, marked);
	if (changed > 0)
		SCREENMAN->SystemMessage(text);
	if (broken)
		Locator::getLogger()->warn(
		  "O2Jam recalculation stopped: a file could not be written (backup {})",
		  backup);
}

// so that it isn't looked at again at every start
void
Never(HighScore& hs)
{
	if (PREFSMAN->O2JamRecalcOldScores != Mode_On || !BackUpProfile())
		return;
	hs.SetO2JamRecalc(Recalc_Never);
	charts.insert(hs.GetChartKey());
}

void
One(const std::string& sk)
{
	const auto& byKey = SCOREMAN->GetScoresByKey();
	const auto it = byKey.find(sk);
	if (it == byKey.end() || it->second == nullptr)
		return;
	auto& hs = *it->second;
	const auto p = Judge(hs);
	Report(sk, &hs, p);
	if (p.alreadyNew) {
		++marked;
		if (PREFSMAN->O2JamRecalcOldScores == Mode_On && BackUpProfile()) {
			hs.SetO2JamRules(O2JamJudge::RULES_VERSION);
			charts.insert(hs.GetChartKey());
		}
	} else if (p.why != nullptr) {
		++skipped;
		Never(hs);
	} else if (PREFSMAN->O2JamRecalcOldScores == Mode_On) {
		if (Apply(hs, p)) {
			++changed;
			charts.insert(hs.GetChartKey());
		} else {
			++skipped;
			if (!broken)
				Never(hs);
		}
	} else {
		++changed;
	}
	hs.UnloadReplayData();
	auto* steps = SONGMAN->GetStepsByChartkey(hs.GetChartKey());
	if (steps != nullptr && steps != GAMESTATE->m_pCurSteps.Get())
		steps->Compress();
	if (++touched >= SAVE_EVERY)
		Save();
}

// what the site gets: the gauge over the song, 200 values 0-100, as StageStats
// sends it for a play that just ended
auto
GaugeGraph(HighScore& hs) -> std::string
{
	const auto p = Judge(hs, true);
	const auto total = static_cast<size_t>(p.saved.Total());
	const auto* song = SONGMAN->GetSongByChartkey(hs.GetChartKey());
	if (p.newAway != 0 || p.events.size() < total || song == nullptr)
		return "";
	const auto failed = hs.GetWifeGrade() == Grade_Failed;
	const auto last = p.events[total - 1].time;
	const auto end = std::max(last, song->GetLastSecond());
	constexpr auto SAMPLES = 200;
	std::string graph;
	size_t next = 0;
	auto gauge = O2JamJudge::GAUGE_START;
	for (auto i = 0; i < SAMPLES; ++i) {
		const auto second = end * static_cast<float>(i) / (SAMPLES - 1);
		while (next < total && p.events[next].time <= second)
			gauge = p.events[next++].gauge;
		// a failed play is over after its last judgment
		if (failed && next >= total)
			gauge = 0.F;
		if (i > 0)
			graph += ',';
		graph += std::to_string(std::clamp(std::lround(gauge), 0L, 100L));
	}
	return graph;
}

// sending the recalculated scores
std::vector<std::string> toSend;
bool listed = false; // toSend is there
bool stopped = false; // everything is sent
std::string account; // on the site
float pause = PAUSE;
bool waiting = false; // for the site's answer
float sendWait = 0.F;
int answered = 0, replaced = 0, unsaved = 0, errors = 0;

void
SaveAnswers()
{
	if (unsaved == 0)
		return;
	unsaved = 0;
	if (!SaveScores())
		Locator::getLogger()->warn("O2Jam recalculation: profile not saved");
}

// no connection, turned off there, too old...: tries again after a pause
void
Refused(long code, const std::string& body)
{
	if (code >= 500 && code != 503 && ++errors < SEND_ERRORS)
		return;
	errors = 0;
	sendWait = pause;
	pause = std::min(pause * 2.F, MAX_PAUSE);
	SaveAnswers();
	Locator::getLogger()->info(
	  "O2Jam recalculation: the site takes no scores now ({} {})",
	  code,
	  body);
}

void
Answer(const std::string& sk, long code, const std::string& body)
{
	waiting = false;
	sendWait = SEND_EVERY;
	const auto is = [&](const char* s) { return body.rfind(s, 0) == 0; };
	// deleted there since it gave the list: nothing to replace. When it gets
	// there again, it goes with its new rules.
	if (code == 404 && is("ERR\tthis play is not on the site"))
		return;
	// 400: never for this play
	if ((code == 200 && is("OK\t")) || (code == 400 && is("ERR\t"))) {
		if (code == 400)
			Locator::getLogger()->warn(
			  "O2Jam recalculation: the site keeps its own {}: {}", sk, body);
		errors = 0;
		pause = PAUSE;
		++answered;
		replaced += static_cast<int>(is("OK\tnew"));
		const auto& byKey = SCOREMAN->GetScoresByKey();
		const auto it = byKey.find(sk);
		if (it != byKey.end() && it->second != nullptr)
			it->second->SetO2JamRecalc(Recalc_Answered);
		if (++unsaved >= SEND_SAVE_EVERY)
			SaveAnswers();
		return;
	}
	if (listed)
		toSend.push_back(sk);
	Refused(code, body);
}

// Which of the player's plays the site still has on the old rules. (Most
// players never sent it all of theirs, so not a question per play.)
void
AskSite()
{
	waiting = true;
	DLMAN->BMSRankingRequest(
	  "POST",
	  "/api/game/recalclist",
	  {},
	  [id = profileId, who = account](long code, const std::string& body) {
		  waiting = false;
		  sendWait = SEND_EVERY;
		  if (id != profileId || who != account)
			  return; // asked for somebody else
		  if (code != 200 || body.rfind("OK", 0) != 0) {
			  Refused(code, body);
			  return;
		  }
		  listed = true;
		  toSend.clear();
		  std::vector<std::string> lines;
		  split(body, "\n", lines, true);
		  const std::set<std::string> there(lines.begin(), lines.end());
		  for (const auto* hs : SCOREMAN->GetAllProfileScores(profileId))
			  // (also plays on the new rules that the site has without them)
			  if (hs->GetO2JamRules() >= O2JamJudge::RULES_VERSION &&
				  hs->GetO2JamRecalc() != Recalc_Answered &&
				  std::fabs(hs->GetMusicRate() - 1.F) < .001F &&
				  there.count(hs->GetScoreKey()) != 0)
				  toSend.push_back(hs->GetScoreKey());
		  std::sort(toSend.begin(), toSend.end(), std::greater<>());
	  });
}

void
Send(float fDeltaTime)
{
	if (!DLMAN->BMSLoggedIn())
		return;
	if (account != DLMAN->BMSLoginName()) {
		account = DLMAN->BMSLoginName();
		listed = stopped = false;
		toSend.clear();
		pause = PAUSE;
		sendWait = 0.F;
	}
	if (stopped)
		return;
	if (listed && !toSend.empty() && sendWait <= SEND_EVERY)
		Show("sending to the ranking", answered, answered + toSend.size(), fDeltaTime);
	if (waiting)
		return;
	sendWait -= fDeltaTime;
	if (sendWait > 0.F || !IdleWork::MayWork())
		return;
	if (!listed) {
		AskSite();
		return;
	}
	if (toSend.empty()) {
		stopped = true;
		if (answered > 0)
			Locator::getLogger()->info(
			  "O2Jam recalculation: {} scores sent, {} replaced on the site",
			  answered,
			  replaced);
		return;
	}
	const auto sk = toSend.back();
	toSend.pop_back();
	const auto& byKey = SCOREMAN->GetScoresByKey();
	const auto it = byKey.find(sk);
	if (it == byKey.end() || it->second == nullptr)
		return;
	RageTimer timer;
	const auto graph = GaugeGraph(*it->second);
	it->second->UnloadReplayData();
	IdleWork::Worked(timer.GetDeltaTime());
	waiting = true;
	if (!DLMAN->BMSUploadRecalc(
		  sk, graph, [sk](long code, const std::string& body) {
			  Answer(sk, code, body);
		  }))
		waiting = false;
	// judging unpacked the chart's notes, they would stay in memory
	auto* steps = SONGMAN->GetStepsByChartkey(it->second->GetChartKey());
	if (steps != nullptr && steps != GAMESTATE->m_pCurSteps.Get())
		steps->Compress();
}

// another profile was picked: save this one, then start over with that one
void
ChangeProfile(const std::string& id)
{
	if (!profileId.empty()) {
		Save();
		SaveAnswers();
	}
	profileId = id;
	running = finished = broken = backedUp = false;
	outside = 0.F;
	keys.clear();
	report.clear();
	changed = skipped = marked = 0;
	toSend.clear();
	listed = stopped = false;
	answered = replaced = errors = 0;
	touched = 0;
	unsavedReplays.clear();
	PutBackReplays();
}
} // namespace

void
Stop()
{
	if (profileId.empty() || PROFILEMAN == nullptr || SCOREMAN == nullptr ||
		SONGMAN == nullptr || GAMESTATE == nullptr)
		return;
	Save();
	SaveAnswers();
}

void
Update(float fDeltaTime)
{
	// (with a pack or another entry selected there are no current steps)
	if (DLMAN->InGameplay() || SCREENMAN->GetTopScreen() == nullptr ||
		PROFILEMAN->GetProfile(PLAYER_1)->m_sProfileID.empty()) {
		outside = 0.F;
		return;
	}
	const auto& id = PROFILEMAN->GetProfile(PLAYER_1)->m_sProfileID;
	if (id != profileId)
		ChangeProfile(id); // (also when it is off: it may have been on)
	if (PREFSMAN->O2JamRecalcOldScores == Mode_Off) {
		Save();
		return;
	}
	if (finished) {
		if (PREFSMAN->O2JamRecalcOldScores == Mode_On && !broken) {
			Send(fDeltaTime);
			if (stopped)
				SaveAnswers();
		}
		return;
	}
	outside += fDeltaTime;
	if (outside < START_AFTER)
		return;
	if (!running)
		Start();
	if (PREFSMAN->O2JamRecalcOldScores == Mode_On && !keys.empty())
		Show("recalculating old scores", at, keys.size(), fDeltaTime);
	wait -= fDeltaTime;
	if (wait > 0.F || (PREFSMAN->O2JamRecalcOldScores != Mode_Report &&
					   !IdleWork::MayWork()))
		return;
	if (at >= keys.size() || broken) {
		Finish();
		return;
	}
	RageTimer timer;
	One(keys[at++]);
	const auto took = timer.GetDeltaTime();
	// (a report is for tests, it may take the whole time)
	if (PREFSMAN->O2JamRecalcOldScores != Mode_Report)
		wait = took * (1.F / SHARE - 1.F);
	IdleWork::Worked(took);
}

// plays.txt, a line per play, tab separated: score key, chart key, date, rate,
// passed (0/1), percent sent with it, cool, good, bad, miss, held, let go,
// max combo, modifiers, percent of the ratings. keys/<score key>z: the saved
// keys. charts.txt: a chart key and a file in charts/ per line.
auto
JudgeFolder(const std::string& folder) -> bool
{
	const std::string at = "/Rejudge/";
	// (before the game's own folder, the keys are looked up by their real path)
	if (!FILEMAN->Mount("dir", folder, at, false)) {
		fprintf(stderr, "can't open %s\n", folder.c_str());
		return false;
	}
	if (CRYPTMAN == nullptr)
		CRYPTMAN = new CryptManager;
	SONGMAN = new SongManager;
	SCOREMAN = new ScoreManager;
	REPLAYS = std::make_shared<ReplayManager>();
	folderMode = true;

	const auto lines = [&](const std::string& file) {
		std::string text;
		std::vector<std::string> out;
		GetFileContents(at + file, text);
		split(text, "\n", out, true);
		return out;
	};
	std::vector<std::unique_ptr<Steps>> charts;
	for (const auto& line : lines("charts.txt")) {
		std::vector<std::string> f;
		split(line, "\t", f, false);
		std::string text;
		if (f.size() < 2 || !GetFileContents(at + "charts/" + f[1], text))
			continue;
		auto steps = KeyData::ReadChart(text, f[0]);
		if (steps == nullptr) {
			fprintf(stderr, "broken chart %s\n", f[1].c_str());
			continue;
		}
		if (SONGMAN->GetStepsByChartkey(f[0]) == nullptr)
			SONGMAN->AddLooseSteps(steps.get(), f[0]);
		copies.emplace(f[0], steps.get());
		charts.push_back(std::move(steps));
	}

	report = REPORT_HEADER;
	auto judged = 0;
	auto plays = 0;
	for (const auto& line : lines("plays.txt")) {
		std::vector<std::string> f;
		split(line, "\t", f, false);
		if (f.size() < 15)
			continue;
		++plays;
		HighScore made;
		made.SetScoreKey(f[0]);
		made.SetChartKey(f[1]);
		DateTime date;
		date.FromString(f[2]);
		made.SetDateTime(date);
		made.SetMusicRate(StringToFloat(f[3]));
		const auto wife = StringToFloat(f[5]);
		made.SetWifeScore(wife);
		made.SetGrade(f[4] == "1" ? GetGradeFromPercent(wife) : Grade_Failed);
		made.SetTapNoteScore(TNS_W1, StringToInt(f[6]));
		made.SetTapNoteScore(TNS_W3, StringToInt(f[7]));
		made.SetTapNoteScore(TNS_W4, StringToInt(f[8]));
		made.SetTapNoteScore(TNS_Miss, StringToInt(f[9]));
		made.SetHoldNoteScore(HNS_Held, StringToInt(f[10]));
		made.SetHoldNoteScore(HNS_LetGo, StringToInt(f[11]));
		made.SetMaxCombo(StringToInt(f[12]));
		made.SetModifiers(f[13]);
		made.SetSSRNormPercent(StringToFloat(f[14]));
		SCOREMAN->AddScore(made, "rejudge");
		const auto it = SCOREMAN->GetScoresByKey().find(f[0]);
		if (it == SCOREMAN->GetScoresByKey().end())
			continue;
		auto& hs = *it->second;
		hs.GetReplay()->LoadInputDataFrom(at + "keys/");
		const auto p = Judge(hs);
		Report(f[0], &hs, p);
		judged += static_cast<int>(p.why == nullptr);
		hs.UnloadReplayData();
	}
	printf("%d plays, %d judged again\n", plays, judged);
	return WriteText(at + "report.csv", report);
}
} // namespace O2JamRecalc

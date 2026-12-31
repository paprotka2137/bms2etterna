#include "Etterna/Globals/global.h"
#include "KeyData.h"
#include "HighScore.h"
#include "ReplayConstantsAndTypes.h"
#include "Core/Misc/AppInfo.hpp"
#include "Core/Services/Locator.hpp"
#include "Etterna/Globals/IdleWork.h"
#include "RageUtil/Misc/RageTimer.h"
#include "Etterna/Actor/Gameplay/LifeMeterBar.h"
#include "Etterna/Models/Misc/PlayerOptions.h"
#include "Etterna/Models/Misc/Profile.h"
#include "Etterna/Models/Misc/TimingData.h"
#include "Etterna/Models/NoteData/NoteData.h"
#include "Etterna/Models/Songs/Song.h"
#include "Etterna/Models/StepsAndStyles/Steps.h"
#include "Etterna/Singletons/CryptManager.h"
#include "Etterna/Singletons/DownloadManager.h"
#include "Etterna/Singletons/GameManager.h"
#include "Etterna/Singletons/GameState.h"
#include "Etterna/Singletons/PrefsManager.h"
#include "Etterna/Singletons/ScoreManager.h"
#include "Etterna/Singletons/ScreenManager.h"
#include "Etterna/Singletons/SongManager.h"
#include "RageUtil/File/RageFile.h"
#include "RageUtil/File/RageFileManager.h"
#include "RageUtil/Utils/RageUtil.h"

#include <rapidjson/stringbuffer.h>
#include <rapidjson/writer.h>
#include <zlib.h>

#include <algorithm>
#include <cctype>
#include <chrono>
#include <deque>
#include <functional>
#include <future>
#include <set>
#include <sstream>
#include <unordered_map>
#include <vector>

namespace KeyData {
namespace {
constexpr float START_AFTER = 2.F; // seconds outside a song
constexpr int AT_ONCE = 4;		   // requests, one until the site takes one
constexpr int MAX_ERRORS = 3;		// in a row, then a break
constexpr float PAUSE = 600.F; // each one twice as long as the one before
constexpr float MAX_PAUSE = 14400.F;
constexpr size_t MAX_COPIES = 8; // of a chart, the site keeps as many
constexpr size_t MAX_FILE = 1000000; // and takes no bigger file

// score keys: plays whose keys go to the site, the new ones first, then plays
// for whose chart the site is asked if it wants the notes
std::deque<std::string> toSend, charts;
std::set<std::string> chartsAsked; // chart keys, one play each is enough
bool asked = false;
std::string account; // on the site
int accounts = 0;	 // answers from before a change of it don't count
float pause = PAUSE;
int inFlight = 0;
bool answers = false; // the site takes what is sent
float outside = 0.F;
float wait = 0.F;
int errors = 0;
int sent = 0, refused = 0;
float longest = 0.F, longestChart = 0.F; // for the log

struct Copy
{
	std::string sha, text, chartKey, scoreKey;
};
// the notes the site asked for
std::vector<Copy> wanted;

// plays whose files another thread is reading
struct Reading
{
	std::string scoreKey;
	std::future<std::string> keys; // base64, empty: nothing to send
};
std::deque<Reading> reading;

auto
Gzip(const std::string& in) -> std::string
{
	z_stream z{};
	if (deflateInit2(
		  &z, 9, Z_DEFLATED, 15 + 16, 9, Z_DEFAULT_STRATEGY) != Z_OK)
		return "";
	std::string out(deflateBound(&z, in.size()), '\0');
	z.next_in = reinterpret_cast<Bytef*>(const_cast<char*>(in.data()));
	z.avail_in = static_cast<uInt>(in.size());
	z.next_out = reinterpret_cast<Bytef*>(out.data());
	z.avail_out = static_cast<uInt>(out.size());
	const auto done = deflate(&z, Z_FINISH) == Z_STREAM_END;
	out.resize(done ? z.total_out : 0);
	deflateEnd(&z);
	return out;
}

auto
ReadFile(const std::string& path) -> std::string
{
	std::string data;
	RageFile f;
	if (!FILEMAN->IsAFile(path) || !f.Open(path))
		return "";
	if (f.Read(data) < 0)
		return "";
	return data;
}

// Every loaded copy of a chart: from an .ojn and converted from something else
// they have the same notes and chart key, but other rows and another offset,
// and a score only knows the key.
auto
Copies(const std::string& chartKey) -> std::vector<Copy>
{
	static std::unordered_multimap<std::string, Steps*> all;
	if (all.empty())
		for (auto* song : SONGMAN->GetAllSongs())
			for (auto* steps : song->GetAllSteps())
				all.emplace(steps->GetChartKey(), steps);
	std::vector<Copy> list;
	const auto range = all.equal_range(chartKey);
	for (auto it = range.first; it != range.second; ++it) {
		if (list.size() >= MAX_COPIES)
			break;
		const auto text = ChartText(it->second);
		if (it->second != GAMESTATE->m_pCurSteps.Get())
			it->second->Compress();
		if (text.empty())
			continue;
		const auto sha = BinaryToHex(CryptManager::GetSHA256ForString(text));
		if (std::none_of(list.begin(), list.end(), [&](const Copy& c) {
				return c.sha == sha;
			}))
			list.push_back({ sha, text, chartKey, "" });
	}
	return list;
}

// the modifiers that judging needs: rules, gauge, fail, lanes, long note mods
// and turns, but not speed, looks or noteskin
auto
JudgingMods(const HighScore& hs) -> std::string
{
	std::vector<std::string> mods;
	std::vector<std::string> kept;
	split(hs.GetModifiers(), ",", mods, true);
	for (auto mod : mods) {
		Trim(mod);
		auto s = make_lower(mod);
		// (the 2P side of a DP chart has its own lanes)
		if (s.rfind("p2", 0) == 0)
			s.erase(0, 2);
		const auto starts = [&](const char* p) { return s.rfind(p, 0) == 0; };
		const auto ends = [&](const std::string& e) {
			return s.size() >= e.size() &&
				   s.compare(s.size() - e.size(), e.size(), e) == 0;
		};
		const auto number = [&](const char* p) {
			const auto n = std::string(p).size();
			return starts(p) && s.size() > n &&
				   std::all_of(s.begin() + n, s.end(), [](unsigned char c) {
					   return std::isdigit(c) != 0;
				   });
		};
		static const std::set<std::string> names = {
			"o2jammode",  "o2jamhard",	"bmsmode",	   "bmsoff",
			"bmsrandom",  "bmsrrandom", "bmssrandom",  "bmshrandom",
			"bmscrandom", "bmsmirror",	"bmsflip",	   "autoplay",
			"gas",		  "practicemode"
		};
		PlayerOptions po;
		po.FromString(mod);
		const auto any = [](const auto& list) {
			return std::any_of(
			  std::begin(list), std::end(list), [](bool b) { return b; });
		};
		if (names.count(s) != 0 || number("colors") ||
			starts("gasmin") || starts("fail") || number("fln") ||
			number("sln") || number("lanes") || ends("gauge") ||
			ends("judge") || ends("xmusic") || any(po.m_bTurns) ||
			any(po.m_bTransforms))
			kept.push_back(mod);
	}
	return join(", ", kept);
}

// the play as the game has it: the site's own numbers can be judged on another
// rank, and say nothing about the seed
auto
Meta(const HighScore& hs) -> std::string
{
	rapidjson::StringBuffer out;
	rapidjson::Writer<rapidjson::StringBuffer> w(out);
	const auto str = [&](const char* k, const std::string& v) {
		w.Key(k);
		w.String(v.c_str());
	};
	const auto num = [&](const char* k, double v) {
		w.Key(k);
		w.Double(v);
	};
	const auto whole = [&](const char* k, int v) {
		w.Key(k);
		w.Int(v);
	};
	w.StartObject();
	whole("v", 1);
	str("datetime", hs.GetDateTime().GetString());
	num("rate", hs.GetMusicRate());
	str("modifiers", JudgingMods(hs));
	str("lane_order", hs.GetBMSLaneOrder());
	whole("seed", hs.GetStageSeed());
	str("grade", GradeToString(hs.GetWifeGrade()));
	num("wife", hs.GetWifeScore());
	num("ssrnorm", hs.GetSSRNormPercent());
	num("judge_scale", hs.GetJudgeScale());
	whole("w1", hs.GetTapNoteScore(TNS_W1));
	whole("w2", hs.GetTapNoteScore(TNS_W2));
	whole("w3", hs.GetTapNoteScore(TNS_W3));
	whole("w4", hs.GetTapNoteScore(TNS_W4));
	whole("w5", hs.GetTapNoteScore(TNS_W5));
	whole("miss", hs.GetTapNoteScore(TNS_Miss));
	whole("held", hs.GetHoldNoteScore(HNS_Held));
	whole("letgo", hs.GetHoldNoteScore(HNS_LetGo));
	whole("missedhold", hs.GetHoldNoteScore(HNS_Missed));
	whole("max_combo", static_cast<int>(hs.GetMaxCombo()));
	whole("o2jam_rules", hs.GetO2JamRules());
	whole("o2jam_recalc", hs.GetO2JamRecalc());
	const auto* steps = SONGMAN->GetStepsByChartkey(hs.GetChartKey());
	const auto* song = SONGMAN->GetSongByChartkey(hs.GetChartKey());
	if (steps != nullptr && song != nullptr) {
		std::string source;
		num("total", LifeMeterBar::GetBMSTotal(song, steps, source));
		num("rank", LifeMeterBar::GetBMSRank(song, steps, source));
		num("last_second", song->GetLastSecond());
	}
	str("client",
		std::string(Core::AppInfo::APP_VERSION) + " " + Core::AppInfo::GIT_HASH);
	w.EndObject();
	return out.GetString();
}

auto
FindScore(const std::string& scoreKey) -> const HighScore*
{
	const auto& byKey = SCOREMAN->GetScoresByKey();
	const auto it = byKey.find(scoreKey);
	return it == byKey.end() ? nullptr : it->second;
}

// true: the site dealt with it, for good or not at all
auto
Answered(long code, const std::string& body) -> bool
{
	if (code == 200 && body.rfind("OK", 0) == 0) {
		answers = true;
		errors = 0;
		pause = PAUSE;
		return true;
	}
	if ((code == 400 || code == 404) && body.rfind("ERR\t", 0) == 0) {
		answers = true;
		errors = 0;
		++refused;
		Locator::getLogger()->warn("Key data refused by the site: {}", body);
		return true;
	}
	answers = false;
	if (wait > 0.F)
		return false; // the others that were on their way
	if (code == 503 || (code >= 400 && code < 500)) {
		// turned off there, not logged in any more, too much, an older site
		wait = pause;
		pause = std::min(pause * 2.F, MAX_PAUSE);
		Locator::getLogger()->info(
		  "The site takes no key data now ({} {})", code, body);
	} else if (++errors >= MAX_ERRORS) {
		errors = 0;
		wait = pause;
		pause = std::min(pause * 2.F, MAX_PAUSE);
		Locator::getLogger()->info("Key data: no answer from the site ({})",
								   code);
	} else {
		wait = 1.F;
	}
	return false;
}

// done: the site dealt with it. failed: it has to be sent again.
void
Request(const std::string& path,
		const std::vector<std::pair<std::string, std::string>>& params,
		const std::function<void(const std::string&)>& done,
		const std::function<void()>& failed)
{
	++inFlight;
	DLMAN->BMSRankingRequest(
	  "POST",
	  path,
	  params,
	  [done, failed, who = accounts](long code, const std::string& body) {
		  --inFlight;
		  if (who != accounts)
			  return;
		  if (Answered(code, body))
			  done(body);
		  else
			  failed();
	  });
}

void
Queue(std::deque<std::string>& list, const std::string& sk, bool first = false)
{
	if (std::find(list.begin(), list.end(), sk) != list.end())
		return;
	if (first)
		list.push_front(sk);
	else
		list.push_back(sk);
}

void
Ask()
{
	asked = true;
	Request(
	  "/api/game/keymissing",
	  {},
	  [](const std::string& body) {
		  std::istringstream lines(body);
		  std::string line;
		  while (std::getline(lines, line)) {
			  // "C" and a score key: the site has the keys but not the chart,
			  // the game was closed in between
			  if (line.size() > 1 && line[0] == 'C')
				  Queue(charts, line.substr(1));
			  else if (line.size() > 1 && line[0] == 'S' &&
					   FILEMAN->IsAFile(INPUT_DATA_DIR + line + "z"))
				  Queue(toSend, line);
		  }
		  Locator::getLogger()->info("Key data: {} plays to send",
									 toSend.size());
	  },
	  [] { asked = false; });
}

// Everything of the next play that waits for the disk, on another thread. It
// only gets names of files: songs and scores can change meanwhile.
void
ReadNext()
{
	const auto sk = toSend.front();
	toSend.pop_front();
	const auto* hs = FindScore(sk);
	if (hs == nullptr)
		return;
	const auto* steps = SONGMAN->GetStepsByChartkey(hs->GetChartKey());
	const auto chart = steps != nullptr ? steps->GetFilename() : "";
	reading.push_back(
	  { sk, std::async(std::launch::async, [sk, chart]() -> std::string {
		   if (!chart.empty())
			   LifeMeterBar::ReadBMSFileValues(chart);
		   const auto data = ReadFile(INPUT_DATA_DIR + sk + "z");
		   if (data.empty() || data.size() > MAX_FILE)
			   return "";
		   return base64_encode(data);
	   }) });
}

auto
HaveRead() -> bool
{
	return !reading.empty() && reading.front().keys.wait_for(
								 std::chrono::seconds(0)) ==
								 std::future_status::ready;
}

void
SendKeys()
{
	const auto sk = reading.front().scoreKey;
	const auto keys = reading.front().keys.get();
	reading.pop_front();
	const auto* hs = FindScore(sk);
	if (hs == nullptr || keys.empty())
		return;
	Request(
	  "/api/game/keys",
	  { { "score_key", sk },
		{ "keys", keys },
		{ "meta", Meta(*hs) } },
	  [sk](const std::string& body) {
		  if (body.rfind("OK", 0) != 0)
			  return;
		  ++sent;
		  Queue(charts, sk);
	  },
	  [sk] { Queue(toSend, sk, true); });
}

// asks if the site wants the notes of a play's chart. Reads them, which is the
// long part of all this.
void
AskChart()
{
	const auto sk = charts.front();
	charts.pop_front();
	const auto* hs = FindScore(sk);
	if (hs == nullptr || chartsAsked.count(hs->GetChartKey()) != 0)
		return;
	const auto chartKey = hs->GetChartKey();
	auto copies = Copies(chartKey);
	if (copies.empty())
		return;
	for (auto& c : copies)
		c.scoreKey = sk;
	chartsAsked.insert(chartKey);
	std::string shas;
	for (const auto& c : copies)
		shas += (shas.empty() ? "" : ",") + c.sha;
	Request(
	  "/api/game/keys",
	  // (no keys: the site has them)
	  { { "score_key", sk }, { "charts", shas } },
	  [copies](const std::string& body) {
		  for (const auto& c : copies)
			  if (body.find("\nwant\t" + c.sha) != std::string::npos)
				  wanted.push_back(c);
	  },
	  [sk, chartKey] {
		  chartsAsked.erase(chartKey);
		  Queue(charts, sk, true);
	  });
}

void
SendChart()
{
	const auto copy = wanted.back();
	wanted.pop_back();
	Request(
	  "/api/game/keychart",
	  { { "chart_key", copy.chartKey },
		{ "score_key", copy.scoreKey },
		{ "data", base64_encode(Gzip(copy.text)) } },
	  [](const std::string& /*body*/) {},
	  [copy] { wanted.push_back(copy); });
}
} // namespace

auto
ChartText(Steps* steps) -> std::string
{
	auto* td = steps->GetTimingData();
	NoteData nd;
	steps->GetNoteData(nd);
	if (td == nullptr || nd.IsEmpty())
		return "";
	const auto& info = GAMEMAN->GetStepsTypeInfo(steps->m_StepsType);
	std::string out =
	  ssprintf("chart 1\nsteps %s %d\noffset %.9g\n",
			   info.szName,
			   nd.GetNumTracks(),
			   td->m_fBeat0OffsetInSeconds);
	const auto segment = [&](const char* name, int row, float value) {
		out += ssprintf("T %s %d %.9g\n", name, row, value);
	};
	for (const auto* s : td->GetTimingSegments(SEGMENT_BPM))
		segment("bps", s->GetRow(), static_cast<const BPMSegment*>(s)->GetBPS());
	for (const auto* s : td->GetTimingSegments(SEGMENT_STOP))
		segment(
		  "stop", s->GetRow(), static_cast<const StopSegment*>(s)->GetPause());
	for (const auto* s : td->GetTimingSegments(SEGMENT_DELAY))
		segment(
		  "delay", s->GetRow(), static_cast<const DelaySegment*>(s)->GetPause());
	// (these two in rows)
	for (const auto* s : td->GetTimingSegments(SEGMENT_WARP))
		segment("warp",
				s->GetRow(),
				static_cast<float>(
				  static_cast<const WarpSegment*>(s)->GetLengthRows()));
	for (const auto* s : td->GetTimingSegments(SEGMENT_FAKE))
		segment("fake",
				s->GetRow(),
				static_cast<float>(
				  static_cast<const FakeSegment*>(s)->GetLengthRows()));
	for (auto t = 0; t < nd.GetNumTracks(); ++t)
		for (auto it = nd.begin(t); it != nd.end(t); ++it) {
			const auto& tn = it->second;
			if (tn.type != TapNoteType_Empty)
				out += ssprintf("N %d %d %d %d %d\n",
								it->first,
								t,
								static_cast<int>(tn.type),
								static_cast<int>(tn.subType),
								tn.iDuration);
		}
	return out;
}

auto
ReadChart(const std::string& text, const std::string& chartKey)
  -> std::unique_ptr<Steps>
{
	std::istringstream lines(text);
	std::string line, word, type;
	auto tracks = 0;
	auto offset = 0.F;
	if (!std::getline(lines, line) || line != "chart 1" ||
		!(lines >> word >> type >> tracks) || word != "steps" ||
		!(lines >> word >> offset) || word != "offset")
		return nullptr;
	const auto stepsType = GAMEMAN->StringToStepsType(type);
	if (stepsType == StepsType_Invalid ||
		GAMEMAN->GetStepsTypeInfo(stepsType).iNumTracks != tracks)
		return nullptr;
	auto steps = std::make_unique<Steps>(nullptr);
	steps->m_StepsType = stepsType;
	steps->m_StepsTypeStr = type;
	auto& td = steps->m_Timing;
	td.m_fBeat0OffsetInSeconds = offset;
	NoteData nd;
	nd.SetNumTracks(tracks);
	while (lines >> word) {
		if (word == "T") {
			auto row = 0;
			auto v = 0.F;
			if (!(lines >> type >> row >> v))
				return nullptr;
			if (type == "bps") {
				BPMSegment s(row, 60.F);
				s.SetBPS(v);
				td.AddSegment(s);
			} else if (type == "stop") {
				td.AddSegment(StopSegment(row, v));
			} else if (type == "delay") {
				td.AddSegment(DelaySegment(row, v));
			} else if (type == "warp") {
				td.AddSegment(WarpSegment(row, static_cast<int>(v)));
			} else if (type == "fake") {
				td.AddSegment(FakeSegment(row, static_cast<int>(v)));
			}
		} else if (word == "N") {
			int row = 0, lane = 0, noteType = 0, subType = 0, length = 0;
			if (!(lines >> row >> lane >> noteType >> subType >> length) ||
				lane < 0 || lane >= tracks || row < 0)
				return nullptr;
			TapNote tn;
			tn.type = static_cast<TapNoteType>(noteType);
			tn.subType = static_cast<TapNoteSubType>(subType);
			tn.iDuration = length;
			nd.SetTapNote(lane, row, tn);
		} else {
			return nullptr;
		}
	}
	if (nd.IsEmpty() || td.empty())
		return nullptr;
	steps->SetNoteData(nd);
	steps->SetChartKey(chartKey);
	return steps;
}

void
ScoreSent(const std::string& scoreKey)
{
	if (PREFSMAN->BMSSendKeyData)
		Queue(toSend, scoreKey, true);
}

void
Stop()
{
	reading.clear(); // waits for them
}

void
Update(float fDeltaTime)
{
	if (!PREFSMAN->BMSSendKeyData)
		return;
	if (DLMAN->InGameplay() || SCREENMAN->GetTopScreen() == nullptr) {
		outside = 0.F;
		return;
	}
	outside += fDeltaTime;
	wait -= fDeltaTime;
	if (account != DLMAN->BMSLoginName()) {
		account = DLMAN->BMSLoginName();
		++accounts;
		asked = answers = false;
		wait = 0.F;
		pause = PAUSE;
		toSend.clear();
		reading.clear();
		charts.clear();
		chartsAsked.clear();
		wanted.clear();
	}
	if (outside < START_AFTER || wait > 0.F || !DLMAN->BMSLoggedIn())
		return;
	const auto most = answers ? AT_ONCE : 1;
	if (!toSend.empty() && static_cast<int>(reading.size()) < most)
		ReadNext();
	if (inFlight >= most)
		return;
	RageTimer timer;
	if (!asked) {
		Ask();
	} else if (!reading.empty() || !toSend.empty()) {
		if (!HaveRead())
			return;
		timer.Touch();
		SendKeys();
		const auto took = timer.GetDeltaTime();
		longest = std::max(longest, took);
	} else if (!wanted.empty() || !charts.empty()) {
		// (long enough to be felt, so only when nobody moves in the menu)
		if (!IdleWork::MayWork())
			return;
		if (!wanted.empty())
			SendChart();
		else
			AskChart();
		const auto took = timer.GetDeltaTime();
		longestChart = std::max(longestChart, took);
		IdleWork::Worked(took);
	} else if (inFlight == 0 && sent + refused > 0) {
		Locator::getLogger()->info(
		  "Key data: {} plays sent, {} refused (longest step {:.1f} ms, with "
		  "notes {:.1f} ms)",
		  sent,
		  refused,
		  longest * 1000.F,
		  longestChart * 1000.F);
		sent = refused = 0;
		longest = longestChart = 0.F;
	}
}
} // namespace KeyData

#include "Etterna/Globals/global.h"
#include "RageUtil/File/RageFileManager.h"
#include "Core/Services/Locator.hpp"
#include "RageUtil/Utils/RageUtil.h"
#include "RageUtil/Misc/RageThreads.h"
#include "Etterna/Models/NoteData/NoteData.h"
#include "Etterna/Singletons/GameManager.h"
#include "Etterna/Models/Songs/Song.h"
#include "SongCacheIndex.h"
#include "arch/LoadingWindow/LoadingWindow.h"
#include "Etterna/Globals/SpecialFiles.h"
#include "Etterna/Models/Misc/CommonMetrics.h"
#include "Etterna/Models/StepsAndStyles/Steps.h"
#include "Etterna/Models/NoteLoaders/NotesLoaderSSC.h"
#include "Etterna/Models/NoteWriters/NotesWriterSSC.h"
#include <SQLiteCpp/SQLiteCpp.h>
#include <SQLiteCpp/Column.h>
#include "sqlite3.h"
#include "Etterna/Models/BMS/BMSClearCalc.h"
#include "Etterna/Models/BMS/DPClearCalc.h"
#include "Etterna/Models/BMS/O2JamCalc.h"
#include "Etterna/Actor/Gameplay/LifeMeterBar.h"
#include <mutex>

#include <algorithm>
#include <atomic>
#include <limits>
#include <memory>
#include <thread>
#include <unordered_map>
#include <algorithm>
#include <numeric>

/*
 * A quick explanation of song cache hashes: Each song has two hashes; a hash of
 * the song path, and a hash of the song directory.  The former is
 * Song::GetCacheFilePath; it stays the same if the contents of the directory
 * change.  The latter is GetHashForDirectory(m_sSongDir), and changes on each
 * modification.
 *
 * The file hash is used as the cache filename.  We don't want to use the
 * directory hash: if we do that, then we'll write a new cache file every time
 * the song changes, and they'll accumulate or we'll have to be careful to
 * delete them.
 *
 * The directory hash is stored in here, indexed by the song path, and used to
 * determine if a song has changed.
 *
 * Another advantage of this system is that we can load songs from cache given
 * only their path; we don't have to actually look in the directory (to find out
 * the directory hash) in order to find the cache file.
 */
const std::string CACHE_DB = SpecialFiles::CACHE_DIR + "cache.db";
// 249: res extensa keeps the O2Jam level in BMSCLEAR (read from the song
// files, so every song is read once again)
// 250: res extensa key modes (bm-double7, pnm-nine, osu 9K/10K load into kb7)
// 251: the cached notes of charts with 8 or more columns have their 8th column
// (NoteData::SerializeNoteData2 lost most of it). A 250 cache keeps all its
// other songs, only the ones with such charts are read again
// 252: songs were cached by several loading threads at once, so a chart could
// get the row id of another thread's song or timing (CacheSong locks now). A
// 250 or 251 cache keeps its other songs, only the mixed-up ones (and on 250
// the ones with 8 or more columns) are read again (DropSongsToReadAgain)
// 253: an O2Jam chart can have its own music file (a bank with a backing
// track for each difficulty). An older cache keeps its other songs, only the
// O2Jam ones are read again
const unsigned int CACHE_DB_VERSION = 253;
const unsigned int CACHE_DB_VERSION_LOST_COLUMN = 250;
const unsigned int CACHE_DB_VERSION_UNLOCKED = 251;
const unsigned int CACHE_DB_VERSION_OJN_MUSIC = 252;

// The BMS clear calc's numbers (steps.BMSCLEAR, see BMSClearCalc.h). Charts
// loaded from the cache with numbers of another calc version are worked out
// again from their cached notes while the cache loads; the new numbers are
// written back once loading is done (FlushBMSClear), not while the songs
// table is being read.
namespace {
std::mutex bmsPendingMutex;
// a row of the steps table, its chart (the row can be another chart's by the time it's written) and
// the numbers
struct PendingClear
{
	int64_t row;
	std::string chartKey;
	std::string numbers;
};
std::vector<PendingClear> bmsPending;
// song folder -> DATEADDED of the songs DropSongsToReadAgain took out of the cache, so
// reading them again doesn't make them new. Only written while the db opens.
std::unordered_map<std::string, std::string> keptDates;

auto
BMSTotalOf(Steps* steps) -> float
{
	std::string source;
	return LifeMeterBar::GetBMSTotal(steps->m_pSong, steps, source);
}

auto
IsBMSClearSteps(const Steps* steps) -> bool
{
	return steps->m_StepsType == StepsType_kb7_single ||
		   DPClearCalc::IsDPSteps(steps);
}
// res extensa: a DP 14K chart gets the DP calc (DPClearCalc.h), a 7k chart the BMS clear calc
auto
ClearCalcCurrent(const Steps* steps) -> bool
{
	const auto dp = DPClearCalc::IsDPSteps(steps);
	return steps->bmsClear.dp == dp &&
		   steps->bmsClear.version ==
			 (dp ? DPClearCalc::Version() : BMSClearCalc::Version());
}
auto
ClearCalcOf(const Steps* steps, const std::vector<NoteInfo>& rows, float total)
  -> BMSClearResult
{
	if (DPClearCalc::IsDPSteps(steps))
		return DPClearCalc::Compute(rows, total);
	return BMSClearCalc::Compute(rows, total);
}
// the numbers the cache keeps with a chart, when they aren't there yet or are
// of another calc version
void
UpdateClearCalc(Steps* steps, const NoteData& nd, const std::vector<NoteInfo>& rows)
{
	// the BMS clear calc, from the same notes the cache keeps
	if (IsBMSClearSteps(steps) && !ClearCalcCurrent(steps))
		steps->bmsClear = ClearCalcOf(steps, rows, BMSTotalOf(steps));
	// the O2Jam level from the full notes (long note ends too), which are
	// only here while the song file is read
	if (steps->m_StepsType == StepsType_kb7_single &&
		steps->bmsClear.version != 0 &&
		steps->bmsClear.o2Version != O2JamCalc::Version()) {
		steps->bmsClear.o2Level = O2JamCalc::Level(nd, steps->GetTimingData(), 1.F);
		steps->bmsClear.o2Version = O2JamCalc::Version();
	}
}
} // namespace

void
SongCacheIndex::FlushBMSClear() const
{
	std::vector<PendingClear> todo;
	{
		std::lock_guard<std::mutex> lk(bmsPendingMutex);
		todo.swap(bmsPending);
	}
	if (todo.empty() || db == nullptr)
		return;
	// Keep up to 65536 changed pages (256 MB) in memory until the save is done. Otherwise sqlite writes
	// them out each time its small page cache fills up, and waits for the disk every time (over 100
	// times after a calc update), which takes many seconds when the disk is busy. (A number, because
	// OFF does nothing while a transaction is open, like the one StepMania.cpp starts.)
	sqlite3_exec(db->getHandle(), "PRAGMA cache_spill=65536", nullptr, nullptr, nullptr);
	try {
		db->exec("SAVEPOINT bmsclear");
		SQLite::Statement up(*db, "UPDATE steps SET BMSCLEAR=? WHERE id=? AND CHARTKEY=?");
		for (const auto& t : todo) {
			up.bind(1, t.numbers);
			up.bind(2, t.row);
			up.bind(3, t.chartKey);
			up.exec();
			up.reset();
		}
		db->exec("RELEASE bmsclear");
		Locator::getLogger()->info("BMS clear calc: saved {} charts to the cache",
								   todo.size());
	} catch (std::exception& e) {
		Locator::getLogger()->warn("BMS clear calc: saving to the cache failed: {}",
								   e.what());
		try {
			db->exec("ROLLBACK TO bmsclear");
			db->exec("RELEASE bmsclear");
		} catch (std::exception&) {
		}
	}
	sqlite3_exec(db->getHandle(), "PRAGMA cache_spill=1", nullptr, nullptr, nullptr);
}

void
SongCacheIndex::SaveBMSClear(const Steps* steps) const
{
	// (numbers of version 0 aren't kept, ToString has nothing for them)
	if (steps->bmsClear.cacheRow < 0 || steps->bmsClear.version == 0)
		return;
	size_t waiting;
	{
		std::lock_guard<std::mutex> lk(bmsPendingMutex);
		bmsPending.push_back({ steps->bmsClear.cacheRow,
							   steps->GetChartKey(),
							   BMSClearCalc::ToString(steps->bmsClear) });
		waiting = bmsPending.size();
	}
	if (waiting >= 200)
		FlushBMSClear();
}

SongCacheIndex* SONGINDEX; // global and accessible from anywhere in our program

std::string
SongCacheIndex::GetCacheFilePath(const std::string& sGroup,
								 const std::string& sPath)
{
	/* Don't use GetHashForFile, since we don't want to spend time
	 * checking the file size and date. */
	std::string s;

	if (sPath.size() > 2 && sPath[0] == '/' && sPath[sPath.size() - 1] == '/')
		s.assign(sPath, 1, sPath.size() - 2);
	else if (sPath.size() > 1 && sPath[0] == '/')
		s.assign(sPath, 1, sPath.size() - 1);
	else
		s = sPath;
	/* Change slashes and invalid utf-8 characters to _.
	 * http://en.wikipedia.org/wiki/UTF-8
	 * Mac OS X doesn't support precomposed unicode characters in files names
	 * and so we should probably replace them with combining diacritics.
	 * XXX How do we do this and is it even worth it? */
	const auto* invalid =
	  "/\xc0\xc1\xfe\xff\xf8\xf9\xfa\xfb\xfc\xfd\xf5\xf6\xf7";
	for (auto pos = s.find_first_of(invalid); pos != std::string::npos;
		 pos = s.find_first_of(invalid, pos))
		s[pos] = '_';
	// CACHE_DIR ends with a /.
	return ssprintf(
	  "%s%s/%s", SpecialFiles::CACHE_DIR.c_str(), sGroup.c_str(), s.c_str());
}

SongCacheIndex::SongCacheIndex()
{
	// Should prevent crashes when /Cache/ doesnt exist
	if (!FILEMAN->IsADirectory(SpecialFiles::CACHE_DIR))
		FILEMAN->CreateDir(SpecialFiles::CACHE_DIR);
	DBEmpty = !OpenDB();
	delay_save_cache = false;
}

int64_t
SongCacheIndex::InsertStepsTimingData(const TimingData& timing) const
{
	SQLite::Statement insertTimingData(*db,
									   "INSERT INTO timingdatas VALUES (NULL, "
									   "?, ?, ?, "
									   "?, ?, ?, ?, "
									   "?, ?, ?, ?, ?)");
	/*SQLite::Statement insertTimingData(*db, "INSERT INTO timingdatas VALUES
	   (NULL, " "OFFSET=?, BPMS=?, STOPS=?, " "DELAYS=?, WARPS=?,
	   TIMESIGNATURESEGMENT=?, TICKCOUNTS=?, " "COMBOS=?, SPEEDS=?, SCROLLS=?,
	   FAKES=?, LABELS=?)");*/
	int timingDataIndex = 1;
	insertTimingData.bind(timingDataIndex++, timing.m_fBeat0OffsetInSeconds);
	{
		auto const& segs = timing.GetTimingSegments(SEGMENT_BPM);
		std::string bpms;
		if (!segs.empty()) {
			for (auto&& seg : segs) {
				const BPMSegment* segment = ToBPM(seg);
				bpms.append(ssprintf("%.6f=%.6f,",
									 NoteRowToBeat(segment->GetRow()),
									 segment->GetBPM()));
			}
			bpms = bpms.substr(0, bpms.size() - 1); // Remove trailing ','
		}
		insertTimingData.bind(timingDataIndex++, bpms);
	}
	{
		auto const& segs = timing.GetTimingSegments(SEGMENT_STOP);
		std::string stops;
		if (!segs.empty()) {
			for (auto&& seg : segs) {
				const StopSegment* segment = ToStop(seg);
				stops.append(ssprintf("%.6f=%.6f,",
									  NoteRowToBeat(segment->GetRow()),
									  segment->GetPause()));
			}
			stops = stops.substr(0, stops.size() - 1); // Remove trailing ','

		}
		insertTimingData.bind(timingDataIndex++, stops);
	}
	{
		auto const& segs = timing.GetTimingSegments(SEGMENT_DELAY);
		std::string delays;
		if (!segs.empty()) {
			for (auto&& seg : segs) {
				const DelaySegment* segment = ToDelay(seg);
				delays.append(ssprintf("%.6f=%.6f,",
									   NoteRowToBeat(segment->GetRow()),
									   segment->GetPause()));
			}
			delays = delays.substr(0, delays.size() - 1); // Remove trailing ','

		}
		insertTimingData.bind(timingDataIndex++, delays);
	}
	{
		auto const& segs = timing.GetTimingSegments(SEGMENT_WARP);
		std::string warps;
		if (!segs.empty()) {
			for (auto&& seg : segs) {
				const WarpSegment* segment = ToWarp(seg);
				warps.append(ssprintf("%.6f=%.6f,",
									  NoteRowToBeat(segment->GetRow()),
									  segment->GetLength()));
			}
			warps = warps.substr(0, warps.size() - 1); // Remove trailing ','

		}
		insertTimingData.bind(timingDataIndex++, warps);
	}
	{
		auto const& segs = timing.GetTimingSegments(SEGMENT_TIME_SIG);
		std::string timesigs;
		if (!segs.empty()) {
			for (auto&& seg : segs) {
				const TimeSignatureSegment* segment = ToTimeSignature(seg);
				timesigs.append(ssprintf("%.6f=%d=%d,",
										 NoteRowToBeat(segment->GetRow()),
										 segment->GetNum(),
										 segment->GetDen()));
			}
			timesigs =
			  timesigs.substr(0, timesigs.size() - 1); // Remove trailing ','

		}
		insertTimingData.bind(timingDataIndex++, timesigs);
	}
	{
		auto const& segs = timing.GetTimingSegments(SEGMENT_TICKCOUNT);
		std::string ticks;
		if (!segs.empty()) {
			for (auto&& seg : segs) {
				const TickcountSegment* segment = ToTickcount(seg);
				ticks.append(ssprintf("%.6f=%d,",
									  NoteRowToBeat(segment->GetRow()),
									  segment->GetTicks()));
			}
			ticks = ticks.substr(0, ticks.size() - 1); // Remove trailing ','

		}
		insertTimingData.bind(timingDataIndex++, ticks);
	}
	{
		auto const& segs = timing.GetTimingSegments(SEGMENT_COMBO);
		std::string combos;
		if (!segs.empty()) {
			for (auto&& seg : segs) {
				const ComboSegment* segment = ToCombo(seg);
				if (segment->GetCombo() == segment->GetMissCombo()) {
					combos.append(ssprintf("%.6f=%d,",
										   NoteRowToBeat(segment->GetRow()),
										   segment->GetCombo()));
				} else {
					combos.append(ssprintf("%.6f=%d=%d,",
										   NoteRowToBeat(segment->GetRow()),
										   segment->GetCombo(),
										   segment->GetMissCombo()));
				}
			}
			combos = combos.substr(0, combos.size() - 1); // Remove trailing ','

		}
		insertTimingData.bind(timingDataIndex++, combos);
	}
	{
		auto const& segs = timing.GetTimingSegments(SEGMENT_SPEED);
		std::string speeds;
		if (!segs.empty()) {
			for (auto&& seg : segs) {
				const SpeedSegment* segment = ToSpeed(seg);
				speeds.append(ssprintf("%.6f=%.6f=%.6f=%hd,",
									   NoteRowToBeat(segment->GetRow()),
									   segment->GetRatio(),
									   segment->GetDelay(),
									   segment->GetUnit()));
			}
			speeds = speeds.substr(0, speeds.size() - 1); // Remove trailing ','

		}
		insertTimingData.bind(timingDataIndex++, speeds);
	}
	{
		auto const& segs = timing.GetTimingSegments(SEGMENT_SCROLL);
		std::string scrolls;
		if (!segs.empty()) {
			for (auto&& seg : segs) {
				const ScrollSegment* segment = ToScroll(seg);
				scrolls.append(ssprintf("%.6f=%.6f,",
										NoteRowToBeat(segment->GetRow()),
										segment->GetRatio()));
			}
			scrolls =
			  scrolls.substr(0, scrolls.size() - 1); // Remove trailing ','

		}
		insertTimingData.bind(timingDataIndex++, scrolls);
	}
	{
		auto const& segs = timing.GetTimingSegments(SEGMENT_LABEL);
		std::string labels;
		if (!segs.empty()) {
			for (auto&& seg : segs) {
				const LabelSegment* segment = ToLabel(seg);
				if (!segment->GetLabel().empty()) {
					labels.append(ssprintf("%.6f=%s,",
										   NoteRowToBeat(segment->GetRow()),
										   segment->GetLabel().c_str()));
				}
			}
			labels = labels.substr(0, labels.size() - 1); // Remove trailing ','

		}
		insertTimingData.bind(timingDataIndex++, labels);
	}
	try {
		insertTimingData.exec();
	} catch (std::exception& e) {
		Locator::getLogger()->warn("Failed to execute statement to insert TimingData from Cache: {}", e.what());
	}
	return sqlite3_last_insert_rowid(db->getHandle());
}

int64_t
SongCacheIndex::InsertSteps(Steps* pSteps, int64_t songID) const
{
	SQLite::Statement insertSteps(*db,
								  "INSERT INTO steps VALUES (NULL, "
								  "?, ?, ?, ?, ?, "
								  "?, ?, ?, "
								  "?, ?, ?, "
								  "?, ?, ?, ?, ?, ?, ?, ?, ?)");
	std::vector<std::string> lines;
	auto stepsIndex = 1;
	insertSteps.bind(stepsIndex++, pSteps->GetChartName());
	insertSteps.bind(stepsIndex++, pSteps->m_StepsTypeStr);
	insertSteps.bind(stepsIndex++, pSteps->GetDescription());
	insertSteps.bind(stepsIndex++, pSteps->GetChartStyle());
	insertSteps.bind(stepsIndex++, pSteps->GetDifficulty());
	insertSteps.bind(stepsIndex++, pSteps->GetMeter());

	const auto o = pSteps->GetAllMSD();
	insertSteps.bind(stepsIndex++, NotesWriterSSC::MSDToString(o));

	insertSteps.bind(stepsIndex++,
					 SmEscape(pSteps->GetChartKey()).c_str()); // chartkey

	insertSteps.bind(stepsIndex++, pSteps->GetMusicFile()); // musicfile

	std::vector<std::string> asRadarValues;
	const auto& rv = pSteps->GetRadarValues();
	FOREACH_ENUM(RadarCategory, rc)
	asRadarValues.emplace_back(ssprintf("%i", rv[rc]));
	insertSteps.bind(stepsIndex++, join(",", asRadarValues).c_str());

	insertSteps.bind(stepsIndex++, pSteps->GetCredit());

	// If the Steps TimingData is not empty, then they have their own
	// timing.  Write out the corresponding tags.
	if (pSteps->m_Timing.empty()) {
		insertSteps.bind(stepsIndex++);
	} else {
		const auto timingDataID = InsertStepsTimingData(pSteps->m_Timing);
		insertSteps.bind(stepsIndex++, timingDataID);
	}

	switch (pSteps->GetDisplayBPM()) {
		case DISPLAY_BPM_ACTUAL:
			insertSteps.bind(stepsIndex++);
			insertSteps.bind(stepsIndex++);
			break;
		case DISPLAY_BPM_SPECIFIED: {
			insertSteps.bind(stepsIndex++, pSteps->GetMinBPM());
			insertSteps.bind(stepsIndex++, pSteps->GetMaxBPM());
			break;
		}
		case DISPLAY_BPM_RANDOM:
			insertSteps.bind(stepsIndex++);
			insertSteps.bind(stepsIndex++, 0.0);
			break;
		default:
			insertSteps.bind(stepsIndex++);
			insertSteps.bind(stepsIndex++);
			break;
	}
	insertSteps.bind(stepsIndex++, pSteps->firstsecond);
	insertSteps.bind(stepsIndex++, pSteps->lastsecond);
	insertSteps.bind(stepsIndex++, pSteps->GetFilename().c_str());
	auto* td = pSteps->GetTimingData();
	NoteData nd;
	pSteps->GetNoteData(nd);
	auto serializednd = nd.SerializeNoteData2(td);
	insertSteps.bind(stepsIndex++,
					 serializednd.data(),
					 static_cast<int>(serializednd.size() * sizeof(NoteInfo)));
	insertSteps.bind(stepsIndex++, static_cast<int64_t>(songID));
	// (nothing left to do here when CacheSong has already done it)
	UpdateClearCalc(pSteps, nd, serializednd);
	insertSteps.bind(stepsIndex++, BMSClearCalc::ToString(pSteps->bmsClear));
	try {
		insertSteps.exec();
	} catch (std::exception& e) {
		Locator::getLogger()->warn("Failed to execute statement to insert Steps from Cache: {}", e.what());
	}
	return sqlite3_last_insert_rowid(db->getHandle());
}
/*	Save a song to the cache db*/
bool
SongCacheIndex::CacheSong(Song& song, const std::string& dir) const
{
	Locator::getLogger()->debug("Caching song {}", dir);
	// the calcs take most of the time here, so they run before the lock: the
	// other loading threads would wait for them
	for (auto* steps : song.GetStepsToSave()) {
		if (steps->m_StepsType >= NUM_StepsType || steps->GetChartKey().empty())
			continue;
		NoteData nd;
		steps->GetNoteData(nd);
		UpdateClearCalc(steps, nd, nd.SerializeNoteData2(steps->GetTimingData()));
	}
	// songs read from disk are cached by several loading threads at once: the
	// song, timing and steps rows of one song are written together, else
	// sqlite3_last_insert_rowid can give the row of another thread's insert
	static std::mutex cacheSongMutex;
	std::lock_guard<std::mutex> lk(cacheSongMutex);
	DeleteSongFromDBByDir(dir);
	const auto kept = keptDates.find(dir);
	if (kept != keptDates.end()) {
		DateTime d;
		if (d.FromString(kept->second))
			song.dateAdded = d;
	}
	try {
		SQLite::Statement insertSong(*db,
									 "INSERT INTO songs VALUES (NULL, "
									 "?, ?, ?, ?, ?, "
									 "?, ?, ?, "
									 "?, ?, ?, ?, "
									 "?, ?, ?, ?, "
									 "?, ?, ?, ?, ?, "
									 "?, ?, ?, ?, "
									 "?, ?, ?, ?, ?, ?, "
									 "?, ?, ?, ?, "
									 "?, ?, ?, ?, "
									 "?, ?, ?, "
									 "?, ?, ?, "
									 "?, ?, ?, ?, ?, ?, "
									 "?, ?, ?, ?, "
									 "?, ?, ?, ?, "
									 "?, ?, ?)");
		int index = 1;
		insertSong.bind(index++, STEPFILE_VERSION_NUMBER);
		insertSong.bind(index++, song.m_sMainTitle);
		insertSong.bind(index++, song.m_sSubTitle);
		insertSong.bind(index++, song.m_sArtist);
		insertSong.bind(index++, song.m_sMainTitleTranslit);
		insertSong.bind(index++, song.m_sSubTitleTranslit);
		insertSong.bind(index++, song.m_sArtistTranslit);
		insertSong.bind(index++, song.m_sGenre);
		insertSong.bind(index++, song.m_sOrigin);
		insertSong.bind(index++, song.m_sCredit);
		insertSong.bind(index++, song.m_sBannerFile);
		insertSong.bind(index++, song.m_sBackgroundFile);
		insertSong.bind(index++, song.m_sPreviewVidFile);
		insertSong.bind(index++, song.m_sJacketFile);
		insertSong.bind(index++, song.m_sCDFile);
		insertSong.bind(index++, song.m_sDiscFile);
		insertSong.bind(index++, song.m_sLyricsFile);
		insertSong.bind(index++, song.m_sCDTitleFile);
		insertSong.bind(index++, song.m_sMusicFile);
		insertSong.bind(index++, song.m_PreviewFile);
		auto vs = song.GetInstrumentTracksToVectorString();
		if (!vs.empty()) {
			auto s = join(",", vs);
			insertSong.bind(index++, s);
		} else {
			insertSong.bind(index++);
		}
		insertSong.bind(index++, song.m_SongTiming.m_fBeat0OffsetInSeconds);
		insertSong.bind(index++, song.m_fMusicSampleStartSeconds);
		insertSong.bind(index++, song.m_fMusicSampleLengthSeconds);
		// Selectable should be stored as int
		switch (song.m_SelectionDisplay) {
			default:
				ASSERT_M(0,
						 "An invalid selectable value was found for this "
						 "song!"); // fall through
			case Song::SHOW_ALWAYS:
				insertSong.bind(index++, 0);
				break;
			case Song::SHOW_NEVER:
				insertSong.bind(index++, 1);
				break;
		}

		switch (song.m_DisplayBPMType) {
			case DISPLAY_BPM_ACTUAL:
				// write nothing(Both nulls)
				insertSong.bind(index++);
				insertSong.bind(index++);
				break;
			case DISPLAY_BPM_SPECIFIED:
				insertSong.bind(index++, song.m_fSpecifiedBPMMin);
				insertSong.bind(index++, song.m_fSpecifiedBPMMax);
				break;
			case DISPLAY_BPM_RANDOM:
				// Write only one as null
				insertSong.bind(index++);
				insertSong.bind(index++, 0.0);
				break;
			default:
				insertSong.bind(index++);
				insertSong.bind(index++);
				break;
		}
		insertSong.bind(
		  index++,
		  join(",\r\n", song.m_SongTiming.ToVectorString(SEGMENT_BPM, 3)));
		insertSong.bind(
		  index++,
		  join(",\r\n", song.m_SongTiming.ToVectorString(SEGMENT_STOP, 3)));
		insertSong.bind(
		  index++,
		  join(",\r\n", song.m_SongTiming.ToVectorString(SEGMENT_DELAY, 3)));
		insertSong.bind(
		  index++,
		  join(",\r\n", song.m_SongTiming.ToVectorString(SEGMENT_WARP, 3)));
		insertSong.bind(
		  index++,
		  join(",\r\n", song.m_SongTiming.ToVectorString(SEGMENT_TIME_SIG, 3)));
		insertSong.bind(
		  index++,
		  join(",\r\n",
			   song.m_SongTiming.ToVectorString(SEGMENT_TICKCOUNT, 3)));
		insertSong.bind(
		  index++,
		  join(",\r\n", song.m_SongTiming.ToVectorString(SEGMENT_COMBO, 3)));
		insertSong.bind(
		  index++,
		  join(",\r\n", song.m_SongTiming.ToVectorString(SEGMENT_SPEED, 3)));
		insertSong.bind(
		  index++,
		  join(",\r\n", song.m_SongTiming.ToVectorString(SEGMENT_SCROLL, 3)));
		insertSong.bind(
		  index++,
		  join(",\r\n", song.m_SongTiming.ToVectorString(SEGMENT_FAKE, 3)));
		insertSong.bind(
		  index++,
		  join(",\r\n", song.m_SongTiming.ToVectorString(SEGMENT_LABEL, 3)));
		if (song.GetSpecifiedLastSecond() > 0) {
			insertSong.bind(index++, song.GetSpecifiedLastSecond());
		} else {
			insertSong.bind(index++);
		}
		/* Theres only 2 background layers
		// @brief The different background layers available.
		enum BackgroundLayer
		{
			BACKGROUND_LAYER_1,
			BACKGROUND_LAYER_2,
			//BACKGROUND_LAYER_3, // StepCollection get
			NUM_BackgroundLayer,
			BACKGROUND_LAYER_Invalid
		}; */
		FOREACH_BackgroundLayer(b)
		{
			std::string bgchanges;
			if (song.GetBackgroundChanges(b).empty()) {
				insertSong.bind(index++);
				continue; // skip
			}
			for (auto& bgc : song.GetBackgroundChanges(b)) {
				bgchanges.append(bgc.ToString() + ",");
			}

			/* If there's an animation plan at all, add a dummy "-nosongbg-" tag
			 * to indicate that this file doesn't want a song BG entry added at
			 * the end. See SSCLoader::TidyUpData. This tag will be removed on
			 * load. Add it at a very high beat, so it won't cause problems if
			 * loaded in older versions. */
			if (b == 0 && !song.GetBackgroundChanges(b).empty()) {
				bgchanges.append("99999=-nosongbg-=1.000=0=0=0");
			}
			insertSong.bind(index++, bgchanges);
		}

		if (!song.GetForegroundChanges().empty()) {
			std::string fgchanges;
			for (auto const& bgc : song.GetForegroundChanges()) {
				fgchanges.append(bgc.ToString() + ",");
			}
			insertSong.bind(index++, fgchanges);
		} else {
			insertSong.bind(index++);
		}

		if (!song.m_vsKeysoundFile.empty()) {
			std::string keysounds;
			for (unsigned i = 0; i < song.m_vsKeysoundFile.size(); i++) {
				keysounds.append(song.m_vsKeysoundFile[i]);
				if (i != song.m_vsKeysoundFile.size() - 1) {
					keysounds.append(",");
				}
			}
			insertSong.bind(index++, keysounds);
		} else {
			insertSong.bind(index++);
		}
		insertSong.bind(index++, song.GetFirstSecond());
		insertSong.bind(index++, song.GetLastSecond());
		insertSong.bind(index++, song.m_sSongFileName.c_str());
		insertSong.bind(index++, static_cast<int>(song.m_bHasMusic));
		insertSong.bind(index++, static_cast<int>(song.m_bHasBanner));
		insertSong.bind(index++, song.m_fMusicLengthSeconds);
		insertSong.bind(index++, GetHashForDirectory(song.GetSongDir()));
		insertSong.bind(index++, song.GetSongDir());

		insertSong.bind(index++, song.m_sMusicPath);
		insertSong.bind(index++, song.m_PreviewPath);
		insertSong.bind(index++, song.m_sBannerPath);
		insertSong.bind(index++, song.m_sJacketPath);
		insertSong.bind(index++, song.m_sCDPath);
		insertSong.bind(index++, song.m_sDiscPath);
		insertSong.bind(index++, song.m_sLyricsPath);
		insertSong.bind(index++, song.m_sBackgroundPath);
		insertSong.bind(index++, song.m_sCDTitlePath);
		insertSong.bind(index++, song.m_sPreviewVidPath);
		insertSong.bind(index++, song.GetDateAdded().GetString());

		insertSong.exec();
		auto songID = sqlite3_last_insert_rowid(db->getHandle());
		auto vpStepsToSave = song.GetStepsToSave();
		for (auto* steps : vpStepsToSave) {
			if (steps->m_StepsType >= NUM_StepsType) {
				Locator::getLogger()->info("Not caching unrecognized stepstype in file {}",
						  dir.c_str());
				continue;
			}
			if (steps->GetChartKey().empty()) { // Avoid writing cache tags for
												// invalid chartkey files(empty
												// steps) -Mina
				Locator::getLogger()->info("Not caching empty difficulty in file {}",
						  dir.c_str());
				continue;
			}
			InsertSteps(steps, songID);
		}
		return true;
	} catch (std::exception& e) {
		Locator::getLogger()->warn("Error saving song {} to cache db: {}", dir.c_str(), e.what());
		return false;
	}
}

/*	Reset the DB/
Must be open already	*/
void
SongCacheIndex::DeleteDB()
{
	delete db;
	FILEMAN->Remove(CACHE_DB);
	try {
		db = new SQLite::Database(FILEMAN->ResolvePath(CACHE_DB),
								  SQLite::OPEN_READWRITE | SQLite::OPEN_CREATE |
									SQLITE_OPEN_FULLMUTEX);
	} catch (std::exception& e) {
		Locator::getLogger()->warn("Error reading cache db: {}", e.what());
		if (curTransaction != nullptr) {
			delete curTransaction;
			curTransaction = nullptr;
		}
	}
}
void
SongCacheIndex::ResetDB()
{
	DeleteDB();
	CreateDBTables();
}
void
SongCacheIndex::CreateDBTables() const
{
	try {
		db->exec("CREATE TABLE IF NOT EXISTS dbinfo (ID INTEGER PRIMARY KEY, "
				 "VERSION INTEGER)");
		db->exec(
		  "CREATE TABLE IF NOT EXISTS timingdatas (ID INTEGER PRIMARY KEY, "
		  "OFFSET TEXT, BPMS TEXT, STOPS TEXT, "
		  "DELAYS TEXT, WARPS TEXT, TIMESIGNATURESEGMENT TEXT, TICKCOUNTS "
		  "TEXT, "
		  "COMBOS TEXT, SPEEDS TEXT, SCROLLS TEXT, FAKES TEXT, LABELS TEXT)");
		db->exec(
		  "CREATE TABLE IF NOT EXISTS songs (ID INTEGER PRIMARY KEY, "
		  "VERSION FLOAT, TITLE TEXT, SUBTITLE TEXT, ARTIST TEXT, "
		  "TITLETRANSLIT TEXT, "
		  "SUBTITLETRANSLIT TEXT, ARTISTTRANSLIT TEXT, GENRE TEXT, "
		  "ORIGIN TEXT, CREDIT TEXT, BANNER TEXT, BACKGROUND TEXT, "
		  "PREVIEWVID TEXT, JACKET TEXT, CDIMAGE TEXT, DISCIMAGE TEXT, "
		  "LYRICSFILE TEXT, CDTITLE TEXT, MUSIC TEXT, PREVIEW TEXT, "
		  "INSTRUMENTTRACK TEXT, "
		  "OFFSET FLOAT, SAMPLESTART FLOAT, SAMPLELENGTH FLOAT, SELECTABLE "
		  "INTEGER, "
		  "DISPLAYBPMMIN FLOAT, DISPLAYBPMMAX FLOAT, BPMS TEXT, STOPS TEXT, "
		  "DELAYS TEXT, WARPS TEXT, "
		  "TIMESIGNATURES TEXT, TICKCOUNTS TEXT, COMBOS TEXT, SPEEDS TEXT, "
		  "SCROLLS TEXT, FAKES TEXT, LABELS TEXT, LASTSECONDHINT FLOAT, "
		  "BGCHANGESLAYER1 TEXT, BGCHANGESLAYER2 TEXT, FGCHANGES TEXT, "
		  "KEYSOUNDS TEXT, FIRSTSECOND FLOAT, LASTSECOND FLOAT, "
		  "SONGFILENAME TEXT, HASMUSIC INTEGER, HASBANNER INTEGER, "
		  "MUSICLENGTH FLOAT, DIRHASH INTEGER, DIR TEXT, "
		  "MUSICPATH TEXT, PREVIEWPATH TEXT, BANNERPATH TEXT, JACKETPATH TEXT, "
		  "CDPATH TEXT, DISCPATH TEXT, LYRICSPATH TEXT, BACKGROUNDPATH TEXT, "
		  "CDTITLEPATH TEXT, PREVIEWVIDPATH TEXT, DATEADDED TEXT)");
		db->exec(
		  "CREATE TABLE IF NOT EXISTS steps (id INTEGER PRIMARY KEY, "
		  "CHARTNAME TEXT, STEPSTYPE TEXT, DESCRIPTION TEXT, CHARTSTYLE "
		  "TEXT, DIFFICULTY INTEGER, "
		  "METER INTEGER, MSD TEXT, CHARTKEY TEXT, "
		  "MUSIC TEXT, RADARVALUES TEXT, CREDIT TEXT, "
		  "TIMINGDATAID INTEGER, DISPLAYBPMMIN FLOAT, DISPLAYBPMMAX FLOAT, "
		  "FIRSTSECOND FLOAT, LASTSECOND FLOAT, "
		  "STEPFILENAME TEXT, SERIALIZEDNOTEDATA BLOB, SONGID INTEGER, "
		  "BMSCLEAR TEXT, "
		  "CONSTRAINT fk_songid FOREIGN KEY (SONGID) REFERENCES songs(ID), "
		  "CONSTRAINT fk_timingdataid FOREIGN KEY (TIMINGDATAID) REFERENCES "
		  "timingdatas(ID), "
		  "CONSTRAINT unique_diff UNIQUE(SONGID, DIFFICULTY, STEPSTYPE, "
		  "CHARTNAME))");
		db->exec("CREATE INDEX IF NOT EXISTS idx_dirs "
				 "ON songs(DIR, DIRHASH)");
		db->exec("CREATE INDEX IF NOT EXISTS idx_timingdatas "
				 "ON timingdatas(ID)");
		db->exec("CREATE INDEX IF NOT EXISTS idx_steps "
				 "ON steps(SONGID)");
		db->exec("INSERT INTO dbinfo VALUES (NULL, " +
				 std::to_string(CACHE_DB_VERSION) + ")");
	} catch (SQLite::Exception& e) {
		Locator::getLogger()->warn("Failed to create Cache DB Tables: {}", e.what());
	}
}
/*	Takes songs out of the cache, they get read from their files again: the
	mixed-up ones (a chart whose file is in another song's folder, the song
	whose folder that file is in, songs without charts, charts of different
	songs sharing one timing row) and, if wide, the ones with charts of 8 or
	more columns*/
void
SongCacheIndex::DropSongsToReadAgain(bool wide) const
{
	// charts whose file is outside their song folder (a loose O2Jam chart's
	// file lies in its pack, that one is right)
	const std::string outside =
	  "FROM steps s JOIN songs so ON so.ID=s.SONGID "
	  "WHERE substr(s.STEPFILENAME,1,length(so.DIR))<>so.DIR "
	  "AND instr(so.DIR,'/_o2jam/')=0";
	// rtrim(f, replace(f,'/','')) is the folder of file f, with its last /
	std::string cond =
	  "ID IN (SELECT s.SONGID " + outside +
	  ") OR DIR IN (SELECT rtrim(s.STEPFILENAME,"
	  "replace(s.STEPFILENAME,'/','')) " + outside +
	  ") OR NOT EXISTS (SELECT 1 FROM steps WHERE steps.SONGID=songs.ID) "
	  "OR ID IN (SELECT SONGID FROM steps WHERE TIMINGDATAID IN "
	  "(SELECT TIMINGDATAID FROM steps WHERE TIMINGDATAID IS NOT NULL "
	  "GROUP BY TIMINGDATAID HAVING count(DISTINCT SONGID)>1))";
	SQLite::Statement mixed(*db, "SELECT count(*) FROM songs WHERE " + cond);
	mixed.executeStep();
	const auto mixedCount = mixed.getColumn(0).getInt();
	// O2Jam charts: one can have its own music file now (253)
	cond += " OR ID IN (SELECT SONGID FROM steps WHERE "
			"lower(STEPFILENAME) LIKE '%.ojn')";
	if (wide) {
		std::string types;
		FOREACH_ENUM(StepsType, st)
		{
			const auto& info = GAMEMAN->GetStepsTypeInfo(st);
			if (info.iNumTracks >= 8)
				types +=
				  std::string(types.empty() ? "'" : ",'") + info.szName + "'";
		}
		cond += " OR ID IN (SELECT SONGID FROM steps WHERE STEPSTYPE IN (" +
				types + "))";
	}
	std::string ids;
	SQLite::Statement drop(*db,
						   "SELECT ID, DIR, DATEADDED FROM songs WHERE " + cond);
	while (drop.executeStep()) {
		ids += (ids.empty() ? "" : ",") +
			   std::to_string(drop.getColumn(0).getInt64());
		keptDates[drop.getColumn(1).getString()] =
		  drop.getColumn(2).getString();
	}
	Locator::getLogger()->info(
	  "Song cache: reading {} songs again ({} mixed up{})",
	  keptDates.size(),
	  mixedCount,
	  wide ? ", the rest with 8 or more columns" : "");
	if (!ids.empty())
		DeleteSongFromDBByCondition("ID IN (" + ids + ")");
	// timing rows a mixed-up chart left behind, no chart uses them
	db->exec("DELETE FROM timingdatas WHERE ID NOT IN (SELECT TIMINGDATAID "
			 "FROM steps WHERE TIMINGDATAID IS NOT NULL)");
}
/*	Returns weather or not the db had valid data*/
bool
SongCacheIndex::OpenDB()
{
	const auto ret = FILEMAN->IsAFile("/" + CACHE_DB);
	if (!ret) {
		ResetDB();
		return false;
	}
	// Try to open ane existing db
	try {
		db = new SQLite::Database(FILEMAN->ResolvePath(CACHE_DB),
								  SQLite::OPEN_READWRITE | SQLite::OPEN_CREATE |
									SQLITE_OPEN_FULLMUTEX);
		StartTransaction();
		SQLite::Statement qDBInfo(*db, "SELECT * FROM dbinfo");

		// Should only have one row so no executeStep loop
		if (!qDBInfo.executeStep()) {
			if (curTransaction != nullptr) {
				delete curTransaction;
				curTransaction = nullptr;
			}
			ResetDB();
			return false;
		}
		const unsigned int cacheVersion = qDBInfo.getColumn(1);
		if (cacheVersion == CACHE_DB_VERSION ||
			cacheVersion == CACHE_DB_VERSION_OJN_MUSIC ||
			cacheVersion == CACHE_DB_VERSION_UNLOCKED ||
			cacheVersion == CACHE_DB_VERSION_LOST_COLUMN) {
			// caches from before the BMS clear calc was built in: add its
			// column (empty, so every 7k chart gets worked out once)
			auto hasBMSClear = false;
			SQLite::Statement cols(*db, "PRAGMA table_info(steps)");
			while (cols.executeStep())
				if (std::string(cols.getColumn(1).getText()) == "BMSCLEAR")
					hasBMSClear = true;
			if (!hasBMSClear)
				db->exec("ALTER TABLE steps ADD COLUMN BMSCLEAR TEXT");
			if (cacheVersion != CACHE_DB_VERSION) {
				DropSongsToReadAgain(cacheVersion ==
									 CACHE_DB_VERSION_LOST_COLUMN);
				db->exec("UPDATE dbinfo SET VERSION=" +
						 std::to_string(CACHE_DB_VERSION));
				// the transaction stays open until the songs are loaded
				// (StepMania.cpp finishes it): a game closed before that
				// leaves the old cache as it was, dates included
				return true;
			}
			FinishTransaction();
			return true;
		}
	} catch (std::exception& e) {
		Locator::getLogger()->warn("Error reading cache db: {}", e.what());
		if (curTransaction != nullptr) {
			delete curTransaction;
			curTransaction = nullptr;
		}
	}
	FinishTransaction();
	ResetDB();
	return false;
}

SongCacheIndex::~SongCacheIndex()
{
	if (db != nullptr) {
		FlushBMSClear();
		delete db;
		db = nullptr;
	}
	if (curTransaction != nullptr) {
		try {
			curTransaction->commit();
		} catch (...) {
			// DB transaction commit failed, we're destructing so we dont care.
			// There really shouldnt be a transaction left anyways
		}
		delete curTransaction;
		curTransaction = nullptr;
	}
}

void
SongCacheIndex::LoadHyperCache(LoadingWindow* ld,
							   std::map<std::string, Song*>& hyperCache)
{
	const int count = db->execAndGet("SELECT COUNT(*) FROM songs");
	if ((ld != nullptr) && count > 0) {
		ld->SetProgress(0);
		ld->SetIndeterminate(false);
		ld->SetTotalWork(count);
	}
	std::string lastDir;
	auto progress = 0;
	const auto onePercent = std::max(count / 100, 1);
	try {
		SQLite::Statement query(*db, "SELECT * FROM songs");

		while (query.executeStep()) {
			auto* s = new Song;
			auto songID = SongFromStatement(s, query, *db);
			hyperCache[songID.first] = s;
			lastDir = songID.first;
			lastDir = lastDir.substr(0, lastDir.find_last_of('/'));
			lastDir = lastDir.substr(0, lastDir.find_last_of('/'));
			// this is a song directory. Load a new song.
			progress++;
			if ((ld != nullptr) && progress % onePercent == 0) {
				ld->SetProgress(progress);
				ld->SetText("Loading Cache\n" + lastDir);
			}
		}
		FlushBMSClear();

	} catch (std::exception& e) {
		Locator::getLogger()->warn("Error reading cache. last dir: {} . Error: {}",
				   lastDir.c_str(),
				   e.what());
		ResetDB();
		return;
	}
}

template<template<class, class...> class R1,
		 template<class, class...>
		 class R2,
		 class T,
		 class... A1,
		 class... A2>
R1<T, A2...>
join(R1<R2<T, A2...>, A1...> const& outer)
{
	R1<T, A2...> joined;
	joined.reserve(std::accumulate(outer.begin(),
								   outer.end(),
								   std::size_t{},
								   [](auto size, auto const& inner) {
									   return size + inner.size();
								   }));
	for (R2<T, A2...> const& inner : outer)
		joined.insert(joined.end(), inner.begin(), inner.end());
	return joined;
}

void
SongCacheIndex::LoadCache(
  LoadingWindow* ld,
  std::vector<std::pair<std::pair<std::string, unsigned int>, Song*>*>& cache) const
{
	Locator::getLogger()->info("Beginning LoadCache");
	auto count = 0;
	try {
		count = db->execAndGet("SELECT COUNT(*) FROM songs");
		if (ld != nullptr && count > 0) {
			ld->SetProgress(0);
			ld->SetIndeterminate(false);
			ld->SetText("Loading Cache\n");
			ld->SetTotalWork(count);
		}
	} catch (std::exception& e) {
		Locator::getLogger()->warn(
		  "Failed to count all from songs table in Cache DB: {}", e.what());
	}
	cache.reserve(count);
	auto fivePercent = std::max(count / 100 * 5, 1);

	/* The songs are handed out in small parts, a thread takes the next one when
	 * it's done with its last: after a calc update the charts that take long to
	 * work out are often next to each other (a DP pack), and used to be left to
	 * one or two threads. */
	const auto songsPerPart = 64;
	std::vector<int64_t> partStart; // the first song ID of each part
	try {
		SQLite::Statement ids(*db, "SELECT ID FROM songs ORDER BY ID");
		for (auto i = 0; ids.executeStep(); i++)
			if (i % songsPerPart == 0)
				partStart.push_back(ids.getColumn(0).getInt64());
	} catch (std::exception& e) {
		Locator::getLogger()->warn("Error reading cache: {}", e.what());
	}
	partStart.push_back(std::numeric_limits<int64_t>::max());
	const auto parts = partStart.size() - 1;
	const unsigned int threads = std::clamp<size_t>(
	  std::thread::hardware_concurrency(), 1, std::max<size_t>(parts, 1));

	/* Each thread reads through its own connection. On a shared one sqlite lets
	 * only one of them in at a time. Changes that aren't committed yet (the cache
	 * was just updated from an older version) can only be seen on the connection
	 * they were made on, so that one start goes the old way. */
	const auto ownConnections =
	  sqlite3_txn_state(db->getHandle(), nullptr) != SQLITE_TXN_WRITE;

	ThreadData data;
	std::atomic<bool> abort(false);
	std::atomic<size_t> nextPart(0);
	std::vector<
	  std::vector<std::pair<std::pair<std::string, unsigned int>, Song*>*>>
	  cacheParts(parts);
	auto threadCallback = [&](int index) {
		auto counter = 0;
		auto lastUpdate = 0;
		try {
			std::unique_ptr<SQLite::Database> own;
			if (ownConnections)
				own = std::make_unique<SQLite::Database>(
				  FILEMAN->ResolvePath(CACHE_DB),
				  SQLite::OPEN_READONLY | SQLITE_OPEN_NOMUTEX);
			auto& from = own != nullptr ? *own : *SONGINDEX->db;
			SQLite::Statement query(
			  from, "SELECT * FROM songs WHERE ID>=? AND ID<? ORDER BY ID");
			for (size_t part; (part = nextPart++) < parts;) {
				query.reset();
				query.bind(1, partStart[part]);
				query.bind(2, partStart[part + 1]);
				while (query.executeStep()) {
					if (abort) {
						return;
					}
					auto* s = new Song;
					auto songID = SONGINDEX->SongFromStatement(s, query, from);
					cacheParts[part].emplace_back(
					  new std::pair<std::pair<std::string, unsigned int>,
									Song*>(songID, s));
					// this is a song directory. Load a new song.
					counter++;
					if (counter % fivePercent == 0) {
						data._progress += counter - lastUpdate;
						lastUpdate = counter;
						data.setUpdated(true);
					}
				}
			}
		} catch (std::exception& e) {
			Locator::getLogger()->warn(
			  "Error reading cache - ABORTING. Error: {}", e.what());
			abort = true;
			data.setUpdated(true);
			return;
		}
		Locator::getLogger()->info("LoadCache Thread {} Finished", index);
		data._threadsFinished++;
		data.setUpdated(true);
	};
	std::vector<std::thread> threadpool;
	threadpool.reserve(threads);
	for (unsigned int i = 0; i < threads; i++)
		threadpool.emplace_back(std::thread(threadCallback, i));
	Locator::getLogger()->info("LoadCache Started {} Threads", threads);
	while (data._threadsFinished < static_cast<int>(threads)) {
		data.waitForUpdate();
		if (abort) {
			for (auto& thread : threadpool)
				thread.join();
			// (only now: the other threads were still reading it)
			SONGINDEX->ResetDB();
			return;
		}
		if (ld != nullptr) {
			ld->SetProgress(data._progress);
		}
		data.setUpdated(false);
	}
	for (auto& thread : threadpool)
		thread.join();
	cache = join(cacheParts);
	FlushBMSClear();
	Locator::getLogger()->info("Finished LoadCache");
}
void
SongCacheIndex::DeleteSongFromDBByCondition(const std::string& condition) const
{
	try {
		db->exec(
		  ("DELETE FROM timingdatas WHERE ID IN (SELECT TIMINGDATAID FROM "
		   "steps WHERE SONGID IN(SELECT ID from songs WHERE " +
		   condition + "))")
			.c_str());
		db->exec(
		  ("DELETE FROM steps WHERE SONGID IN (SELECT ID from songs WHERE " +
		   condition + ")")
			.c_str());
		db->exec(("DELETE FROM songs WHERE " + condition).c_str());
	} catch (std::exception& e) {
		Locator::getLogger()->warn("Failed to execute Song Deletion from DB with condition "
				  "'{}'\nException: {}", condition.c_str(), e.what());
	}
}
void
SongCacheIndex::DeleteSongFromDB(Song* songPtr) const
{
	auto cond = "dir = \"" + songPtr->GetSongDir() + "\" AND hash = \"" +
				std::to_string(GetHashForDirectory(songPtr->GetSongDir())) +
				"\"";
	DeleteSongFromDBByCondition(cond);
}
void
SongCacheIndex::DeleteSongFromDBByDir(const std::string& dir) const
{
	auto cond = "dir=\"" + dir + "\"";
	DeleteSongFromDBByCondition(cond);
}
void
SongCacheIndex::DeleteSongFromDBByDirHash(unsigned int hash) const
{
	auto cond = "hash=\"" + std::to_string(hash) + "\"";
	DeleteSongFromDBByCondition(cond);
}

unsigned
SongCacheIndex::GetCacheHash(const std::string& path) const
{
	unsigned iDirHash = 0;
	if (!CacheIndex.GetValue("Cache", MangleName(path), iDirHash))
		return 0;
	if (iDirHash == 0)
		++iDirHash; /* no 0 hash values */
	return iDirHash;
}

std::string
SongCacheIndex::MangleName(const std::string& Name)
{
	/* We store paths in an INI.  We can't store '='. */
	auto ret = Name;
	s_replace(ret, "=", "");
	return ret;
}

void
SongCacheIndex::StartTransaction()
{
	if (db == nullptr)
		return;
	if (curTransaction != nullptr)
		return;
	try {
		curTransaction = new SQLite::Transaction(*db);
	} catch (SQLite::Exception& e) {
		if (e.getErrorCode() == SQLITE_CORRUPT) {
			Locator::getLogger()->warn(
			  "Failed to start transaction because DB was malformed. Resetting "
			  "and trying again...");
			ResetDB();
			try {
				curTransaction = new SQLite::Transaction(*db);
			} catch (std::exception& ee) {
				Locator::getLogger()->error(
				  "Failed to start transaction after trying a second time: {}",
				  ee.what());
			}
		} else {
			Locator::getLogger()->warn(
			  "Failed to start transaction due to SQLite Exception {}: {}",
			  e.getErrorCode(),
			  e.what());
		}
	} catch (std::exception& e) {
		Locator::getLogger()->warn("Failed to start transaction due to exception: {}", e.what());
	}
}
void
SongCacheIndex::FinishTransaction()
{
	if (curTransaction == nullptr)
		return;
	try {
		curTransaction->commit();
	} catch (std::exception& e) {
		// DB transaction commit failed, we're destructing so we dont care.
		// There really shouldnt be a transaction left anyways
		Locator::getLogger()->warn(
		  "Failed to commit transaction due to exception: {}", e.what());
	}
	delete curTransaction;
	curTransaction = nullptr;
}

inline std::pair<std::string, int>
SongCacheIndex::SongFromStatement(Song* song,
								  SQLite::Statement& query,
								  SQLite::Database& from) const
{
	// SSC::StepsTagInfo reused_steps_info(&*song, &out, dir, true);
	SSCLoader loader;
	std::string dir;
	int dirhash = 0;

	try {
		int songid = query.getColumn(0);
		auto index = 1;
		song->m_fVersion =
		  static_cast<float>(static_cast<double>(query.getColumn(index++)));
		song->m_sMainTitle = static_cast<const char*>(query.getColumn(index++));
		song->m_sSubTitle = static_cast<const char*>(query.getColumn(index++));
		song->m_sArtist = static_cast<const char*>(query.getColumn(index++));
		song->m_sMainTitleTranslit =
		  static_cast<const char*>(query.getColumn(index++));
		song->m_sSubTitleTranslit =
		  static_cast<const char*>(query.getColumn(index++));
		song->m_sArtistTranslit =
		  static_cast<const char*>(query.getColumn(index++));
		song->m_sGenre = static_cast<const char*>(query.getColumn(index++));
		song->m_sOrigin = static_cast<const char*>(query.getColumn(index++));
		song->m_sCredit = static_cast<const char*>(query.getColumn(index++));
		Trim(song->m_sCredit);
		song->m_sBannerFile =
		  static_cast<const char*>(query.getColumn(index++));
		song->m_sBackgroundFile =
		  static_cast<const char*>(query.getColumn(index++));
		song->m_sPreviewVidFile =
		  static_cast<const char*>(query.getColumn(index++));
		song->m_sJacketFile =
		  static_cast<const char*>(query.getColumn(index++));
		song->m_sCDFile = static_cast<const char*>(query.getColumn(index++));
		song->m_sDiscFile = static_cast<const char*>(query.getColumn(index++));
		song->m_sLyricsFile =
		  static_cast<const char*>(query.getColumn(index++));
		song->m_sCDTitleFile =
		  static_cast<const char*>(query.getColumn(index++));
		song->m_sMusicFile = static_cast<const char*>(query.getColumn(index++));
		song->m_PreviewFile =
		  static_cast<const char*>(query.getColumn(index++));
		loader.ProcessInstrumentTracks(
		  *song, static_cast<const char*>(query.getColumn(index++)));
		song->m_SongTiming.m_fBeat0OffsetInSeconds =
		  static_cast<float>(static_cast<double>(query.getColumn(index++)));
		song->m_fMusicSampleStartSeconds =
		  static_cast<float>(static_cast<double>(query.getColumn(index++)));
		song->m_fMusicSampleLengthSeconds =
		  static_cast<float>(static_cast<double>(query.getColumn(index++)));

		auto selection = static_cast<int>(query.getColumn(index++));
		if (selection == 0)
			song->m_SelectionDisplay = song->SHOW_ALWAYS;
		else
			song->m_SelectionDisplay = song->SHOW_NEVER;

		auto bpmminIndex = index++;
		auto bpmmaxIndex = index++;
		auto BPMmin =
		  static_cast<float>(static_cast<double>(query.getColumn(bpmminIndex)));
		auto BPMmax =
		  static_cast<float>(static_cast<double>(query.getColumn(bpmmaxIndex)));
		if (query.isColumnNull(bpmminIndex) ||
			query.isColumnNull(bpmmaxIndex)) {
			if (query.isColumnNull(bpmminIndex) &&
				query.isColumnNull(bpmmaxIndex))
				song->m_DisplayBPMType = DISPLAY_BPM_ACTUAL;
			else
				song->m_DisplayBPMType = DISPLAY_BPM_RANDOM;
		} else {
			song->m_DisplayBPMType = DISPLAY_BPM_SPECIFIED;
			song->m_fSpecifiedBPMMin = BPMmin;
			song->m_fSpecifiedBPMMax = BPMmax;
		}

		auto title = song->GetMainTitle();
		SSCLoader::ProcessBPMs(
		  song->m_SongTiming,
		  static_cast<const char*>(query.getColumn(index++)),
		  title);
		SSCLoader::ProcessStops(
		  song->m_SongTiming,
		  static_cast<const char*>(query.getColumn(index++)),
		  title);
		loader.ProcessDelays(
		  song->m_SongTiming,
		  static_cast<const char*>(query.getColumn(index++)));
		SSCLoader::ProcessWarps(
		  song->m_SongTiming,
		  static_cast<const char*>(query.getColumn(index++)),
		  song->m_fVersion,
		  title);
		loader.ProcessTimeSignatures(
		  song->m_SongTiming,
		  static_cast<const char*>(query.getColumn(index++)));
		loader.ProcessTickcounts(
		  song->m_SongTiming,
		  static_cast<const char*>(query.getColumn(index++)));
		loader.ProcessCombos(
		  song->m_SongTiming,
		  static_cast<const char*>(query.getColumn(index++)));
		loader.ProcessSpeeds(
		  song->m_SongTiming,
		  static_cast<const char*>(query.getColumn(index++)));
		SSCLoader::ProcessScrolls(
		  song->m_SongTiming,
		  static_cast<const char*>(query.getColumn(index++)),
		  title);
		loader.ProcessFakes(song->m_SongTiming,
							static_cast<const char*>(query.getColumn(index++)));
		SSCLoader::ProcessLabels(
		  song->m_SongTiming,
		  static_cast<const char*>(query.getColumn(index++)),
		  title);

		song->SetSpecifiedLastSecond(
		  static_cast<float>(static_cast<double>(query.getColumn(index++))));

		std::string animations =
		  static_cast<const char*>(query.getColumn(index++));
		std::string animationstwo =
		  static_cast<const char*>(query.getColumn(index++));

		std::vector<std::string> aFGChangeExpressions;
		split(static_cast<const char*>(query.getColumn(index++)),
			  ",",
			  aFGChangeExpressions);

		for (size_t b = 0; b < aFGChangeExpressions.size(); ++b) {
			BackgroundChange change;
			if (loader.LoadFromBGChangesString(change,
											   aFGChangeExpressions[b])) {
				song->AddForegroundChange(change);
			}
		}
		std::string keysounds =
		  static_cast<const char*>(query.getColumn(index++));
		if (keysounds.length() >= 2 && keysounds.substr(0, 2) == "\\#") {
			keysounds = keysounds.substr(1);
		}
		split(keysounds, ",", song->m_vsKeysoundFile);
		song->SetFirstSecond(
		  static_cast<float>(static_cast<double>(query.getColumn(index++))));
		song->SetLastSecond(
		  static_cast<float>(static_cast<double>(query.getColumn(index++))));
		song->m_sSongFileName =
		  static_cast<const char*>(query.getColumn(index++));
		song->m_bHasMusic = static_cast<int>(query.getColumn(index++)) != 0;
		song->m_bHasBanner = static_cast<int>(query.getColumn(index++)) != 0;
		song->m_fMusicLengthSeconds =
		  static_cast<float>(static_cast<double>(query.getColumn(index++)));
		dirhash = query.getColumn(index++);
		std::string dirt = query.getColumn(index++);
		dir = dirt;

		song->SetSongDir(dir);

		loader.ProcessBGChanges(*song, "BGCHANGES1", dir, animations);
		loader.ProcessBGChanges(*song, "BGCHANGES2", dir, animationstwo);

		Steps* pNewNotes = nullptr;

		SQLite::Statement qSteps(
		  from, "SELECT * FROM steps WHERE SONGID=" + std::to_string(songid));

		while (qSteps.executeStep()) {
			auto stepsIndex = 0;

			pNewNotes = song->CreateSteps();
			const int64_t stepsID = qSteps.getColumn(stepsIndex++).getInt64();
			std::string chartName =
			  static_cast<const char*>(qSteps.getColumn(stepsIndex++));
			pNewNotes->SetChartName(chartName);
			std::string stepsType =
			  static_cast<const char*>(qSteps.getColumn(stepsIndex++));
			pNewNotes->m_StepsType = GAMEMAN->StringToStepsType(stepsType);
			pNewNotes->m_StepsTypeStr = stepsType;
			std::string description =
			  static_cast<const char*>(qSteps.getColumn(stepsIndex++));
			pNewNotes->SetDescription(description);
			pNewNotes->SetChartStyle(
			  static_cast<const char*>(qSteps.getColumn(stepsIndex++)));
			pNewNotes->SetDifficulty(static_cast<Difficulty>(
			  static_cast<int>(qSteps.getColumn(stepsIndex++))));
			pNewNotes->SetMeter(qSteps.getColumn(stepsIndex++));

			std::vector<std::vector<float>> o;
			std::stringstream msds;
			msds.str(static_cast<const char*>(qSteps.getColumn(stepsIndex++)));
			std::string msdsatrate;
			while (std::getline(msds, msdsatrate, ':')) {
				auto m = SSC::msdsplit(msdsatrate);
				o.push_back({ m[0], m[1], m[2], m[3], m[4], m[5], m[6], m[7] });
			}
			pNewNotes->SetAllMSD(o);

			pNewNotes->SetChartKey(
			  static_cast<const char*>(qSteps.getColumn(stepsIndex++)));
			pNewNotes->SetMusicFile(
			  static_cast<const char*>(qSteps.getColumn(stepsIndex++)));
			std::string radarValues =
			  static_cast<const char*>(qSteps.getColumn(stepsIndex++));
			std::vector<std::string> values;
			split(radarValues, ",", values, true);
			RadarValues rv;
			rv.Zero();
			for (int i = 0; i < NUM_RadarCategory; ++i)
				rv[i] = StringToInt(values[i]);
			pNewNotes->SetCachedRadarValues(rv);
			pNewNotes->SetCredit(
			  static_cast<const char*>(qSteps.getColumn(stepsIndex++)));

			/* If this is called, the chart does not use the same attacks
			 * as the Song's timing. No other changes are required. */
			if (!qSteps.isColumnNull(stepsIndex)) {
				int timingID = qSteps.getColumn(stepsIndex++);
				auto timingIndex = 1; // Skip the first value, the id
				SQLite::Statement qTiming(
				  from,
				  "SELECT * FROM timingdatas WHERE ID=" +
					std::to_string(timingID));
				if (qTiming.executeStep()) {
					auto stepsTiming =
					  TimingData(song->m_SongTiming.m_fBeat0OffsetInSeconds);
					// Load timing data
					stepsTiming.m_fBeat0OffsetInSeconds = static_cast<float>(
					  static_cast<double>(qTiming.getColumn(timingIndex++)));
					SSCLoader::ProcessBPMs(stepsTiming,
										   static_cast<const char*>(
											 qTiming.getColumn(timingIndex++)),
										   dir);
					// steps_tag_handlers["BPMS"] = &SetStepsBPMs;
					SSCLoader::ProcessStops(stepsTiming,
											static_cast<const char*>(
											  qTiming.getColumn(timingIndex++)),
											dir);
					// steps_tag_handlers["STOPS"] = &SetStepsStops;
					SSCLoader::ProcessDelays(
					  stepsTiming,
					  static_cast<const char*>(
						qTiming.getColumn(timingIndex++)),
					  dir);
					// steps_tag_handlers["DELAYS"] = &SetStepsDelays;
					SSCLoader::ProcessWarps(stepsTiming,
											static_cast<const char*>(
											  qTiming.getColumn(timingIndex++)),
											song->m_fVersion,
											dir);
					// steps_tag_handlers["WARPS"] = &SetStepsWarps;
					SSCLoader::ProcessTimeSignatures(
					  stepsTiming,
					  static_cast<const char*>(
						qTiming.getColumn(timingIndex++)),
					  dir);
					// steps_tag_handlers["TIMESIGNATURES"] =
					// &SetStepsTimeSignatures;
					SSCLoader::ProcessTickcounts(
					  stepsTiming,
					  static_cast<const char*>(
						qTiming.getColumn(timingIndex++)),
					  dir);
					// steps_tag_handlers["TICKCOUNTS"] = &SetStepsTickCounts;
					SSCLoader::ProcessCombos(
					  stepsTiming,
					  static_cast<const char*>(
						qTiming.getColumn(timingIndex++)),
					  dir);
					// steps_tag_handlers["COMBOS"] = &SetStepsCombos;
					SSCLoader::ProcessSpeeds(
					  stepsTiming,
					  static_cast<const char*>(
						qTiming.getColumn(timingIndex++)),
					  dir);
					// steps_tag_handlers["SPEEDS"] = &SetStepsSpeeds;
					SSCLoader::ProcessScrolls(
					  stepsTiming,
					  static_cast<const char*>(
						qTiming.getColumn(timingIndex++)),
					  dir);
					// steps_tag_handlers["SCROLLS"] = &SetStepsScrolls;
					SSCLoader::ProcessFakes(stepsTiming,
											static_cast<const char*>(
											  qTiming.getColumn(timingIndex++)),
											dir);
					// steps_tag_handlers["FAKES"] = &SetStepsFakes;
					SSCLoader::ProcessLabels(
					  stepsTiming,
					  static_cast<const char*>(
						qTiming.getColumn(timingIndex++)),
					  dir);
					pNewNotes->m_Timing = stepsTiming;
				}
			} else
				qSteps.getColumn(stepsIndex++);

			auto bpmminIndex = stepsIndex++;
			auto bpmmaxIndex = stepsIndex++;
			auto BPMmin = static_cast<float>(
			  static_cast<double>(qSteps.getColumn(bpmminIndex)));
			auto BPMmax = static_cast<float>(
			  static_cast<double>(qSteps.getColumn(bpmmaxIndex)));
			if (qSteps.isColumnNull(bpmminIndex) ||
				qSteps.isColumnNull(bpmmaxIndex)) {
				if (qSteps.isColumnNull(bpmminIndex) &&
					qSteps.isColumnNull(bpmmaxIndex))
					pNewNotes->SetDisplayBPM(DISPLAY_BPM_ACTUAL);
				else
					pNewNotes->SetDisplayBPM(DISPLAY_BPM_RANDOM);
			} else {
				pNewNotes->SetDisplayBPM(DISPLAY_BPM_SPECIFIED);
				pNewNotes->SetMinBPM(BPMmin);
				pNewNotes->SetMaxBPM(BPMmax);
			}
			pNewNotes->SetFirstSecond(
			  static_cast<float>(qSteps.getColumn(stepsIndex++).getDouble()));
			pNewNotes->SetLastSecond(
			  static_cast<float>(qSteps.getColumn(stepsIndex++).getDouble()));
			// pNewNotes->SetSMNoteData("");
			pNewNotes->TidyUpData();
			pNewNotes->SetFilename(
			  static_cast<const char*>(qSteps.getColumn(stepsIndex++)));
			auto serialized_notedata_blob = qSteps.getColumn(stepsIndex++);
			const auto* serialized_notedata_data =
			  static_cast<const NoteInfo*>(serialized_notedata_blob.getBlob());
			auto serialized_notedata_size =
			  serialized_notedata_blob.getBytes() / sizeof(NoteInfo);
			// sqlite gives us null when the length is 0
			if (serialized_notedata_data != nullptr)
				pNewNotes->serializenotedatacache.assign(
				  serialized_notedata_data,
				  static_cast<const NoteInfo*>(serialized_notedata_data +
											   serialized_notedata_size));
			if (IsBMSClearSteps(pNewNotes)) {
				const auto bc = qSteps.getColumn("BMSCLEAR");
				if (!bc.isNull())
					pNewNotes->bmsClear =
					  BMSClearCalc::FromString(bc.getString());
				if (!ClearCalcCurrent(pNewNotes)) {
					const auto o2v = pNewNotes->bmsClear.o2Version;
					const auto o2l = pNewNotes->bmsClear.o2Level;
					pNewNotes->bmsClear = ClearCalcOf(pNewNotes,
					  pNewNotes->serializenotedatacache, BMSTotalOf(pNewNotes));
					pNewNotes->bmsClear.o2Version = o2v;
					pNewNotes->bmsClear.o2Level = o2l;
					if (pNewNotes->bmsClear.version != 0) {
						std::lock_guard<std::mutex> lk(bmsPendingMutex);
						bmsPending.push_back(
						  { stepsID,
							pNewNotes->GetChartKey(),
							BMSClearCalc::ToString(pNewNotes->bmsClear) });
					}
				}
				pNewNotes->bmsClear.cacheRow = stepsID;
			}
			song->AddSteps(pNewNotes);
		}

		song->m_SongTiming.m_sFile =
		  dir; // songs still have their fallback timing.
		song->m_fVersion = STEPFILE_VERSION_NUMBER;

		song->m_sMusicPath = static_cast<const char*>(query.getColumn(index++));
		song->m_PreviewPath =
		  static_cast<const char*>(query.getColumn(index++));
		song->m_sBannerPath =
		  static_cast<const char*>(query.getColumn(index++));
		song->m_sJacketPath =
		  static_cast<const char*>(query.getColumn(index++));
		song->m_sCDPath = static_cast<const char*>(query.getColumn(index++));
		song->m_sDiscPath = static_cast<const char*>(query.getColumn(index++));
		song->m_sLyricsPath =
		  static_cast<const char*>(query.getColumn(index++));
		song->m_sBackgroundPath =
		  static_cast<const char*>(query.getColumn(index++));
		song->m_sCDTitlePath =
		  static_cast<const char*>(query.getColumn(index++));
		song->m_sPreviewVidPath =
		  static_cast<const char*>(query.getColumn(index++));

		// DateTime::FromString returns false if it fails, the default is Today
		DateTime d = DateTime();
		auto success = d.FromString(query.getColumn(index++));
		if (success)
			song->dateAdded = d;

	} catch (std::exception& e) {
		Locator::getLogger()->warn("Exception occurred while loading file from cache: {}", e.what());
	}

	SMLoader::TidyUpData(*song, true);

	if (song->m_sMainTitle.empty() ||
		(song->m_sMusicFile.empty() && song->m_vsKeysoundFile.empty())) {
		/*Locator::getLogger()->warn("Main title or music file for '{}' came up blank, forced to "
				  "fall back on TidyUpData to fix title and paths.  Do not use "
				  "# or ; in a song title.", dir.c_str());*/
		// Tell TidyUpData that it's not loaded from the cache because it needs
		// to hit the song folder to find the files that weren't found. -Kyz
		song->TidyUpData(false, false);
	}
	return { dir, dirhash };
}
/*	Load a song from Cache DB
	Returns true if it was loaded**/
bool
SongCacheIndex::LoadSongFromCache(Song* song, const std::string& dir)
{
	try {
		SQLite::Statement query(
		  *db, "SELECT * FROM songs WHERE DIR=? AND DIRHASH=?");
		query.bind(1, dir);
		query.bind(2, GetHashForDirectory(song->GetSongDir()));

		// No cache entry => return false
		if (!query.executeStep())
			return false;

		SongFromStatement(song, query, *db);
	} catch (std::exception& e) {
		Locator::getLogger()->error("Error reading song {} from cache: {}", dir.c_str(), e.what());
		ResetDB();
		return false;
	}
	return true;
}

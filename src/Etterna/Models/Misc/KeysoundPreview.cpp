#include "Etterna/Globals/global.h"
#include "KeysoundPreview.h"
#include "Etterna/Models/Misc/TimingData.h"
#include "Etterna/Models/NoteData/NoteData.h"
#include "Etterna/Models/NoteLoaders/NotesLoaderOJN.h"
#include "Etterna/Models/Songs/Song.h"
#include "Etterna/Models/StepsAndStyles/Steps.h"
#include "RageUtil/File/RageFileBasic.h"
#include "RageUtil/Sound/RageSoundManager.h"
#include "RageUtil/Sound/RageSoundReader_Chain.h"
#include "RageUtil/Sound/RageSoundReader_FileReader.h"
#include "RageUtil/Utils/RageUtil.h"

#include <algorithm>
#include <cfloat>
#include <deque>
#include <memory>
#include <mutex>
#include <utility>
#include <vector>

namespace {
const char PREVIEW_SUFFIX[] = "|keysound preview";

// keysounds that start this long before the preview are opened anyway, so a
// sound already ringing at the start is heard
const float LOOK_BACK_SECONDS = 4.F;
// earlier keysounds only if the file is this big and long enough to still
// be playing (a BGM stem or an O2Jam backing track)
const int LONG_SOUND_MIN_BYTES = 64 * 1024;

struct Event
{
	int iFile;
	float fSeconds;
};

struct Job
{
	std::string sPath;
	std::vector<std::string> vsFiles; // full paths, by keysound index
	std::vector<Event> vEvents;		  // sorted by time
	std::string sMusic;				  // a #MUSIC that isn't a keysound
	float fStart = 0.F, fLength = -1.F; // the preview window
};

std::mutex g_Mutex;
// the last few prepared songs; the music thread may still be on an older one
std::deque<std::shared_ptr<const Job>> g_Jobs;
const size_t MAX_JOBS = 4;

const Steps*
PickSteps(const Song* pSong, const Steps* pSteps)
{
	if (pSteps != nullptr && pSteps->m_pSong == pSong)
		return pSteps;
	for (auto* s : pSong->GetAllSteps())
		if (s != nullptr)
			return s;
	return nullptr;
}
} // namespace

bool
KeysoundPreview::Wanted(const Song* pSong)
{
	return pSong != nullptr && !pSong->m_vsKeysoundFile.empty() &&
		   pSong->m_PreviewFile.empty();
}

std::string
KeysoundPreview::PathFor(const Song* pSong)
{
	return pSong->GetSongDir() + PREVIEW_SUFFIX;
}

bool
KeysoundPreview::IsPreviewPath(const std::string& sPath)
{
	const size_t n = sizeof(PREVIEW_SUFFIX) - 1;
	return sPath.size() > n &&
		   sPath.compare(sPath.size() - n, n, PREVIEW_SUFFIX) == 0;
}

std::string
KeysoundPreview::Prepare(const Song* pSong,
						 const Steps* pSteps,
						 float& fStartSecond,
						 float fLengthSeconds)
{
	if (!Wanted(pSong))
		return "";
	pSteps = PickSteps(pSong, pSteps);
	if (pSteps == nullptr)
		return "";

	auto job = std::make_shared<Job>();
	job->sPath = PathFor(pSong);
	const auto& sDir = pSong->GetSongDir();
	for (const auto& f : pSong->m_vsKeysoundFile)
		job->vsFiles.push_back(sDir + f);

	NoteData nd;
	pSteps->GetNoteData(nd);
	const auto* td = pSteps->GetTimingData();
	const int iNumFiles = static_cast<int>(job->vsFiles.size());

	// the same layout as gameplay's AutoKeysounds: the music file at 0,
	// every keysound at its row's time
	std::vector<bool> usedAsKeysound(iNumFiles, false);
	float fLast = 0.F;
	for (auto t = 0; t < nd.GetNumTracks(); t++) {
		for (auto it = nd.begin(t); it != nd.end(t); ++it) {
			const auto& tn = it->second;
			if (tn.iKeysoundIndex < 0 || tn.iKeysoundIndex >= iNumFiles)
				continue;
			switch (tn.type) {
				case TapNoteType_Tap:
				case TapNoteType_HoldHead:
				case TapNoteType_Lift:
				case TapNoteType_AutoKeysound:
					break;
				default:
					continue;
			}
			const auto fSec = td->GetTimeFromRowFastNoOffset(it->first);
			job->vEvents.push_back({ tn.iKeysoundIndex, fSec });
			usedAsKeysound[tn.iKeysoundIndex] = true;
			fLast = std::max(fLast, fSec);
		}
	}
	std::stable_sort(job->vEvents.begin(),
					 job->vEvents.end(),
					 [](const Event& a, const Event& b) {
						 return a.fSeconds < b.fSeconds;
					 });

	// #MUSIC only if the chart doesn't already play it as a keysound
	// (O2Jam charts point it at their longest sample). The chart's own music
	// file wins over the song's: an O2Jam bank can hold a backing track for
	// each difficulty, and the song's one would play on top of this chart's.
	const auto& sMusicFile = pSteps->GetMusicFile().empty()
							   ? pSong->m_sMusicFile
							   : pSteps->GetMusicFile();
	if (!sMusicFile.empty() && IsAFile(pSteps->GetMusicPath())) {
		auto bKeysound = OJNLoader::IsJustKeysound(sDir, sMusicFile);
		for (auto i = 0; i < iNumFiles; i++)
			if (usedAsKeysound[i] &&
				EqualsNoCase(pSong->m_vsKeysoundFile[i], sMusicFile))
				bKeysound = true;
		if (!bKeysound)
			job->sMusic = pSteps->GetMusicPath();
	}

	if (job->vEvents.empty() && job->sMusic.empty())
		return "";

	// no #PREVIEWPOINT: start at beat 100 like other songs, or halfway into
	// a short chart
	if (fLast > 0.F && (fStartSecond <= 0.F || fStartSecond >= fLast)) {
		const auto fLen = fLengthSeconds > 0.F ? fLengthSeconds : 25.F;
		auto fStart = td->GetTimeFromRowFastNoOffset(BeatToNoteRow(100.F));
		if (fStart + fLen > fLast) {
			auto iBeat = static_cast<int>(
			  td->GetBeatFromElapsedTimeNoOffset(fLast) / 2);
			iBeat -= iBeat % 4;
			fStart = td->GetTimeFromRowFastNoOffset(
			  BeatToNoteRow(static_cast<float>(iBeat)));
		}
		fStartSecond = std::max(0.F, fStart);
	}

	job->fStart = fStartSecond;
	job->fLength = fLengthSeconds;

	std::lock_guard<std::mutex> lock(g_Mutex);
	g_Jobs.erase(std::remove_if(g_Jobs.begin(),
								g_Jobs.end(),
								[&](const std::shared_ptr<const Job>& j) {
									return j->sPath == job->sPath;
								}),
				 g_Jobs.end());
	g_Jobs.push_back(job);
	while (g_Jobs.size() > MAX_JOBS)
		g_Jobs.pop_front();
	return job->sPath;
}

RageSoundReader*
KeysoundPreview::MakeReader(const std::string& sPath)
{
	std::shared_ptr<const Job> job;
	{
		std::lock_guard<std::mutex> lock(g_Mutex);
		for (auto& j : g_Jobs)
			if (j->sPath == sPath)
				job = j;
	}
	if (job == nullptr)
		return nullptr;

	const auto fStart = std::max(0.F, job->fStart);
	const auto fFrom = fStart - LOOK_BACK_SECONDS;
	const auto fTo = job->fLength > 0.F ? fStart + job->fLength + 1.F
										  : FLT_MAX;

	auto* pChain = new RageSoundReader_Chain;
	pChain->SetPreferredSampleRate(SOUNDMAN->GetDriverSampleRate());

	if (!job->sMusic.empty())
		pChain->AddSound(pChain->LoadSound(job->sMusic), 0.F, 0.F);

	const int iNumFiles = static_cast<int>(job->vsFiles.size());
	std::vector<int> vIndex(iNumFiles, -2);		  // -2: not opened yet
	std::vector<float> vLength(iNumFiles, -1.F); // -1: not measured yet
	for (const auto& ev : job->vEvents) {
		if (ev.fSeconds > fTo)
			break;
		const auto f = ev.iFile;
		if (ev.fSeconds < fFrom) {
			// long ago: only a long sound can still be playing
			if (vLength[f] < 0.F) {
				vLength[f] = 0.F;
				if (GetFileSizeInBytes(job->vsFiles[f]) >=
					LONG_SOUND_MIN_BYTES) {
					std::string sError;
					auto* pReader = RageSoundReader_FileReader::OpenFile(
					  job->vsFiles[f], sError);
					if (pReader != nullptr) {
						vLength[f] = pReader->GetLength_Fast() / 1000.F;
						delete pReader;
					}
				}
			}
			if (ev.fSeconds + vLength[f] <= fStart)
				continue;
		}
		if (vIndex[f] == -2)
			vIndex[f] = pChain->LoadSound(job->vsFiles[f]);
		pChain->AddSound(vIndex[f], ev.fSeconds, 0.F);
	}

	if (pChain->GetNumSounds() == 0) {
		delete pChain;
		return nullptr;
	}
	pChain->Finish();
	return pChain;
}

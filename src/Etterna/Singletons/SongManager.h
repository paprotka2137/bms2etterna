#ifndef SONGMANAGER_H
#define SONGMANAGER_H

#include "Etterna/Models/Misc/Difficulty.h"
#include "Etterna/Models/Misc/GameConstantsAndTypes.h"
#include "Etterna/Models/Misc/ImageCache.h"
#include "RageUtil/Misc/RageTypes.h"
#include "RageUtil/Utils/RageUtil.h"
#include "Etterna/Models/Misc/ThemeMetric.h"

#include <unordered_map>

class LoadingWindow;
class Song;
class Style;
class Steps;
class PlayerOptions;
class Calc;
struct lua_State;
struct GoalsForChart;

auto
SONG_GROUP_COLOR_NAME(size_t i) -> std::string;
auto
CompareNotesPointersForExtra(const Steps* n1, const Steps* n2) -> bool;

/** @brief The holder for the Songs and its Steps. */
class SongManager
{
  public:
	SongManager();
	~SongManager();

	void InitSongsFromDisk(LoadingWindow* ld);
	void CalcTestStuff();
	void FreeSongs();
	void Cleanup();

	void UnlistSong(Song* song);


	void Invalidate(const Song* pStaleSong);
	static auto GetPlaylists() -> std::map<std::string, Playlist>&;
	static void SaveEnabledSongsToPref();
	static void LoadEnabledSongsFromPref();

	void InitAll(LoadingWindow* ld); // songs, groups - everything.
	auto DifferentialReload() -> int;
	auto DifferentialReloadDir(std::string dir) -> int;

	auto IsGroupNeverCached(const std::string& group) const -> bool;
	void SetFavoritedStatus(std::set<std::string>& favs);
	void SetPermaMirroredStatus(std::set<std::string>& pmir);
	void SetHasGoal(std::unordered_map<std::string, GoalsForChart>& goalmap);

	auto GetSongGroupBannerPath(const std::string& sSongGroup) const
	  -> std::string;
	auto GetSongGroupBannerPaths() const -> std::vector<std::string>
	{
		return m_sSongGroupBannerPaths;
	}
	// std::string GetSongGroupBackgroundPath( std::string sSongGroup ) const;
	void GetSongGroupNames(std::vector<std::string>& AddTo) const;
	auto GetSongGroupNames() const -> const std::vector<std::string>&;
	auto DoesSongGroupExist(const std::string& sSongGroup) const -> bool;
	auto GetSongGroupColor(const std::string& sSongGroupName,
						   std::map<std::string, Playlist>& playlists =
							 GetPlaylists()) const -> RageColor;
	auto GetSongColor(const Song* pSong) const -> RageColor;

	// temporary solution to reorganizing the entire songid/stepsid system -
	// mina
	auto GetStepsByChartkey(const std::string& ck) -> Steps*;
	/** @brief A chart without a song (O2JamRecalc::JudgeFolder). */
	void AddLooseSteps(Steps* steps, const std::string& ck)
	{
		StepsByKey[ck] = steps;
	}
	auto GetSongByChartkey(const std::string& ck) -> Song*;
	void UnloadAllCalcDebugOutput();
	auto IsChartLoaded(const std::string& ck) const -> bool
	{
		return SongsByKey.count(ck) == 1 &&
			   StepsByKey.count(ck) ==
				 1; // shouldn't be necessary but apparently it is -mina
	}

	void ResetGroupColors();

	static auto ShortenGroupName(const std::string& sLongGroupName)
	  -> std::string;

	// Lookup
	/**
	 * @brief Retrieve all of the songs that belong to a particular group.
	 * @param sGroupName the name of the group.
	 * @return the songs that belong in the group. */
	auto GetSongs(const std::string& sGroupName) const
	  -> const std::vector<Song*>&;
	void ForceReloadSongGroup(const std::string& sGroupName) const;
	void GenerateCachefilesForGroup(const std::string& sGroupName) const;
	/**
	 * @brief Retrieve all of the songs in the game.
	 * @return all of the songs. */
	auto GetAllSongs() const -> const std::vector<Song*>&
	{
		return GetSongs(GROUP_ALL);
	}
	/**
	 * @brief Retrieve all of the popular songs.
	 *
	 * Popularity is determined specifically by the number of times
	 * a song is chosen.
	 * @return all of the popular songs. */
	auto GetPopularSongs() const -> const std::vector<Song*>&
	{
		return m_pPopularSongs;
	}

	void GetFavoriteSongs(std::vector<Song*>& songs) const;
	/**
	 * @brief Retrieve the number of songs in the game.
	 * @return the number of songs. */
	auto GetNumSongs() const -> int;
	auto GetNumAdditionalSongs() const -> int;
	auto GetNumSongGroups() const -> int;
	// sm-ssc addition:
	auto GetSongGroupByIndex(const unsigned index) -> std::string
	{
		return m_sSongGroupNames[index];
	}

	static void DeleteSteps(Steps* pSteps); // transfers ownership of pSteps
	static auto WasLoadedFromAdditionalSongs(const Song* pSong) -> bool;

	auto GetSongFromDir(std::string sDir) const -> Song*;

	void SortSongs(); // sort m_pSongs by CompareSongPointersByTitle

	// Lua
	void PushSelf(lua_State* L);

	std::string activeplaylist = "";
	std::string playlistcourse = "";

	// BMS dan course (段位認定, e.g. GENOSIDE 2018): the charts play back to
	// back as a playlist course on one course gauge (LR2 CLASS / EX CLASS /
	// EX HARD CLASS) carried from song to song, and the course is failed
	// the moment that gauge empties. Started by the theme with
	// ScreenSelectMusic:StartBMSCourse, the result stays for the eval screen
	// (SONGMAN:GetBMSCourseResult) until the next course starts.
	struct BMSCourse
	{
		bool active = false;
		std::string id;
		std::string name;
		Playlist playlist;
		int classGauge = 0; // 0 CLASS, 1 EX CLASS, 2 EX HARD CLASS
		int songsTotal = 0;
		int songsPlayed = 0; // songs whose notes ended (failed one included)
		bool finished = false;
		bool cleared = false;
		// autoplay was on in a song of the course: the course result is
		// not sent to the ranking site
		bool autoplay = false;
		float gauge = 100.F;	 // course gauge left, percent
		int judges[6] = {};		 // PG GR GD BD PR (miss+dropped LN), empty POOR
		int maxCombo = 0;		 // best combo of a single song
		int notes = 0;
		std::vector<std::string> scoreKeys;
		std::vector<float> gaugeAfterSong;
		// the course gauges carried from song to song (each song is its own
		// gameplay screen with a result screen after it): the chosen one,
		// the shown one (-1 before the first song) and every value
		int classTop = -1;
		int classShown = -1;
		float classValues[3] = { 100.F, 100.F, 100.F };
	};
	BMSCourse bmsCourse;
	// a BMS dan course is being played right now
	[[nodiscard]] auto InBMSCourse() const -> bool;
	void ReconcileChartKeysForReloadedSong(
	  Song* reloadedSong,
	  const std::vector<std::string>& oldChartkeys);
	void MakeSongGroupsFromPlaylists(
	  std::map<std::string, Playlist>& playlists = GetPlaylists());
	void DeletePlaylist(
	  const std::string& pl,
	  std::map<std::string, Playlist>& playlists = GetPlaylists());
	static void MakePlaylistFromFavorites(
	  std::set<std::string>& favs,
	  std::map<std::string, Playlist>& playlists = GetPlaylists());

	std::map<std::string, std::vector<Song*>> groupderps;
	std::vector<std::string> playlistGroups; // To delete from groupderps when
											 // rebuilding
											 // playlist groups

	static void FinalizeSong(Song* pNewSong, const std::string& dir);
	bool OpenSongFolder(const Song* pSong);

	// calc test stuff
	auto SaveCalcTestCreateNode() const -> XNode*;
	static void LoadCalcTestNode();
	void SaveCalcTestXmlToDir() const;
	std::map<Skillset, CalcTestList> testChartList;
	std::unique_ptr<Calc> calc;

	// Indexed by chartkeys
	void AddKeyedPointers(Song* new_song);
	std::unordered_map<std::string, Song*> SongsByKey;
	std::unordered_map<std::string, Steps*> StepsByKey;
	
	/////
	// External static util
	static bool InstallSmzip(const std::string& zipFile);
	// osu! beatmap set (.osz) from the pack downloader's osu! source.
	// Unpacks into Songs/osu!/<setName>/; the diffs are split into one
	// folder per audio file + timing (the osu! loader takes those from the
	// first .osu of a folder). keys: only mania diffs with that many keys
	// (0 = every mania diff). Returns the number of song folders written,
	// 0 when the set has no such diffs, -1 when the file is not a zip.
	static int InstallOsz(const std::string& zipFile,
						  const std::string& setName,
						  int keys);
	// set folders (Songs/osu!/<setId> ...) of this osu! set already there
	static bool IsOsuSetInstalled(int setId);
	// in-game updater: unpacks a files update (a zip with paths from the
	// game folder, like "Themes/ECFN etterna/...") over the game. Only the
	// game's data folders are written. false when the zip can't be read.
	static bool InstallBMSUpdateZip(const std::string& zipFile,
									int& written,
									int& failed);
	// a .git folder next to the game: a source checkout, not updated
	static bool BMSUpdateIsCheckout();

  protected:
	void LoadStepManiaSongDir(std::string sDir, LoadingWindow* ld);
	static auto IsSongDir(const std::string& sDir) -> bool;
	auto AddGroup(const std::string& sDir, const std::string& sGroupDirName)
	  -> bool;

	void AddSongToList(Song* new_song);
	/** @brief All of the songs that can be played. */
	std::vector<Song*> m_pSongs;
	std::map<std::string, Song*> m_SongsByDir;

	std::vector<std::pair<std::pair<std::string, unsigned int>, Song*>*> cache;

	std::set<std::string> m_GroupsToNeverCache;
	/** @brief The most popular songs ranked by number of plays. */

	std::vector<Song*> m_pDeletedSongs;

	std::vector<Song*> m_pPopularSongs;

	std::vector<std::string> m_sSongGroupNames;
	std::vector<std::string>
	  m_sSongGroupBannerPaths; // each song group may have a
							   // banner associated with it
	// std::vector<std::string>		m_sSongGroupBackgroundPaths; // each song group
	// may have a background associated with it (very rarely)

	struct Comp
	{
		auto operator()(const std::string& s, const std::string& t) const
		  -> bool
		{
			return CompareStringsAsc(s, t);
		}
	};
	using SongPointerVector = std::vector<Song*>;
	std::map<std::string, SongPointerVector, Comp> m_mapSongGroupIndex;

	ThemeMetric<int> NUM_SONG_GROUP_COLORS;
	ThemeMetric1D<RageColor> SONG_GROUP_COLOR;
};

extern SongManager*
  SONGMAN; // global and accessible from anywhere in our program

#endif

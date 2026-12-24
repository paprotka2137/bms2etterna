#ifndef NOTES_LOADER_OJN_H
#define NOTES_LOADER_OJN_H

#include <string>
#include <vector>

struct HighScore;
class Song;
class Steps;

/** @brief Reads a Song from an O2Jam .ojn chart and its .ojm sample bank.
 *
 * The samples in the .ojm are written out once into a _o2jam folder next to
 * the chart, so the engine can play them as ordinary keysounds. */
namespace OJNLoader {
void
GetApplicableFiles(const std::string& sPath, std::vector<std::string>& out);
bool
LoadFromDir(const std::string& sDir, Song& out);
bool
LoadNoteDataFromSimfile(const std::string& path, Steps& out);
/** O2Jam keeps every .ojn/.ojm loose in one folder. Charts lying directly in
 * a pack folder are read where they lie, each as a song of its own, and
 * nothing is written next to them: this returns their song folders, which
 * only exist in memory (/@o2jam/<pack>/<chart>), and forgets charts that are
 * gone. A pack can be filled the same way as O2Jam's Music folder, and song
 * folders of their own keep working next to it. */
std::vector<std::string>
LooseChartSongs(const std::string& packDir);
/** <pack>/_o2jam, where an older build kept loose charts' song folders. It
 * isn't a song folder itself. */
bool
IsLooseChartHolder(const std::string& dir);
/** A chart read from an O2Jam .ojn. It plays by O2Jam rules (judge windows,
 * long note tails, DMJam score and the O2Jam hard gauge). */
bool
IsO2JamSteps(const Steps* steps);
/** A 7k chart plays by O2Jam rules in this play mode (a BMSPlayMode): O2Jam
 * forces them on every 7k chart, BMS turns them off, Auto plays a .ojn by
 * O2Jam rules and anything else by LR2's. */
bool
PlaysByO2Jam(const Steps* steps, int playMode);
/** The chart being played (or picked) plays by O2Jam rules, with the play
 * mode of the player's current options. */
bool
IsO2JamPlay();
/** A score was played by O2Jam rules: it says so in its modifiers
 * ("O2JamHard"), a score saying "BMSMode" was not, and older scores go by
 * their chart. */
bool
IsO2JamScore(const HighScore& hs, const Steps* steps);
} // namespace OJNLoader

#endif

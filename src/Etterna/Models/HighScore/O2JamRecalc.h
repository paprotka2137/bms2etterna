#ifndef O2JAM_RECALC_H
#define O2JAM_RECALC_H

#include <string>

/** @brief Judges the profile's O2Jam scores of 0.3.0 and before again on the
 * DMJam client's rules (O2JamJudge.h), from their saved keys.
 *
 * The preference O2JamRecalcOldScores turns it on and off. One score at a time
 * between frames, never during a song. A score is only changed when its keys
 * judged on the old rules give (nearly) the counts it was saved with, else it
 * stays as it is. The profile and every replaced replay file are copied to
 * Save/O2JamRecalcBackup/ first. */
namespace O2JamRecalc {
void
Update(float fDeltaTime);
/** @brief The game closes: saves what is done so far. The rest goes on at the
 * next start. Needs the profile, the songs and the scores. */
void
Stop();

/** @brief Judges the plays in a folder that the ranking site's tools/rejudge.py
 * made from the site alone, the same way, and writes report.csv there. Changes
 * nothing else. Runs instead of the game (--rejudge=<folder>). */
auto
JudgeFolder(const std::string& folder) -> bool;
} // namespace O2JamRecalc

#endif

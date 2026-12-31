#ifndef O2JAM_SV_H
#define O2JAM_SV_H

struct HighScore;
class Steps;

/** @brief O2Jam charts always play with SV: the notes speed up and slow down
 * with the chart's BPM, as in O2Jam.
 *
 * X-mod and M-mod do that anyway. A C-mod is drawn as the X-mod that moves the
 * notes as fast at the chart's main BPM, the one it spends the longest at. The
 * player's own C-mod stays in their options and in the score's modifiers, only
 * the levels the note field draws with (Song and Current) change. */
namespace O2JamSV {
/** Saved with a score (HighScore::GetO2JamSV) and sent with it. */
enum State
{
	State_Unknown = 0, // no such chart, or played before this rule
	State_On = 1,
	State_Off = 2,
};

/** @brief Which plays it is for: this is the only place that says so. */
auto
Applies(const Steps* steps, int playMode) -> bool;

/** @brief The BPM the chart spends the most time at between its first and last
 * note, for SV on every kind of chart (the theme's option uses it too). */
auto
MainBPM(const Steps* steps) -> float;

/** @brief For the chart that is picked or played now. A replay has the scroll
 * its play had. */
auto
AppliesNow() -> bool;

/** @brief Once per frame in gameplay. */
void
Update();

/** @brief Gameplay is over: the player's own speed is back. */
void
Restore();

/** @brief What the play that is ending now was drawn with. */
auto
PlayState() -> State;
} // namespace O2JamSV

#endif

#ifndef KEY_DATA_H
#define KEY_DATA_H

#include <memory>
#include <string>

class Steps;

/** @brief Sends the ranking site what is needed to judge a play again without
 * this computer: the saved keys (Save/InputData, as they are), the options of
 * the play and the notes and timing of its chart.
 *
 * The preference BMSSendKeyData turns it on and off. A play goes once it is
 * itself on the site, so this can't delay or lose a score. The site says which
 * older plays it has no keys of. The keys go a few plays at once outside songs,
 * new plays first; the notes of a chart once, while nobody moves in the menu.
 * What failed is sent again later or on another start. */
namespace KeyData {
void
Update(float fDeltaTime);
/** @brief Before the game's file manager goes away. */
void
Stop();
/** @brief The site has this play now. */
void
ScoreSent(const std::string& scoreKey);

/** @brief The notes and timing of a chart as text, exact. */
auto
ChartText(Steps* steps) -> std::string;
/** @brief A chart from ChartText that belongs to no song, null when broken. */
auto
ReadChart(const std::string& text, const std::string& chartKey)
  -> std::unique_ptr<Steps>;
} // namespace KeyData

#endif

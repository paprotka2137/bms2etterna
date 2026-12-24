#pragma once
// The O2Jam level calc (tools/o2jamcalc): the BMS clear calc v55 note model with its own settings,
// plus long notes and an O2Jam survival gauge, fitted to the levels in O2Jam charts. Rates a 7k
// chart on the O2Jam level scale. Separate from BMSClearCalc: the BMS numbers don't change.
// The themes read it with Steps:GetO2JamLevel(rate).

#include <string>

class NoteData;
class TimingData;

namespace O2JamCalc {
auto Version() -> int;
// the chart's level on the O2Jam scale at a music rate, -1 when it has too few notes
auto Level(const NoteData& nd, const TimingData* td, float rate) -> float;
// the notes Level() reads, for the ranking site's own o2calc (/api/game/o2chart): a line per note by
// time, "<time> <column>" or "<time> <column> <long note end>", times in 1/100000 s. Empty when the
// chart has too few notes
auto NoteText(const NoteData& nd, const TimingData* td) -> std::string;
} // namespace O2JamCalc

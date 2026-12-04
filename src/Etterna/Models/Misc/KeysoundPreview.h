#ifndef KEYSOUND_PREVIEW_H
#define KEYSOUND_PREVIEW_H

#include <string>

class Song;
class Steps;
class RageSoundReader;

/* Song select preview for keysounded charts (BMS, O2Jam) that have no
 * preview file: the chart is played like autoplay, background keysounds and
 * note keysounds mixed together, as the music sample.
 *
 * The main thread calls Prepare() with the song and chart; it hands back a
 * path that stands in for a music file. RageSound::Load() sees that path
 * (on GameSoundManager's music thread) and calls MakeReader() to open the
 * keysounds, so the file work stays off the main thread. */
namespace KeysoundPreview {
// The song's preview should be made from its keysounds.
bool
Wanted(const Song* pSong);
// The stand-in path for the song; the same for every chart of the song.
std::string
PathFor(const Song* pSong);
bool
IsPreviewPath(const std::string& sPath);
/* Collect the chart's keysounds. Returns the stand-in path, or "" when the
 * song isn't keysounded. A start of 0 or less (no #PREVIEWPOINT) is moved
 * into the chart. */
std::string
Prepare(const Song* pSong,
		const Steps* pSteps,
		float& fStartSecond,
		float fLengthSeconds);
/* Any thread: the mix for a path from Prepare(), with only the keysounds
 * heard in the preview window given to Prepare(). nullptr if there is none. */
RageSoundReader*
MakeReader(const std::string& sPath);
} // namespace KeysoundPreview

#endif

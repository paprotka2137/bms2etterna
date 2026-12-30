/* RageSoundDriver_Render - plays into a video file instead of a sound card.
 *
 * Its position is the game's clock, and it mixes exactly as much as it is told
 * to, so sound and picture can't drift apart however slow the rendering is.
 * Not in the driver list: only RageSoundManager::StartRendering makes one. */

#ifndef RAGE_SOUND_RENDER_H
#define RAGE_SOUND_RENDER_H

#include "RageSoundDriver.h"

#include <vector>

class RageSoundDriver_Render : public RageSoundDriver
{
  public:
	/* iPosition: the position of the driver this one stands in for. */
	RageSoundDriver_Render(int iSampleRate, int64_t iPosition);

	int64_t GetPosition() const override;
	int GetSampleRate() const override { return m_iSampleRate; }

	/* The sound from the last call up to fSeconds after the start; stereo. */
	const std::vector<float>& MixUntil(double fSeconds);
	void StopEverything() { StopAllSounds(); }

  private:
	int m_iSampleRate;
	int64_t m_iBasePosition;
	std::chrono::steady_clock::time_point m_Start;
	int64_t m_iMixed;
	std::vector<float> m_vMixed;
};

#endif

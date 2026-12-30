/* ReplayRender - turns a replay into a video file, frame by frame.
 *
 * The replay is played by the normal gameplay screen, but the game's clock
 * (RageTimer::Now) only moves when a frame is done. Every frame of the video
 * is exactly 1/fps after the last one and no frame is ever skipped, on a slow
 * computer it just takes longer. The sound is mixed for exactly the same
 * stretch of time (RageSoundDriver_Render), the picture is copied by the
 * renderer when it is complete, and VideoWriter encodes both.
 *
 * Order of one round of GameLoop::RunGameLoop while rendering:
 *   BeginStep: move the clock, mix the sound
 *   the usual updates
 *   Draw, if DrawsThisStep. The renderer sees WantsFrame, gives the picture
 *     with GetFrameBuffer and FrameDone, and calls DrawOverlay.
 *   EndStep: did the picture arrive, is the replay over? */

#ifndef REPLAY_RENDER_H
#define REPLAY_RENDER_H

#include <cstdint>
#include <string>

struct InputEventPlus;

namespace ReplayRender {

struct Options
{
	int iFPS = 60;
	/* How long the result screen is shown at the end. */
	float fResultSeconds = 6.f;
	/* A second, small file that fits Discord's limit. */
	bool bDiscord = false;
};

/* Whether the replay that is starting or playing goes into a video. */
bool
IsActive();
/* Whether this build can write videos. */
bool
IsAvailable();

/* The replay that is about to start is to be rendered. */
void
Arm(const Options& options);
/* Called by ScreenGameplayReplay when it begins. */
void
OnReplayBegins();

/* The clock is ours. */
bool
IsRendering();

void
BeginStep();
bool
DrawsThisStep();
void
EndStep();

/* Every round, also when nothing is rendered: watches the encoder finish. */
void
Update();

/* All keys while rendering. Esc or Back twice: cancel. */
void
Input(const InputEventPlus& input);
void
Cancel(const std::string& sReason);
/* The game is closing. */
void
Shutdown();

/* For the renderers. */

/* The picture that was just drawn belongs into the video. */
bool
WantsFrame();
/* Where to put it, or null if it is not wanted after all. */
uint8_t*
GetFrameBuffer(int iWidth, int iHeight, int iPitch);
void
FrameDone(bool bBGR, bool bBottomUp);
/* The progress; only for the window, call it after copying the picture. */
void
DrawOverlay();

}

#endif

#ifndef IDLE_WORK_H
#define IDLE_WORK_H

#include <algorithm>

/** @brief When long work between frames (O2JamRecalc, KeyData) may do its next
 * step: only while nobody uses the menu, and after a slow step not again for a
 * while. With little free memory one step can take seconds instead of a
 * hundredth of one, and the game stands still for that long. */
namespace IdleWork {
constexpr float IDLE = 2.F;		 // seconds without a key or the mouse
constexpr float SLOW = .25F;	 // a step this long is felt
constexpr float SLOW_REST = 10.F;

inline float sinceInput = 0.F;
inline float rest = 0.F;

inline void
Update(float fDeltaTime)
{
	sinceInput += fDeltaTime;
	rest = std::max(0.F, rest - fDeltaTime);
}
inline void
OnInput()
{
	sinceInput = 0.F;
}
inline auto
MayWork() -> bool
{
	return sinceInput >= IDLE && rest <= 0.F;
}
/** @param took seconds the step took; the frame after it counts them too */
inline void
Worked(float took)
{
	if (took >= SLOW)
		rest = SLOW_REST + took;
}
} // namespace IdleWork

#endif

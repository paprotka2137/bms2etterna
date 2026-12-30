#ifndef FRAME_PACER_H
#define FRAME_PACER_H

#include <algorithm>
#include <chrono>

/* res extensa: smooth frames without vsync (macOS).
 *
 * The compositor shows one frame per refresh, whatever we draw. When frames
 * are drawn as fast as they go, the one it picks is a different age every
 * time, so the notes move in uneven steps. This draws one frame per refresh
 * instead, always the same time before it and as late as the drawing allows.
 * In between, the game loop keeps updating, so input and key sounds don't wait
 * for the display.
 *
 * Only decides; the game loop does the waiting and drawing. */
class FramePacer
{
  public:
	using Clock = std::chrono::steady_clock;
	using Time = Clock::time_point;
	using Duration = std::chrono::nanoseconds;

	// refresh: when any one refresh is or was
	void BeginStep(Time now, bool active, Time refresh, Duration period)
	{
		m_StepStart = now;
		m_bWanted = active && period > Duration::zero();
		m_bActive = m_bWanted && !m_bTooSlow;
		m_Refresh = refresh;
		m_Period = period;
		if (!m_bActive) {
			m_bDraws = true;
			return;
		}
		m_Lead = std::min(m_Lead, period);
		m_Target = NextTarget(now);
		m_bDraws = m_Target - m_Lead <= now + std::chrono::microseconds(50);
	}

	[[nodiscard]] bool IsActive() const { return m_bActive; }
	[[nodiscard]] bool DrawsThisStep() const { return m_bDraws; }

	void Drawn(Time now)
	{
		if (!m_bWanted)
			return;
		const Duration cost = now - m_StepStart;
		// A frame for every refresh isn't possible when drawing takes longer
		// than that: draw as many as go, until it is well below again.
		const auto slowest = m_bTooSlow ? m_Period * 4 / 5 : m_Period * 19 / 20;
		m_iSlowFrames =
		  std::clamp(m_iSlowFrames + (cost >= slowest ? 4 : -1), 0, 60);
		if (m_iSlowFrames >= 40)
			m_bTooSlow = true;
		else if (m_iSlowFrames == 0)
			m_bTooSlow = false;
		if (!m_bActive)
			return;
		m_LastTarget = m_Target;
		if (cost >= m_Period)
			return; // a hitch: nothing to tune
		const Duration want = cost * 5 / 4 + std::chrono::milliseconds(1);
		// Up at once when a frame was nearly late. Down slowly: a change of
		// the lead is a change of the frame's age, which is what this avoids.
		if (cost + std::chrono::microseconds(500) > m_Lead)
			m_Lead = std::min(want, m_Period);
		else if (want < m_Lead)
			m_Lead -= (m_Lead - want) / 200;
	}

	// when the next step should start
	[[nodiscard]] Time NextStep(Time now, Duration stepTime) const
	{
		if (!m_bActive)
			return now;
		const Time next = m_StepStart + stepTime;
		const Time drawAt = NextTarget(now) - m_Lead;
		if (drawAt <= next + std::chrono::microseconds(300))
			return std::max(now, drawAt);
		return std::max(now, next);
	}

  private:
	// the first refresh to come that has no frame yet
	[[nodiscard]] Time NextTarget(Time now) const
	{
		const Time after = std::max(now, m_LastTarget + m_Period / 2);
		auto periods = (after - m_Refresh) / m_Period;
		Time target = m_Refresh + periods * m_Period;
		while (target <= after)
			target += m_Period;
		return target;
	}

	bool m_bWanted = false;
	bool m_bActive = false;
	bool m_bTooSlow = false;
	int m_iSlowFrames = 0;
	bool m_bDraws = true;
	Time m_StepStart{};
	Time m_Refresh{};
	Time m_Target{};
	Time m_LastTarget{};
	Duration m_Period{ 0 };
	Duration m_Lead{ std::chrono::milliseconds(3) };
};

#ifdef __APPLE__
// LowLevelWindow_MacOSX.mm: false when the display gives no refreshes
bool
GetDisplayRefresh(FramePacer::Time& refresh, FramePacer::Duration& period);

// GameLoop.cpp: the frames are paced, so RageDisplay's frame limit isn't used
bool
AreFramesPaced();

// RageDisplay.cpp: seconds per frame of the frame limit in use, 0 for none
double
GetFrameLimitTime();
#endif

#endif

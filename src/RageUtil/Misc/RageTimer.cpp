/*
 * This can be used in two ways: as a timestamp or as a timer.
 *
 * As a timer,
 * RageTimer Timer;
 * for(;;) {
 *   printf( "Will be approximately: %f", Timer.PeekDeltaTime()) ;
 *   float fDeltaTime = Timer.GetDeltaTime();
 * }
 *
 * or as a timestamp:
 * void foo( RageTimer &timestamp ) {
 *     if( timestamp.IsZero() )
 *         printf( "The timestamp isn't set." );
 *     else
 *         printf( "The timestamp happened %f ago", timestamp.Ago() );
 *     timestamp.Touch();
 *     printf( "Near zero: %f", timestamp.Age() );
 * }
 */

#include "Etterna/Globals/global.h"

#include "RageTimer.h"
#include "RageUtil/Utils/RageUtil.h"

#include <atomic>
#include <chrono>

using SteadyClock = std::chrono::steady_clock;
static std::atomic<bool> g_bManualClock{ false };
static std::atomic<SteadyClock::rep> g_iManualNow{ 0 };
// difference to the system's clock; 0 until something was rendered
static std::atomic<SteadyClock::rep> g_iClockOffset{ 0 };

auto
RageTimer::Now() -> SteadyClock::time_point
{
	if (g_bManualClock.load(std::memory_order_acquire))
		return SteadyClock::time_point(
		  SteadyClock::duration(g_iManualNow.load(std::memory_order_relaxed)));
	return SteadyClock::now() +
		   SteadyClock::duration(
			 g_iClockOffset.load(std::memory_order_relaxed));
}

void
RageTimer::StartManualClock()
{
	SetManualNow(Now());
	g_bManualClock.store(true, std::memory_order_release);
}

void
RageTimer::SetManualNow(SteadyClock::time_point now)
{
	g_iManualNow.store(now.time_since_epoch().count(),
					   std::memory_order_relaxed);
}

void
RageTimer::StopManualClock()
{
	if (!g_bManualClock.load(std::memory_order_relaxed))
		return;
	const auto now = SteadyClock::now().time_since_epoch().count();
	g_iClockOffset.store(g_iManualNow.load(std::memory_order_relaxed) - now,
						 std::memory_order_relaxed);
	g_bManualClock.store(false, std::memory_order_release);
}

const RageTimer RageZeroTimer(0);
static auto g_iStartTime = SteadyClock::now();

float
RageTimer::GetTimeSinceStart()
{
	std::chrono::duration<float> t = Now() - g_iStartTime;
	return t.count();
}

double
RageTimer::GetTimeSinceStart64()
{
	std::chrono::duration<double> t = Now() - g_iStartTime;
	return t.count();
}

float
RageTimer::Ago() const
{
	const RageTimer Now;
	return Now - *this;
}

float
RageTimer::GetDeltaTime()
{
	const RageTimer Now;
	const float diff = Difference(Now, *this);
	*this = Now;
	return diff;
}

RageTimer
RageTimer::operator+(float tm) const
{
	return Sum(*this, tm);
}

float
RageTimer::operator-(const RageTimer& rhs) const
{
	return Difference(*this, rhs);
}

bool
RageTimer::operator<(const RageTimer& rhs) const
{
	return tm < rhs.tm;
}

RageTimer
RageTimer::Sum(const RageTimer& lhs, float tm)
{
	const std::chrono::steady_clock::time_point ret =
		lhs.tm + std::chrono::duration_cast<std::chrono::steady_clock::duration>(std::chrono::duration<float>(tm));
	return RageTimer(ret);
}

float
RageTimer::Difference(const RageTimer& lhs, const RageTimer& rhs)
{
	const std::chrono::duration<float> diff = lhs.tm - rhs.tm;
	return diff.count();
}

#include "Etterna/Singletons/LuaManager.h"
LuaFunction(GetTimeSinceStart, RageTimer::GetTimeSinceStart64())

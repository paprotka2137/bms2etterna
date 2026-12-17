#ifndef HITCH_PROFILER_H
#define HITCH_PROFILER_H

#include <string>

struct lua_State;

/* Finds what makes a frame slow. Off unless the preference HitchLogMs is
 * above 0: then every frame longer than that many milliseconds is written to
 * the log with the time of each part of the game loop, the Lua functions that
 * ran in it (their own time, without the Lua they called) and slow engine
 * work noted with Note() (texture loads and the like). */
namespace HitchProf {
bool
Enabled();

// game loop: the frame starts, a part of it ends, the frame ends
void
BeginFrame();
void
EndPhase(const char* name);
void
EndFrame();

// slow engine work in this frame (shown under the frame if it hitches)
void
Note(const std::string& what, double ms);

// around a Lua call: the function to be called is at stack index funcIdx
struct LuaScope
{
	LuaScope(lua_State* L, int funcIdx);
	~LuaScope();
	LuaScope(const LuaScope&) = delete;
	LuaScope& operator=(const LuaScope&) = delete;

  private:
	bool active = false;
	std::string key;
	double start = 0;
	double childAtStart = 0;
};

// times a block of engine work, noted if it took at least minMs
struct Timer
{
	Timer(std::string what, double minMs = 1.0);
	~Timer();
	// note it now instead of at the end of the block
	void Stop();
	Timer(const Timer&) = delete;
	Timer& operator=(const Timer&) = delete;

  private:
	bool active = false;
	std::string what;
	double minMs = 1.0;
	double start = 0;
};
} // namespace HitchProf

#endif

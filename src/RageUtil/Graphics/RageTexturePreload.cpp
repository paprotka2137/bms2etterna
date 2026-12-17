#include "Etterna/Globals/global.h"
#include "RageTexturePreload.h"
#include "RageSurface.h"
#include "RageTextureManager.h"

#include <condition_variable>
#include <deque>
#include <mutex>
#include <thread>

namespace {
// images nobody asked for again are dropped once there are more than this
const size_t MAX_PENDING = 2;
const size_t MAX_DONE = 2;

struct Done
{
	RageTextureID id;
	bool ok = false; // false: the main thread loads it itself
	RageBitmapTexture::Prepared prep;
};

// (RageTextureID can't be built before the game starts: no static ones here)
std::mutex g_mutex;
std::condition_variable g_cv;
std::thread g_thread;
bool g_stop = false;
std::deque<RageTextureID> g_pending; // newest first
std::deque<RageTextureID> g_busy;	 // the one being read (0 or 1)
std::deque<Done> g_done;			 // oldest first

void
FreeDone(Done& d)
{
	delete d.prep.img;
	d.prep.img = nullptr;
}

void
Worker()
{
	std::unique_lock<std::mutex> lock(g_mutex);
	for (;;) {
		g_cv.wait(lock, [] { return g_stop || !g_pending.empty(); });
		if (g_stop)
			return;
		const auto id = g_pending.front();
		g_pending.pop_front();
		g_busy.push_back(id);
		lock.unlock();

		Done d;
		d.id = id;
		d.ok = RageBitmapTexture::Prepare(id, d.prep, false);

		lock.lock();
		g_busy.clear();
		g_done.push_back(std::move(d));
		while (g_done.size() > MAX_DONE) {
			FreeDone(g_done.front());
			g_done.pop_front();
		}
	}
}
} // namespace

bool
RageTexturePreload::Request(const RageTextureID& id_)
{
	auto id = id_;
	TEXTUREMAN->AdjustTextureID(id);
	if (TEXTUREMAN->IsTextureRegistered(id))
		return true;

	std::lock_guard<std::mutex> lock(g_mutex);
	for (const auto& d : g_done) {
		if (d.id == id)
			return true;
	}
	if (!g_busy.empty() && g_busy.front() == id)
		return false;
	for (auto it = g_pending.begin(); it != g_pending.end(); ++it) {
		if (*it == id) {
			// asked again: it goes first
			g_pending.erase(it);
			break;
		}
	}
	g_pending.push_front(id);
	while (g_pending.size() > MAX_PENDING)
		g_pending.pop_back();
	if (!g_thread.joinable()) {
		g_stop = false;
		g_thread = std::thread(Worker);
	}
	g_cv.notify_one();
	return false;
}

bool
RageTexturePreload::Take(const RageTextureID& id, RageBitmapTexture::Prepared& out)
{
	std::lock_guard<std::mutex> lock(g_mutex);
	for (auto it = g_done.begin(); it != g_done.end(); ++it) {
		if (it->id == id) {
			const auto ok = it->ok;
			if (ok) {
				out = it->prep;
				it->prep.img = nullptr; // the caller owns it now
			} else {
				FreeDone(*it);
			}
			g_done.erase(it);
			return ok;
		}
	}
	return false;
}

void
RageTexturePreload::Shutdown()
{
	{
		std::lock_guard<std::mutex> lock(g_mutex);
		g_stop = true;
		g_pending.clear();
	}
	g_cv.notify_all();
	if (g_thread.joinable())
		g_thread.join();
	std::lock_guard<std::mutex> lock(g_mutex);
	for (auto& d : g_done)
		FreeDone(d);
	g_done.clear();
}

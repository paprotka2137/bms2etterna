#include <random>
#include <algorithm>

#include "ShuffleKinds.h"

using RandomGen = std::mt19937;
extern RandomGen g_RandomNumberGenerator;

void
seed_lua_prng();

inline auto
random_up_to(RandomGen& rng, int limit) -> int
{
	RandomGen::result_type res = rng();
	// Cutting off the incomplete [0,n) chunk at the max value makes the result
	// more evenly distributed. -Kyz
	RandomGen::result_type up_to_max =
	  RandomGen::max() - (RandomGen::max() % limit);
	while (res > up_to_max) {
		res = rng();
	}

	return static_cast<int>(res % limit);
}

// Stage seeds end in this 16 bit tag: multiplayer /random seeds (the room
// server makes them) and, from 0.3.0, every play's. Shuffles on such a seed use
// seeded_shuffle's own Fisher-Yates, which gives the same lanes on every OS;
// std::shuffle differs between libstdc++, MSVC and libc++. Seeds without it are
// from older replays and keep std::shuffle, or the version set for them below.
constexpr unsigned ROOM_SEED_TAG = 0x7B4DU;
inline auto
is_room_seed(int seed) -> bool
{
	return (static_cast<unsigned>(seed) & 0xFFFFU) == ROOM_SEED_TAG;
}

// a seed for a new play
inline auto
make_portable_seed(unsigned random) -> int
{
	return static_cast<int>((random & 0xFFFF0000U) | ROOM_SEED_TAG);
}

// Which std::shuffle an old replay was played on, by its stage seed. Replay
// finds it out from the replay's notes; Default when nothing was set.
enum class ShuffleKind
{
	Default,
	Libstdcxx,
	Msvc,
	Libcxx
};
void
set_shuffle_kind(int stageSeed, ShuffleKind kind);
auto
get_shuffle_kind(int stageSeed) -> ShuffleKind;

// seed is what rng was seeded with, stageSeed the seed of the play: they
// differ on the 2P side of DP and 10K
template<class It>
void
seeded_shuffle(It first, It last, RandomGen& rng, int seed, int stageSeed)
{
	const auto kind = get_shuffle_kind(stageSeed);
	// before 0.3.0 only seed itself was looked at, so the 2P side of a room
	// seed went through std::shuffle
	const auto own =
	  is_room_seed(seed) ||
	  (kind == ShuffleKind::Default && is_room_seed(stageSeed));
	if (!own) {
		switch (kind) {
			case ShuffleKind::Libstdcxx:
				ShuffleKinds::libstdcxx(first, last, rng);
				break;
			case ShuffleKind::Msvc:
				ShuffleKinds::msvc(first, last, rng);
				break;
			case ShuffleKind::Libcxx:
				ShuffleKinds::libcxx(first, last, rng);
				break;
			default:
				std::shuffle(first, last, rng);
				break;
		}
		return;
	}
	for (auto i = static_cast<int>(last - first) - 1; i > 0; --i)
		std::iter_swap(first + i, first + random_up_to(rng, i + 1));
}

template<class It>
void
seeded_shuffle(It first, It last, RandomGen& rng, int seed)
{
	seeded_shuffle(first, last, rng, seed, seed);
}

inline auto
random_up_to(int limit) -> int
{
	return random_up_to(g_RandomNumberGenerator, limit);
}

inline auto
RandomFloat() -> float
{
	return static_cast<float>(g_RandomNumberGenerator() / 4294967296.0);
}

inline auto
RandomFloat(float fLow, float fHigh) -> float
{
	// SCALE() but l1 = 0 and h1 = 1 so simplifies to this
	return (RandomFloat() * (fHigh - fLow)) + fLow;
}

inline auto
RandomInt(int low, int high) -> int
{
	return random_up_to(g_RandomNumberGenerator, high - low + 1) + low;
}

inline auto
RandomInt(int n) -> int
{
	return random_up_to(g_RandomNumberGenerator, n);
}

inline auto
RandomInt(RandomGen& rng, int n) -> int
{
	return random_up_to(rng, n);
}


inline auto
randomf(const float low = -1.F, const float high = 1.F) -> float
{
	return RandomFloat(low, high);
}

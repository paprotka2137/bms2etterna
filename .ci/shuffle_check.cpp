// RANDOM has to give the same lanes on every system (rngthing.h). This checks
// it with the compiler of the machine it runs on: the game's own shuffle
// against a fixed result, and the copy of this system's std::shuffle, which old
// replays need, against the real one.
#include "../src/Etterna/Globals/rngthing.h"

#include <cstdint>
#include <cstdio>
#include <numeric>
#include <vector>

RandomGen g_RandomNumberGenerator;
void
set_shuffle_kind(int, ShuffleKind)
{
}
auto
get_shuffle_kind(int) -> ShuffleKind
{
	return ShuffleKind::Default;
}

int
main()
{
#if defined(_LIBCPP_VERSION)
	const auto* name = "libc++";
	const auto copy = [](auto a, auto b, auto& g) { ShuffleKinds::libcxx(a, b, g); };
#elif defined(_MSC_VER)
	const auto* name = "MSVC";
	const auto copy = [](auto a, auto b, auto& g) { ShuffleKinds::msvc(a, b, g); };
#else
	const auto* name = "libstdc++";
	const auto copy = [](auto a, auto b, auto& g) { ShuffleKinds::libstdcxx(a, b, g); };
#endif
	RandomGen seeds(7);
	std::uint64_t hash = 14695981039346656037ULL;
	auto wrong = 0;
	for (auto i = 0; i < 100000; ++i) {
		const auto raw = static_cast<unsigned>(seeds());
		for (auto n = 2; n <= 16; ++n) {
			std::vector<int> own(n);
			std::iota(own.begin(), own.end(), 0);
			auto real = own;
			auto mine = own;
			const auto seed = make_portable_seed(raw);
			// 2P sides are seeded with the stage seed + 7919
			const auto side = static_cast<int>(static_cast<unsigned>(seed) + 7919U);
			RandomGen a(seed);
			RandomGen b(side);
			seeded_shuffle(own.begin(), own.end(), a, seed);
			seeded_shuffle(own.begin(), own.end(), b, side, seed);
			for (const auto lane : own)
				hash = (hash ^ static_cast<unsigned>(lane)) * 1099511628211ULL;
			RandomGen c(raw);
			RandomGen d(raw);
			std::shuffle(real.begin(), real.end(), c);
			copy(mine.begin(), mine.end(), d);
			wrong += static_cast<int>(real != mine || c != d);
		}
	}
	constexpr std::uint64_t expected = 0xb1c55a8080a156e9ULL;
	std::printf("own shuffle: %016llx, expected %016llx\n",
				static_cast<unsigned long long>(hash),
				static_cast<unsigned long long>(expected));
	std::printf("copy of %s's std::shuffle: %d of 1500000 differ\n", name, wrong);
	return hash == expected && wrong == 0 ? 0 : 1;
}

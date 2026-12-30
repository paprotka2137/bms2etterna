#ifndef SHUFFLE_KINDS_H
#define SHUFFLE_KINDS_H

#include <algorithm>
#include <cstdint>
#include <random>
#include <utility>

/* std::shuffle is written differently in each standard library, so one seed
 * gave other lanes on Linux, Windows and macOS. These are the three versions
 * as our own code, the same on every system: a replay saved on another system
 * can be rebuilt with the version it was played on (ReplayShuffle in
 * Replay.cpp). They only have to match std::shuffle(first, last,
 * std::mt19937&) over a few lanes. New plays don't use them, see
 * seeded_shuffle in rngthing.h. */
namespace ShuffleKinds {

inline auto
draw32(std::mt19937& rng) -> uint32_t
{
	return static_cast<uint32_t>(rng());
}

// libstdc++ (GCC 11 and newer): [0, range), Lemire's method
inline auto
libstdcxx_below(std::mt19937& rng, uint32_t range) -> uint32_t
{
	auto product = static_cast<uint64_t>(draw32(rng)) * range;
	auto low = static_cast<uint32_t>(product);
	if (low < range) {
		const uint32_t threshold = (0U - range) % range;
		while (low < threshold) {
			product = static_cast<uint64_t>(draw32(rng)) * range;
			low = static_cast<uint32_t>(product);
		}
	}
	return static_cast<uint32_t>(product >> 32U);
}

template<class It>
void
libstdcxx(It first, It last, std::mt19937& rng)
{
	const auto n = static_cast<uint32_t>(last - first);
	if (n < 2)
		return;
	uint32_t i = 1;
	// two swaps from each number drawn, the odd one out first
	if (n % 2 == 0) {
		std::iter_swap(first + i, first + libstdcxx_below(rng, 2));
		++i;
	}
	while (i < n) {
		const auto range = i + 1;
		const auto x = libstdcxx_below(rng, range * (range + 1));
		std::iter_swap(first + i, first + x / (range + 1));
		++i;
		std::iter_swap(first + i, first + x % (range + 1));
		++i;
	}
}

// MSVC: 64 bits from two numbers, [0, index) by remainder
inline auto
msvc_below(std::mt19937& rng, uint64_t index) -> uint64_t
{
	for (;;) {
		uint64_t ret = 0;
		uint64_t mask = 0;
		while (mask < index - 1) {
			ret = (ret << 32U) | draw32(rng);
			mask = (mask << 32U) | 0xFFFFFFFFU;
		}
		if (ret / index < mask / index || mask % index == index - 1)
			return ret % index;
	}
}

template<class It>
void
msvc(It first, It last, std::mt19937& rng)
{
	const auto n = static_cast<uint32_t>(last - first);
	for (uint32_t i = 1; i < n; ++i) {
		const auto off = msvc_below(rng, i + 1);
		if (off != i)
			std::iter_swap(first + i, first + off);
	}
}

// libc++ (macOS): as many bits as needed, drawn again when too high
inline auto
libcxx_below(std::mt19937& rng, uint32_t range) -> uint32_t
{
	if (range <= 1)
		return 0;
	uint32_t mask = 1;
	while (mask < range - 1)
		mask = mask * 2 + 1;
	for (;;) {
		const auto x = draw32(rng) & mask;
		if (x < range)
			return x;
	}
}

template<class It>
void
libcxx(It first, It last, std::mt19937& rng)
{
	auto d = static_cast<uint32_t>(last - first);
	for (; d > 1; ++first, --d) {
		const auto i = libcxx_below(rng, d);
		if (i != 0)
			std::iter_swap(first, first + i);
	}
}

}

#endif

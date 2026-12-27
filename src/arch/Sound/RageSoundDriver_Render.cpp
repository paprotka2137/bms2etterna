#include "Etterna/Globals/global.h"
#include "RageSoundDriver_Render.h"

#include <algorithm>
#include <cmath>

RageSoundDriver_Render::RageSoundDriver_Render(int iSampleRate,
											   int64_t iPosition)
  : m_iSampleRate(iSampleRate)
  , m_iBasePosition(iPosition)
  , m_Start(RageTimer::Now())
  , m_iMixed(0)
{
	m_bDecodesItself = true;
}

int64_t
RageSoundDriver_Render::GetPosition() const
{
	const std::chrono::duration<double> passed = RageTimer::Now() - m_Start;
	return m_iBasePosition + std::llround(passed.count() * m_iSampleRate);
}

const std::vector<float>&
RageSoundDriver_Render::MixUntil(double fSeconds)
{
	const int64_t iEnd = std::llround(fSeconds * m_iSampleRate);
	m_vMixed.clear();
	while (m_iMixed < iEnd) {
		// less than the decode buffer, so there is always enough in it
		const int iFrames =
		  static_cast<int>(std::min<int64_t>(iEnd - m_iMixed, 1024));
		DecodeNow();
		const auto iAt = m_vMixed.size();
		m_vMixed.resize(iAt + iFrames * 2);
		Mix(m_vMixed.data() + iAt,
			iFrames,
			m_iBasePosition + m_iMixed,
			GetPosition());
		m_iMixed += iFrames;
	}
	return m_vMixed;
}

#include "Etterna/Globals/global.h"
#include "VideoWriter_FFMpeg.h"

#include "Core/Services/Locator.hpp"
#include "RageUtil/Utils/RageUtil.h"

#include <algorithm>
#include <cmath>
#include <cstring>

namespace avcodec {
extern "C" {
#include <libavcodec/avcodec.h>
#include <libavformat/avformat.h>
#include <libavutil/cpu.h>
#include <libavutil/opt.h>
#include <libswscale/swscale.h>
}
};

namespace {
constexpr int channels = 2;
/* Pictures waiting to be converted: 8 MB each at 1080p. */
constexpr size_t max_queued_pictures = 4;
/* Converted ones waiting for one encoder: 3 MB each. */
constexpr size_t max_queued_planar = 6;

std::string
AVError(int iError)
{
	char buf[256] = "";
	avcodec::av_strerror(iError, buf, sizeof(buf));
	return buf;
}

/* RGB -> BT.709 limited range YUV 4:2:0, two rows at a time. swscale does the
 * same several times slower than the whole rest of the work. */
template<int R, int B>
void
ConvertRows(const uint8_t* __restrict pTop,
			const uint8_t* __restrict pBottom,
			int iWidth,
			uint8_t* __restrict pTopY,
			uint8_t* __restrict pBottomY,
			uint8_t* __restrict pU,
			uint8_t* __restrict pV,
			uint16_t* __restrict pSums)
{
	const auto luma = [iWidth](const uint8_t* __restrict p,
							   uint8_t* __restrict pOut) {
		for (int x = 0; x < iWidth; ++x) {
			const auto y = static_cast<uint16_t>(
			  47 * p[x * 4 + R] + 157 * p[x * 4 + 1] + 16 * p[x * 4 + B] + 128);
			pOut[x] = static_cast<uint8_t>((y >> 8) + 16);
		}
	};
	luma(pTop, pTopY);
	luma(pBottom, pBottomY);

	/* The color sample sits on the left pixel of the two, so it takes both
	 * rows and 1 2 1 of the columns around it. One extra column on each side
	 * repeats the edge. */
	uint16_t* const __restrict pR = pSums + 1;
	uint16_t* const __restrict pG = pR + iWidth + 2;
	uint16_t* const __restrict pB = pG + iWidth + 2;
	for (int x = 0; x < iWidth; ++x) {
		pR[x] = static_cast<uint16_t>(pTop[x * 4 + R] + pBottom[x * 4 + R]);
		pG[x] = static_cast<uint16_t>(pTop[x * 4 + 1] + pBottom[x * 4 + 1]);
		pB[x] = static_cast<uint16_t>(pTop[x * 4 + B] + pBottom[x * 4 + B]);
	}
	pR[-1] = pR[0];
	pG[-1] = pG[0];
	pB[-1] = pB[0];
	for (int x = 0; x < iWidth / 2; ++x) {
		const int i = x * 2;
		const int r = pR[i - 1] + 2 * pR[i] + pR[i + 1];
		const int g = pG[i - 1] + 2 * pG[i] + pG[i + 1];
		const int b = pB[i - 1] + 2 * pB[i] + pB[i + 1];
		// the sums are 8 times too big
		pU[x] = static_cast<uint8_t>(
		  (-26 * r - 86 * g + 112 * b + (128 << 11) + 1024) >> 11);
		pV[x] = static_cast<uint8_t>(
		  (112 * r - 102 * g - 10 * b + (128 << 11) + 1024) >> 11);
	}
}
}

/* A picture the way H.264 wants it: brightness, and color in half the size. */
struct VideoWriter::Planar
{
	std::vector<uint8_t> vData;
	int iWidth = 0, iHeight = 0;
	uint8_t* pPlane[3] = {};
	int iStride[3] = {};

	void SetSize(int iNewWidth, int iNewHeight)
	{
		if (iWidth == iNewWidth && iHeight == iNewHeight)
			return;
		iWidth = iNewWidth;
		iHeight = iNewHeight;
		iStride[0] = (iWidth + 63) & ~63;
		iStride[1] = iStride[2] = iStride[0] / 2;
		const size_t iLuma = static_cast<size_t>(iStride[0]) * iHeight;
		const size_t iChroma =
		  static_cast<size_t>(iStride[1]) * ((iHeight + 1) / 2);
		vData.resize(iLuma + iChroma * 2 + 64 + 64);
		pPlane[0] = reinterpret_cast<uint8_t*>(
		  (reinterpret_cast<uintptr_t>(vData.data()) + 63) &
		  ~static_cast<uintptr_t>(63));
		pPlane[1] = pPlane[0] + iLuma;
		pPlane[2] = pPlane[1] + iChroma;
	}

	/* An odd last row or column is left out: H.264 in 4:2:0 has none. */
	void Convert(const Picture& picture, std::vector<uint16_t>& vSums)
	{
		SetSize(picture.iWidth & ~1, picture.iHeight & ~1);
		vSums.resize((static_cast<size_t>(iWidth) + 2) * 3);
		const uint8_t* pSource = picture.vPixels.data();
		ptrdiff_t iPitch = picture.iPitch;
		if (picture.bBottomUp) {
			pSource += iPitch * (picture.iHeight - 1);
			iPitch = -iPitch;
		}
		const auto convert =
		  picture.order == ORDER_BGRA ? &ConvertRows<2, 0> : &ConvertRows<0, 2>;
		for (int y = 0; y < iHeight; y += 2)
			convert(pSource + iPitch * y,
					pSource + iPitch * (y + 1),
					iWidth,
					pPlane[0] + static_cast<ptrdiff_t>(iStride[0]) * y,
					pPlane[0] + static_cast<ptrdiff_t>(iStride[0]) * (y + 1),
					pPlane[1] + static_cast<ptrdiff_t>(iStride[1]) * (y / 2),
					pPlane[2] + static_cast<ptrdiff_t>(iStride[2]) * (y / 2),
					vSums.data());
	}
};

/* One output file. Everything but Open and the destructor runs in the
 * thread of this output. */
struct VideoWriter::Encoder
{
	struct Work
	{
		std::shared_ptr<Planar> pPicture;
		std::shared_ptr<const std::vector<float>> pSound;
	};
	// all of this under the writer's m_Mutex
	std::deque<Work> m_Work;
	size_t m_iQueuedPictures = 0;
	bool m_bLastWork = false;
	std::thread m_Thread;

	Output m_Output;
	int m_iFPS = 60;
	int m_iSampleRate = 44100;

	avcodec::AVFormatContext* m_pFormat = nullptr;
	avcodec::AVStream* m_pVideo = nullptr;
	avcodec::AVStream* m_pAudio = nullptr;
	avcodec::SwsContext* m_pScaler = nullptr;
	int m_iScalerWidth = 0, m_iScalerHeight = 0;
	avcodec::AVFrame* m_pFrame = nullptr;
	Planar m_Scaled;
	std::shared_ptr<Planar> m_pScaledFrom; // what is in m_Scaled
	bool m_bHeaderWritten = false;
	int64_t m_iVideoFrames = 0;

	avcodec::AVFrame* m_pAudioFrame = nullptr;
	std::vector<uint8_t> m_vAudioData;
	int m_iAudioFrameSize = 1024;
	std::vector<float> m_vAudio;
	size_t m_iAudioRead = 0;
	int64_t m_iAudioFrames = 0;

	~Encoder()
	{
		if (m_pScaler != nullptr)
			avcodec::sws_freeContext(m_pScaler);
		if (m_pFrame != nullptr)
			avcodec::av_frame_free(&m_pFrame);
		if (m_pAudioFrame != nullptr)
			avcodec::av_frame_free(&m_pAudioFrame);
		if (m_pVideo != nullptr)
			avcodec::avcodec_close(m_pVideo->codec);
		if (m_pAudio != nullptr)
			avcodec::avcodec_close(m_pAudio->codec);
		if (m_pFormat != nullptr) {
			if (m_pFormat->pb != nullptr)
				avcodec::avio_close(m_pFormat->pb);
			avcodec::avformat_free_context(m_pFormat);
		}
	}

	std::string Open()
	{
		int iRet = avcodec::avformat_alloc_output_context2(
		  &m_pFormat, nullptr, "mp4", m_Output.sPath.c_str());
		if (iRet < 0 || m_pFormat == nullptr)
			return "no mp4 writer: " + AVError(iRet);

		auto sError = OpenVideo();
		if (!sError.empty())
			return sError;
		sError = OpenAudio();
		if (!sError.empty())
			return sError;

		iRet = avcodec::avio_open(
		  &m_pFormat->pb, m_Output.sPath.c_str(), AVIO_FLAG_WRITE);
		if (iRet < 0)
			return "can't write " + m_Output.sPath + ": " + AVError(iRet);

		/* The index goes to the front, so the file plays while it is still
		 * downloading (Discord, browsers). */
		avcodec::AVDictionary* pOptions = nullptr;
		avcodec::av_dict_set(&pOptions, "movflags", "faststart", 0);
		iRet = avcodec::avformat_write_header(m_pFormat, &pOptions);
		avcodec::av_dict_free(&pOptions);
		if (iRet < 0)
			return "can't start the file: " + AVError(iRet);
		m_bHeaderWritten = true;
		return {};
	}

	std::string OpenVideo()
	{
		auto* pCodec = avcodec::avcodec_find_encoder_by_name("libx264");
		const bool bH264 = pCodec != nullptr;
		if (!bH264)
			pCodec = avcodec::avcodec_find_encoder(avcodec::AV_CODEC_ID_MPEG4);
		if (pCodec == nullptr)
			return "no video encoder";

		m_pVideo = avcodec::avformat_new_stream(m_pFormat, pCodec);
		if (m_pVideo == nullptr)
			return "no video stream";

		auto* c = m_pVideo->codec;
		c->width = m_Output.iWidth;
		c->height = m_Output.iHeight;
		c->time_base.num = 1;
		c->time_base.den = m_iFPS;
		m_pVideo->time_base = c->time_base;
		m_pVideo->avg_frame_rate.num = m_iFPS;
		m_pVideo->avg_frame_rate.den = 1;
		c->pix_fmt = avcodec::AV_PIX_FMT_YUV420P;
		c->gop_size = m_iFPS * 4;
		c->thread_count = 0;
		c->colorspace = avcodec::AVCOL_SPC_BT709;
		c->color_primaries = avcodec::AVCOL_PRI_BT709;
		c->color_trc = avcodec::AVCOL_TRC_BT709;
		c->color_range = avcodec::AVCOL_RANGE_MPEG;
		if (m_pFormat->oformat->flags & AVFMT_GLOBALHEADER)
			c->flags |= CODEC_FLAG_GLOBAL_HEADER;

		if (m_Output.iVideoBitrate > 0) {
			c->bit_rate = m_Output.iVideoBitrate;
			c->rc_max_rate = m_Output.iVideoBitrate * 2;
			c->rc_buffer_size = m_Output.iVideoBitrate * 4;
		}
		if (bH264) {
			avcodec::av_opt_set(
			  c->priv_data, "preset", m_Output.sPreset.c_str(), 0);
			avcodec::av_opt_set(c->priv_data, "profile", "high", 0);
			/* This FFmpeg does not tell x264 about the colors. Players guess
			 * the same for a big picture, but not all of them for a small one. */
			std::string sOptions =
			  "colorprim=bt709:transfer=bt709:colormatrix=bt709:fullrange=off";
			/* Above 51 x264 blurs the picture to save bits, and its AVX2 code
			 * for that crashes in our Windows DLL (memory not aligned to 32
			 * bytes). */
			sOptions += ":qpmax=51";
#ifdef _WIN32
			// the same could wait in other AVX2 functions of that DLL
			if (avcodec::av_get_cpu_flags() & AV_CPU_FLAG_AVX)
				sOptions += ":asm=AVX";
#endif
			avcodec::av_opt_set(
			  c->priv_data, "x264opts", sOptions.c_str(), 0);
			if (m_Output.iVideoBitrate <= 0)
				avcodec::av_opt_set(c->priv_data,
									"crf",
									std::to_string(m_Output.iQuality).c_str(),
									0);
		} else if (m_Output.iVideoBitrate <= 0) {
			c->flags |= CODEC_FLAG_QSCALE;
			c->global_quality = FF_QP2LAMBDA * 3;
		}

		const int iRet = avcodec::avcodec_open2(c, pCodec, nullptr);
		if (iRet < 0)
			return std::string("can't start ") + pCodec->name + ": " +
				   AVError(iRet);

		m_pFrame = avcodec::av_frame_alloc();
		m_pFrame->format = c->pix_fmt;
		m_pFrame->width = c->width;
		m_pFrame->height = c->height;
		return {};
	}

	std::string OpenAudio()
	{
		auto* pCodec = avcodec::avcodec_find_encoder_by_name("libvo_aacenc");
		if (pCodec == nullptr)
			pCodec = avcodec::avcodec_find_encoder(avcodec::AV_CODEC_ID_AAC);
		if (pCodec == nullptr)
			return "no sound encoder";

		m_pAudio = avcodec::avformat_new_stream(m_pFormat, pCodec);
		if (m_pAudio == nullptr)
			return "no sound stream";

		auto* c = m_pAudio->codec;
		c->sample_fmt = pCodec->sample_fmts != nullptr
						  ? pCodec->sample_fmts[0]
						  : avcodec::AV_SAMPLE_FMT_S16;
		c->sample_rate = m_iSampleRate;
		c->channels = channels;
		c->channel_layout = AV_CH_LAYOUT_STEREO;
		c->bit_rate = m_Output.iAudioBitrate;
		c->time_base.num = 1;
		c->time_base.den = m_iSampleRate;
		m_pAudio->time_base = c->time_base;
		c->strict_std_compliance = FF_COMPLIANCE_EXPERIMENTAL;
		if (m_pFormat->oformat->flags & AVFMT_GLOBALHEADER)
			c->flags |= CODEC_FLAG_GLOBAL_HEADER;

		if (c->sample_fmt != avcodec::AV_SAMPLE_FMT_S16 &&
			c->sample_fmt != avcodec::AV_SAMPLE_FMT_FLTP)
			return "the sound encoder wants an unknown format";

		const int iRet = avcodec::avcodec_open2(c, pCodec, nullptr);
		if (iRet < 0)
			return std::string("can't start ") + pCodec->name + ": " +
				   AVError(iRet);

		m_iAudioFrameSize = c->frame_size > 0 ? c->frame_size : 1024;
		m_pAudioFrame = avcodec::av_frame_alloc();
		m_pAudioFrame->nb_samples = m_iAudioFrameSize;
		m_pAudioFrame->format = c->sample_fmt;
		m_pAudioFrame->channel_layout = c->channel_layout;
		m_pAudioFrame->sample_rate = c->sample_rate;
		const int iSize = avcodec::av_samples_get_buffer_size(
		  nullptr, channels, m_iAudioFrameSize, c->sample_fmt, 0);
		m_vAudioData.resize(iSize);
		avcodec::avcodec_fill_audio_frame(m_pAudioFrame,
										  channels,
										  c->sample_fmt,
										  m_vAudioData.data(),
										  iSize,
										  0);
		return {};
	}

	std::string Write(avcodec::AVPacket& packet, avcodec::AVStream* pStream)
	{
		const auto& from = pStream->codec->time_base;
		const auto& to = pStream->time_base;
		if (packet.pts != static_cast<int64_t>(AV_NOPTS_VALUE))
			packet.pts = avcodec::av_rescale_q(packet.pts, from, to);
		if (packet.dts != static_cast<int64_t>(AV_NOPTS_VALUE))
			packet.dts = avcodec::av_rescale_q(packet.dts, from, to);
		if (packet.duration > 0)
			packet.duration = static_cast<int>(
			  avcodec::av_rescale_q(packet.duration, from, to));
		packet.stream_index = pStream->index;
		const int iRet = avcodec::av_interleaved_write_frame(m_pFormat, &packet);
		avcodec::av_free_packet(&packet);
		if (iRet < 0)
			return "can't write the file (disk full?): " + AVError(iRet);
		return {};
	}

	std::string Scale(const Planar& picture)
	{
		if (m_pScaler == nullptr || m_iScalerWidth != picture.iWidth ||
			m_iScalerHeight != picture.iHeight) {
			if (m_pScaler != nullptr)
				avcodec::sws_freeContext(m_pScaler);
			m_pScaler = avcodec::sws_getContext(picture.iWidth,
												picture.iHeight,
												avcodec::AV_PIX_FMT_YUV420P,
												m_Output.iWidth,
												m_Output.iHeight,
												avcodec::AV_PIX_FMT_YUV420P,
												SWS_BICUBIC,
												nullptr,
												nullptr,
												nullptr);
			if (m_pScaler == nullptr)
				return "can't scale the picture";
			m_iScalerWidth = picture.iWidth;
			m_iScalerHeight = picture.iHeight;
			m_Scaled.SetSize(m_Output.iWidth, m_Output.iHeight);
		}
		avcodec::sws_scale(m_pScaler,
						   picture.pPlane,
						   picture.iStride,
						   0,
						   picture.iHeight,
						   m_Scaled.pPlane,
						   m_Scaled.iStride);
		return {};
	}

	std::string AddPicture(const std::shared_ptr<Planar>& pPicture)
	{
		const Planar* pUse = pPicture.get();
		if (pPicture->iWidth != m_Output.iWidth ||
			pPicture->iHeight != m_Output.iHeight) {
			if (pPicture != m_pScaledFrom) {
				const auto sError = Scale(*pPicture);
				if (!sError.empty())
					return sError;
				m_pScaledFrom = pPicture;
			}
			pUse = &m_Scaled;
		}
		for (int i = 0; i < 3; ++i) {
			m_pFrame->data[i] = pUse->pPlane[i];
			m_pFrame->linesize[i] = pUse->iStride[i];
		}
		m_pFrame->pts = m_iVideoFrames++;
		m_pFrame->pict_type = avcodec::AV_PICTURE_TYPE_NONE;
		bool bGot = false;
		return EncodeVideo(m_pFrame, bGot);
	}

	std::string EncodeVideo(avcodec::AVFrame* pFrame, bool& bGot)
	{
		avcodec::AVPacket packet;
		avcodec::av_init_packet(&packet);
		packet.data = nullptr;
		packet.size = 0;
		int iGot = 0;
		const int iRet = avcodec::avcodec_encode_video2(
		  m_pVideo->codec, &packet, pFrame, &iGot);
		if (iRet < 0)
			return "video encoding failed: " + AVError(iRet);
		bGot = iGot != 0;
		if (!bGot)
			return {};
		if (packet.duration == 0)
			packet.duration = 1;
		return Write(packet, m_pVideo);
	}

	std::string EncodeAudio(avcodec::AVFrame* pFrame, bool& bGot)
	{
		avcodec::AVPacket packet;
		avcodec::av_init_packet(&packet);
		packet.data = nullptr;
		packet.size = 0;
		int iGot = 0;
		const int iRet = avcodec::avcodec_encode_audio2(
		  m_pAudio->codec, &packet, pFrame, &iGot);
		if (iRet < 0)
			return "sound encoding failed: " + AVError(iRet);
		bGot = iGot != 0;
		return bGot ? Write(packet, m_pAudio) : std::string();
	}

	std::string AddAudio(const std::vector<float>& vSamples, bool bLast)
	{
		m_vAudio.insert(m_vAudio.end(), vSamples.begin(), vSamples.end());
		const size_t iNeeded = m_iAudioFrameSize * channels;
		if (bLast && (m_vAudio.size() - m_iAudioRead) % iNeeded != 0) {
			const auto iRest = (m_vAudio.size() - m_iAudioRead) % iNeeded;
			m_vAudio.resize(m_vAudio.size() + iNeeded - iRest, 0.f);
		}
		while (m_vAudio.size() - m_iAudioRead >= iNeeded) {
			const float* p = m_vAudio.data() + m_iAudioRead;
			if (m_pAudioFrame->format == avcodec::AV_SAMPLE_FMT_S16) {
				auto* pOut = reinterpret_cast<int16_t*>(m_vAudioData.data());
				for (size_t i = 0; i < iNeeded; ++i)
					pOut[i] = static_cast<int16_t>(
					  lrintf(std::clamp(p[i], -1.f, 1.f) * 32767.f));
			} else {
				for (int c = 0; c < channels; ++c) {
					auto* pOut =
					  reinterpret_cast<float*>(m_pAudioFrame->data[c]);
					for (int i = 0; i < m_iAudioFrameSize; ++i)
						pOut[i] = std::clamp(p[i * channels + c], -1.f, 1.f);
				}
			}
			m_iAudioRead += iNeeded;
			m_pAudioFrame->pts = m_iAudioFrames;
			m_iAudioFrames += m_iAudioFrameSize;
			bool bGot = false;
			const auto sError = EncodeAudio(m_pAudioFrame, bGot);
			if (!sError.empty())
				return sError;
		}
		m_vAudio.erase(m_vAudio.begin(), m_vAudio.begin() + m_iAudioRead);
		m_iAudioRead = 0;
		return {};
	}

	std::string Close()
	{
		std::string sError;
		for (bool bGot = true; bGot && sError.empty();) {
			bGot = false;
			sError = EncodeVideo(nullptr, bGot);
		}
		if (m_pAudio->codec->codec->capabilities & CODEC_CAP_DELAY) {
			for (bool bGot = true; bGot && sError.empty();) {
				bGot = false;
				sError = EncodeAudio(nullptr, bGot);
			}
		}
		if (!sError.empty())
			return sError;
		const int iRet = avcodec::av_write_trailer(m_pFormat);
		if (iRet < 0)
			return "can't finish the file: " + AVError(iRet);
		return {};
	}
};

VideoWriter::VideoWriter(const Settings& settings)
  : m_Settings(settings)
{
}

std::unique_ptr<VideoWriter>
VideoWriter::Open(const Settings& settings, std::string& sError)
{
	avcodec::av_register_all();
	avcodec::av_log_set_level(AV_LOG_ERROR);

	std::unique_ptr<VideoWriter> pWriter(new VideoWriter(settings));
	for (const auto& output : settings.vOutputs) {
		auto pEncoder = std::make_unique<Encoder>();
		pEncoder->m_Output = output;
		pEncoder->m_iFPS = settings.iFPS;
		pEncoder->m_iSampleRate = settings.iSampleRate;
		sError = pEncoder->Open();
		if (!sError.empty())
			return nullptr;
		pWriter->m_vEncoders.push_back(std::move(pEncoder));
	}
	auto* p = pWriter.get();
	for (auto& pEncoder : p->m_vEncoders)
		pEncoder->m_Thread =
		  std::thread([p, e = pEncoder.get()] { p->RunEncoder(*e); });
	p->m_Thread = std::thread([p] { p->Run(); });
	return pWriter;
}

VideoWriter::~VideoWriter()
{
	if (m_Thread.joinable()) {
		if (!m_bDone)
			Abort();
		m_Thread.join();
	}
	// goes back to m_vFree, which is destroyed before it
	m_pLast.reset();
}

std::unique_ptr<VideoWriter::Picture>
VideoWriter::GetPicture()
{
	std::lock_guard<std::mutex> lock(m_Mutex);
	if (m_vFree.empty())
		return std::make_unique<Picture>();
	auto pPicture = std::move(m_vFree.back());
	m_vFree.pop_back();
	return pPicture;
}

void
VideoWriter::PushVideo(Item&& item)
{
	std::unique_lock<std::mutex> lock(m_Mutex);
	m_Changed.wait(lock, [this] {
		return m_iQueuedPictures < max_queued_pictures || m_bDone || m_bAbort;
	});
	if (m_bDone || m_bAbort)
		return;
	++m_iQueuedPictures;
	m_Queue.push_back(std::move(item));
	m_Changed.notify_all();
}

void
VideoWriter::AddFrame(std::unique_ptr<Picture> pPicture)
{
	Item item;
	// a picture nobody uses any more goes back to GetPicture
	item.pPicture = std::shared_ptr<Picture>(
	  pPicture.release(), [this](Picture* p) {
		  std::lock_guard<std::mutex> lock(m_Mutex);
		  m_vFree.emplace_back(p);
	  });
	m_pLast = item.pPicture;
	PushVideo(std::move(item));
}

void
VideoWriter::RepeatFrame()
{
	if (m_pLast == nullptr)
		return;
	Item item;
	item.pPicture = m_pLast;
	PushVideo(std::move(item));
}

void
VideoWriter::AddSound(const float* pSamples, int iFrames)
{
	Item item;
	item.vSound.assign(pSamples, pSamples + iFrames * channels);
	std::lock_guard<std::mutex> lock(m_Mutex);
	if (m_bDone)
		return;
	m_Queue.push_back(std::move(item));
	m_Changed.notify_all();
}

void
VideoWriter::Finish()
{
	m_pLast.reset();
	std::lock_guard<std::mutex> lock(m_Mutex);
	m_bFinish = true;
	m_Changed.notify_all();
}

void
VideoWriter::Abort()
{
	m_pLast.reset();
	std::lock_guard<std::mutex> lock(m_Mutex);
	m_bAbort = true;
	m_Changed.notify_all();
}

std::string
VideoWriter::GetError()
{
	std::lock_guard<std::mutex> lock(m_Mutex);
	return m_sError;
}

void
VideoWriter::Fail(const std::string& sError)
{
	Locator::getLogger()->warn("VideoWriter: {}", sError);
	std::lock_guard<std::mutex> lock(m_Mutex);
	if (m_sError.empty())
		m_sError = sError;
	m_bFailed = true;
	m_Changed.notify_all();
}

std::shared_ptr<VideoWriter::Planar>
VideoWriter::GetPlanar()
{
	std::unique_ptr<Planar> pPlanar;
	{
		std::lock_guard<std::mutex> lock(m_Mutex);
		if (!m_vFreePlanar.empty()) {
			pPlanar = std::move(m_vFreePlanar.back());
			m_vFreePlanar.pop_back();
		}
	}
	if (pPlanar == nullptr)
		pPlanar = std::make_unique<Planar>();
	return std::shared_ptr<Planar>(pPlanar.release(), [this](Planar* p) {
		std::lock_guard<std::mutex> lock(m_Mutex);
		m_vFreePlanar.emplace_back(p);
	});
}

/* Many keysounds at once add up to more than the loudest possible sample.
 * Instead of cutting the peaks off, turn the sound down around them.
 *
 * Works on blocks. The gain moves in a straight line between two block edges,
 * and at an edge it is low enough for the blocks on both sides, so no sample
 * is ever too loud. This needs the block after the current one, so one block
 * is always kept back; the output is not delayed. */
void
VideoWriter::Limit(const std::vector<float>& vIn, bool bLast)
{
	constexpr size_t block = 128 * channels;
	constexpr float loudest = 0.97f;
	// from silence to full volume in about half a second
	const float fRelease = 256.f / m_Settings.iSampleRate;

	m_vLimited.clear();
	m_vPending.insert(m_vPending.end(), vIn.begin(), vIn.end());

	const auto needed = [&](size_t iBegin, size_t iEnd) {
		float fPeak = 0.f;
		for (size_t i = iBegin; i < iEnd; ++i)
			fPeak = std::max(fPeak, std::fabs(m_vPending[i]));
		return fPeak > loudest ? loudest / fPeak : 1.f;
	};

	size_t iRead = 0;
	const auto process = [&](size_t iEnd, float fNextNeeded) {
		const float fNeeded = needed(iRead, iEnd);
		const float fNext =
		  std::min({ fNeeded, fNextNeeded, m_fGain + fRelease });
		// the very first block has no edge before it
		const float fFrom = std::min(m_fGain, fNeeded);
		const auto iFrames = (iEnd - iRead) / channels;
		for (size_t i = 0; i < iFrames; ++i) {
			const float fGain = fFrom + (fNext - fFrom) * i / iFrames;
			for (int c = 0; c < channels; ++c)
				m_vLimited.push_back(m_vPending[iRead + i * channels + c] *
									 fGain);
		}
		m_fGain = fNext;
		iRead = iEnd;
	};

	while (m_vPending.size() - iRead >= block * 2)
		process(iRead + block, needed(iRead + block, iRead + block * 2));
	if (bLast) {
		while (m_vPending.size() > iRead)
			process(std::min(iRead + block, m_vPending.size()), 1.f);
	}
	m_vPending.erase(m_vPending.begin(), m_vPending.begin() + iRead);
}

void
VideoWriter::RunEncoder(Encoder& encoder)
{
	while (!m_bAbort && !m_bFailed) {
		Encoder::Work work;
		{
			std::unique_lock<std::mutex> lock(m_Mutex);
			m_Changed.wait(lock, [&] {
				return !encoder.m_Work.empty() || encoder.m_bLastWork ||
					   m_bAbort || m_bFailed;
			});
			if (m_bAbort || m_bFailed)
				return;
			if (encoder.m_Work.empty())
				break;
			work = std::move(encoder.m_Work.front());
			encoder.m_Work.pop_front();
			if (work.pPicture != nullptr) {
				--encoder.m_iQueuedPictures;
				m_Changed.notify_all();
			}
		}
		const auto sError = work.pPicture != nullptr
							  ? encoder.AddPicture(work.pPicture)
							  : encoder.AddAudio(*work.pSound, false);
		if (!sError.empty())
			Fail(sError);
	}

	if (m_bAbort || m_bFailed)
		return;
	auto sError = encoder.AddAudio({}, true);
	if (sError.empty())
		sError = encoder.Close();
	if (!sError.empty())
		Fail(sError);
}

void
VideoWriter::Run()
{
	const auto addSound = [this](const std::vector<float>& vSound, bool bLast) {
		Limit(vSound, bLast);
		const auto pSound =
		  std::make_shared<const std::vector<float>>(m_vLimited);
		std::lock_guard<std::mutex> lock(m_Mutex);
		for (auto& pEncoder : m_vEncoders)
			pEncoder->m_Work.push_back({ nullptr, pSound });
		m_Changed.notify_all();
	};

	std::shared_ptr<Picture> pConvertedFrom;
	std::shared_ptr<Planar> pConverted;
	std::vector<uint16_t> vSums;

	while (!m_bAbort && !m_bFailed) {
		Item item;
		{
			std::unique_lock<std::mutex> lock(m_Mutex);
			m_Changed.wait(lock, [this] {
				return !m_Queue.empty() || m_bFinish || m_bAbort || m_bFailed;
			});
			if (m_Queue.empty() || m_bAbort || m_bFailed)
				break;
			item = std::move(m_Queue.front());
			m_Queue.pop_front();
			if (item.pPicture != nullptr) {
				--m_iQueuedPictures;
				m_Changed.notify_all();
			}
		}

		if (item.pPicture == nullptr) {
			addSound(item.vSound, false);
			continue;
		}

		if (item.pPicture != pConvertedFrom) {
			pConverted = GetPlanar();
			pConverted->Convert(*item.pPicture, vSums);
			pConvertedFrom = item.pPicture;
		}
		for (auto& pEncoder : m_vEncoders) {
			std::unique_lock<std::mutex> lock(m_Mutex);
			m_Changed.wait(lock, [&] {
				return pEncoder->m_iQueuedPictures < max_queued_planar ||
					   m_bAbort || m_bFailed;
			});
			++pEncoder->m_iQueuedPictures;
			pEncoder->m_Work.push_back({ pConverted, nullptr });
			m_Changed.notify_all();
		}
	}

	if (!m_bAbort && !m_bFailed)
		addSound({}, true);
	{
		std::lock_guard<std::mutex> lock(m_Mutex);
		for (auto& pEncoder : m_vEncoders)
			pEncoder->m_bLastWork = true;
		m_Changed.notify_all();
	}
	for (auto& pEncoder : m_vEncoders)
		pEncoder->m_Thread.join();

	// close the files before anyone renames or deletes them, and give back the
	// pictures while m_Mutex and the lists of free ones still exist
	m_vEncoders.clear();
	pConvertedFrom.reset();
	pConverted.reset();
	std::deque<Item> rest;
	{
		std::lock_guard<std::mutex> lock(m_Mutex);
		rest.swap(m_Queue);
		m_iQueuedPictures = 0;
	}
	rest.clear();
	std::lock_guard<std::mutex> lock(m_Mutex);
	m_bDone = true;
	m_Changed.notify_all();
}

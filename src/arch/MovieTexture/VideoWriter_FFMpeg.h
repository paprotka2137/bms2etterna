/* VideoWriter - encodes pictures and sound to mp4 files with the FFmpeg that
 * the game already ships for background movies (H.264 + AAC).
 *
 * Used by ReplayRender. AddFrame and AddSound only queue. One thread converts
 * the pictures and limits the sound, then every output has its own thread that
 * encodes. */

#ifndef VIDEO_WRITER_FFMPEG_H
#define VIDEO_WRITER_FFMPEG_H

#include <atomic>
#include <condition_variable>
#include <cstdint>
#include <deque>
#include <memory>
#include <mutex>
#include <string>
#include <thread>
#include <vector>

class VideoWriter
{
  public:
	enum PixelOrder
	{
		ORDER_RGBA,
		ORDER_BGRA
	};

	struct Output
	{
		std::string sPath; // ASCII, renamed by the caller when finished
		int iWidth = 0;
		int iHeight = 0;
		/* Bits per second. 0: constant quality (iQuality). */
		int iVideoBitrate = 0;
		int iAudioBitrate = 192000;
		int iQuality = 18; // x264 crf
		std::string sPreset = "veryfast";
	};

	struct Settings
	{
		int iFPS = 60;
		int iSampleRate = 44100;
		std::vector<Output> vOutputs;
	};

	/* One picture, 4 bytes per pixel. */
	struct Picture
	{
		std::vector<uint8_t> vPixels;
		int iWidth = 0;
		int iHeight = 0;
		int iPitch = 0;
		PixelOrder order = ORDER_RGBA;
		bool bBottomUp = false;
	};

	/* Null and sError on failure. */
	static std::unique_ptr<VideoWriter> Open(const Settings& settings,
											 std::string& sError);
	~VideoWriter();
	VideoWriter(const VideoWriter&) = delete;
	VideoWriter& operator=(const VideoWriter&) = delete;

	/* An unused picture to fill, so the big buffers are allocated once. */
	std::unique_ptr<Picture> GetPicture();
	/* Waits while the encoder is behind. */
	void AddFrame(std::unique_ptr<Picture> pPicture);
	/* The last picture once more. */
	void RepeatFrame();
	/* Stereo, interleaved. */
	void AddSound(const float* pSamples, int iFrames);

	/* No more data. The threads write the rest; see IsDone. */
	void Finish();
	/* Stop at once. The files are left incomplete. */
	void Abort();
	bool IsDone() const { return m_bDone; }
	bool HasFailed() const { return m_bFailed; }
	std::string GetError();

  private:
	struct Item
	{
		std::shared_ptr<Picture> pPicture;
		std::vector<float> vSound;
	};
	struct Planar;
	struct Encoder;

	explicit VideoWriter(const Settings& settings);
	void Run();
	void RunEncoder(Encoder& encoder);
	std::shared_ptr<Planar> GetPlanar();
	void Fail(const std::string& sError);
	void Limit(const std::vector<float>& vIn, bool bLast);
	void PushVideo(Item&& item);

	Settings m_Settings;
	std::vector<std::unique_ptr<Encoder>> m_vEncoders;

	std::thread m_Thread;
	std::mutex m_Mutex;
	std::condition_variable m_Changed;
	std::deque<Item> m_Queue;
	size_t m_iQueuedPictures = 0;
	std::shared_ptr<Picture> m_pLast;
	std::vector<std::unique_ptr<Picture>> m_vFree;
	std::vector<std::unique_ptr<Planar>> m_vFreePlanar;
	std::string m_sError;
	bool m_bFinish = false;

	std::atomic<bool> m_bAbort{ false };
	std::atomic<bool> m_bDone{ false };
	std::atomic<bool> m_bFailed{ false };

	/* The peak limiter, see Limit. */
	std::vector<float> m_vPending;
	float m_fGain = 1.f;
	float m_fNeeded = 1.f;
	std::vector<float> m_vLimited;
};

#endif

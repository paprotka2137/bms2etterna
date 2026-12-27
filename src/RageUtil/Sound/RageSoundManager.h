/* RageSoundManager - A global singleton to interface RageSound and
 * RageSoundDriver. */

#ifndef RAGE_SOUND_MANAGER_H
#define RAGE_SOUND_MANAGER_H

#include <atomic>
#include <map>
#include <vector>

class RageSound;
class RageSoundBase;
class RageSoundDriver;
class RageSoundDriver_Render;
struct RageSoundParams;
class RageSoundReader;
class RageSoundReader_Preload;
class RageTimer;

class RageSoundManager
{
  public:
	RageSoundManager();
	~RageSoundManager();

	/* This may be called when shutting down, in order to stop all sounds.  This
	 * should be called before shutting down threads that may have running
	 * sounds, in order to prevent DirectSound delays and glitches.  Further
	 * attempts to start sounds will do nothing, and threads may be shut down.
	 */
	void Shutdown();

	void Init();

	void SetMixVolume();
	float GetVolumeOfNonCriticalSounds() const
	{
		return m_fVolumeOfNonCriticalSounds;
	}
	void SetVolumeOfNonCriticalSounds(float fVolumeOfNonCriticalSounds);

	float GetActionVolume() const;
	float GetBGMVolume() const;
	float GetMasterVolume() const;

	void Update();
	void StartMixing(RageSoundBase* snd);		  /* used by RageSound */
	void StopMixing(RageSoundBase* snd);		  /* used by RageSound */
	bool Pause(RageSoundBase* snd, bool bPause);  /* used by RageSound */
	int64_t GetPosition(RageTimer* pTimer) const; /* used by RageSound */
	float GetPlayLatency() const;
	int GetDriverSampleRate() const;

	RageSoundReader* GetLoadedSound(const std::string& sPath);
	void AddLoadedSound(const std::string& sPath,
						RageSoundReader_Preload* pSound);

	void fix_bogus_sound_driver_pref(std::string const& valid_setting);

	/* While rendering (ReplayRender), new sounds go into the video and not to
	 * the sound card. Sounds that already play go on; the caller stops the
	 * music first. */
	void StartRendering();
	/* The sound of the video from the last call up to fSeconds. */
	const std::vector<float>& MixRendered(double fSeconds);
	void StopRendering();

  private:
	std::map<std::string, RageSoundReader_Preload*> m_mapPreloadedSounds;

	RageSoundDriver* m_pDriver;
	/* Takes the place of m_pDriver while rendering. Sounds are started from
	 * more than one thread, so it is only deleted with the manager. */
	std::atomic<RageSoundDriver_Render*> m_pRender{ nullptr };
	std::vector<RageSoundDriver_Render*> m_vOldRender;

	/* Prefs: */
	float m_fVolumeOfNonCriticalSounds{ 1.0f };

	// Swallow up warnings. If they must be used, define them.
	RageSoundManager& operator=(const RageSoundManager& rhs);
	RageSoundManager(const RageSoundManager& rhs);
};

extern RageSoundManager* SOUNDMAN;

#endif

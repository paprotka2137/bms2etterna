/* RageBitmapTexture - Loads a static texture. */

#ifndef RAGEBITMAPTEXTURE_H
#define RAGEBITMAPTEXTURE_H

#include "RageTexture.h"

#include "RageDisplay.h"

#include <string>

class RageBitmapTexture : public RageTexture
{
  public:
	/* Everything a texture needs before the display gets it: the image read
	 * and converted to the display's format. Prepare() runs on any thread
	 * (RageTexturePreload does it in the background); off the main thread it
	 * gives up on files it can't read, the main thread then says why. */
	struct Prepared
	{
		RageTextureID actualID;
		RageSurface* img = nullptr;
		RagePixelFormat pixfmt = RagePixelFormat_RGBA8;
		std::string hints;
		int sourceW = 0, sourceH = 0;
		int untrimmedH = 0; // sourceH before HOLD_BODY_HINT cut rows off it
		int imageW = 0, imageH = 0;
		int textureW = 0, textureH = 0;
	};
	/* Put this in RageTextureID::AdditionalTextureHints to load a hold body
	 * so it can be tiled along a hold: empty rows at its top and bottom are
	 * cut off, and it fills the whole texture, whatever its height. */
	static constexpr const char* HOLD_BODY_HINT = " <hold body>";

	static bool Prepare(const RageTextureID& id,
						Prepared& out,
						bool bMainThread);

	RageBitmapTexture(const RageTextureID& name);
	~RageBitmapTexture() override;
	/* only called by RageTextureManager::InvalidateTextures */
	void Invalidate() override { m_uTexHandle = 0; /* don't Destroy() */ }
	void Reload() override;
	intptr_t GetTexHandle() const override
	{
		return m_uTexHandle;
	}; // accessed by RageDisplay

  private:
	void Create(); // called by constructor and Reload
	void Destroy();
	intptr_t m_uTexHandle; // treat as unsigned in OpenGL, ID3D8Texture* for D3D
};

#endif

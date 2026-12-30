#include "Etterna/Globals/global.h"
#include "Etterna/Globals/HitchProfiler.h"
#include "RageBitmapTexture.h"
#include "RageDisplay.h"
#include "Core/Services/Locator.hpp"
#include "RageSurface.h"
#include "RageSurfaceUtils.h"
#include "RageSurfaceUtils_Dither.h"
#include "RageSurfaceUtils_Zoom.h"
#include "RageSurface_Load.h"
#include "RageTextureManager.h"
#include "RageTexturePreload.h"
#include "RageUtil/Utils/RageUtil.h"
#include "Etterna/Globals/StepMania.h"
#include "arch/Dialog/Dialog.h"
#include "Etterna/Singletons/PrefsManager.h"

#include <algorithm>
#include <string>

using std::max;
using std::min;
using std::string;

static void
GetResolutionFromFileName(std::string& sPath, int& iWidth, int& iHeight)
{
	/* Match:
	 *  Foo (res 512x128).png
	 * Also allow, eg:
	 *  Foo (dither, res 512x128).png
	 * Be careful that this doesn't get mixed up with frame dimensions. */
	static Regex re("\\([^\\)]*res ([0-9]+)x([0-9]+).*\\)");

	std::vector<std::string> asMatches;
	if (!re.Compare(sPath, asMatches))
		return;

	// Check for nonsense values.  Some people might not intend the hint. -Kyz
	const auto maybe_width = StringToInt(asMatches[0]);
	const auto maybe_height = StringToInt(asMatches[1]);
	if (maybe_width <= 0 || maybe_height <= 0) {
		return;
	}
	iWidth = maybe_width;
	iHeight = maybe_height;
}

/* Cut the empty (fully or all but transparent) rows off the top and bottom of
 * an image. An image that is empty all over is left alone. */
static void
TrimEmptyRows(RageSurface*& img)
{
	constexpr uint8_t max_empty_alpha = 8;

	if (img->fmt.BitsPerPixel != 32 || img->fmt.Amask == 0)
		return;

	const auto row_is_empty = [img](int y) {
		const auto* row =
		  reinterpret_cast<const uint32_t*>(img->pixels + y * img->pitch);
		return std::all_of(row, row + img->w, [img](uint32_t pixel) {
			return ((pixel & img->fmt.Amask) >> img->fmt.Ashift) <=
				   max_empty_alpha;
		});
	};

	auto top = 0;
	while (top < img->h && row_is_empty(top))
		++top;
	if (top == img->h)
		return;
	auto bottom = img->h;
	while (row_is_empty(bottom - 1))
		--bottom;
	if (top == 0 && bottom == img->h)
		return;

	auto* trimmed = CreateSurface(img->w,
								  bottom - top,
								  32,
								  img->fmt.Rmask,
								  img->fmt.Gmask,
								  img->fmt.Bmask,
								  img->fmt.Amask);
	for (auto y = top; y < bottom; ++y)
		memcpy(trimmed->pixels + (y - top) * trimmed->pitch,
			   img->pixels + y * img->pitch,
			   static_cast<size_t>(img->w) * 4);
	delete img;
	img = trimmed;
}

RageBitmapTexture::RageBitmapTexture(const RageTextureID& name)
  : RageTexture(name)
  , m_uTexHandle(0)
{
	Create();
}

RageBitmapTexture::~RageBitmapTexture()
{
	Destroy();
}

void
RageBitmapTexture::Reload()
{
	Destroy();
	Create();
}

/*
 * Each dwMaxSize, dwTextureColorDepth and iAlphaBits are maximums; we may
 * use less.  iAlphaBits must be 0, 1 or 4.
 *
 * XXX: change iAlphaBits == 4 to iAlphaBits == 8 to indicate "as much alpha
 * as needed", since that's what it really is; still only use 4 in 16-bit
 * textures.
 *
 * Dither forces dithering when loading 16-bit textures.
 * Stretch forces the loaded image to fill the texture completely.
 */
bool
RageBitmapTexture::Prepare(const RageTextureID& id, Prepared& out, bool bMainThread)
{
	auto actualID = id;

	ASSERT(!actualID.filename.empty());

	/* Load the image into a RageSurface. */
	std::string error;
	RageSurface* pImg = nullptr;
	if (bMainThread &&
		actualID.filename == TEXTUREMAN->GetScreenTextureID().filename) {
		pImg = TEXTUREMAN->GetScreenSurface();
	} else if (actualID.base64) {
		auto b64 = actualID.filename;
		auto substart = b64.find("base64,");
		if (substart != std::string::npos) {
			b64 = b64.substr(substart + 7);
		}
		pImg = RageSurfaceUtils::LoadBase64(b64, error);
	} else {
		HitchProf::Timer prof("  decode " + actualID.filename, 1.0);
		pImg = RageSurfaceUtils::LoadFile(actualID.filename, error);
	}

	/* Tolerate corrupt/unknown images. */
	if (pImg == nullptr && !bMainThread)
		return false; // the main thread loads it again and says what's wrong
	if (pImg == nullptr) {
		auto warning = fmt::format(
		  "RageBitmapTexture: Couldn't load {}: {}", actualID.filename, error);
		Locator::getLogger()->warn("{}", warning);
		Dialog::OK(warning, "missing_texture");
		pImg = RageSurfaceUtils::MakeDummySurface(64, 64);
		ASSERT(pImg != nullptr);
	}

	if (actualID.bHotPinkColorKey)
		RageSurfaceUtils::ApplyHotPinkColorKey(pImg);

	out.untrimmedH = pImg->h;
	if (id.AdditionalTextureHints.find(HOLD_BODY_HINT) != string::npos) {
		TrimEmptyRows(pImg);
		// texture wrapping only repeats an image that fills its texture
		actualID.bStretch = true;
	}

	{
		/* Do this after setting the color key for paletted images; it'll also
		 * return TRAIT_NO_TRANSPARENCY if the color key is never used. */
		auto iTraits = RageSurfaceUtils::FindSurfaceTraits(pImg);
		if (iTraits & RageSurfaceUtils::TRAIT_NO_TRANSPARENCY)
			actualID.iAlphaBits = 0;
		else if (iTraits & RageSurfaceUtils::TRAIT_BOOL_TRANSPARENCY)
			actualID.iAlphaBits = 1;
	}

	// look in the file name for a format hints
	auto sHintString =
	  make_lower(id.filename + actualID.AdditionalTextureHints);

	if (sHintString.find("32bpp") != string::npos)
		actualID.iColorDepth = 32;
	else if (sHintString.find("16bpp") != string::npos)
		actualID.iColorDepth = 16;
	if (sHintString.find("dither") != string::npos)
		actualID.bDither = true;
	if (sHintString.find("stretch") != string::npos)
		actualID.bStretch = true;
	if (sHintString.find("mipmaps") != string::npos)
		actualID.bMipMaps = true;
	if (sHintString.find("nomipmaps") != string::npos)
		actualID.bMipMaps = false; // check for "nomipmaps" after "mipmaps"

	/* If the image is marked grayscale, then use all bits not used for alpha
	 * for the intensity.  This way, if an image has no alpha, you get an 8-bit
	 * grayscale; if it only has boolean transparency, you get a 7-bit
	 * grayscale. */
	if (sHintString.find("grayscale") != string::npos)
		actualID.iGrayscaleBits = 8 - actualID.iAlphaBits;

	/* This indicates that the only component in the texture is alpha; assume
	 * all color is white. */
	if (sHintString.find("alphamap") != string::npos)
		actualID.iGrayscaleBits = 0;

	/* No iGrayscaleBits for images that are already paletted.  We don't support
	 * that; and that hint is intended for use on images that are already
	 * grayscale, it's not intended to change a color image into a grayscale
	 * image. */
	if (actualID.iGrayscaleBits != -1 && pImg->fmt.BitsPerPixel == 8)
		actualID.iGrayscaleBits = -1;

	/* Cap the max texture size to the hardware max. */
	actualID.iMaxSize = min(actualID.iMaxSize, DISPLAY->GetMaxTextureSize());

	/* Save information about the source. */
	out.sourceW = pImg->w;
	out.sourceH = pImg->h;

	/* in-game image dimensions are the same as the source graphic */
	out.imageW = out.sourceW;
	out.imageH = out.sourceH;

	/* if "doubleres" (high resolution) and we're not allowing high res
	 * textures, then image dimensions are half of the source */
	if (sHintString.find("doubleres") != string::npos) {
		if (!StepMania::GetHighResolutionTextures()) {
			out.imageW = out.imageW / 2;
			out.imageH = out.imageH / 2;
		}
	}

	/* image size cannot exceed max size */
	out.imageW = min(out.imageW, actualID.iMaxSize);
	out.imageH = min(out.imageH, actualID.iMaxSize);

	/* Texture dimensions need to be a power of two; jump to the next. */
	out.textureW = power_of_two(out.imageW);
	out.textureH = power_of_two(out.imageH);

	/* If we're under 8x8, increase it, to avoid filtering problems on odd
	 * hardware. */
	if (out.textureW < 8 || out.textureH < 8) {
		actualID.bStretch = true;
		out.textureW = max(8, out.textureW);
		out.textureH = max(8, out.textureH);
	}

	ASSERT_M(out.textureW <= actualID.iMaxSize,
			 ssprintf("w %i, %i", out.textureW, actualID.iMaxSize));
	ASSERT_M(out.textureH <= actualID.iMaxSize,
			 ssprintf("h %i, %i", out.textureH, actualID.iMaxSize));

	if (actualID.bStretch) {
		/* The hints asked for the image to be stretched to the texture size,
		 * probably for tiling. */
		out.imageW = out.textureW;
		out.imageH = out.textureH;
	}

	if (pImg->w != out.imageW || pImg->h != out.imageH)
		RageSurfaceUtils::Zoom(pImg, out.imageW, out.imageH);

	if (actualID.iGrayscaleBits != -1 &&
		DISPLAY->SupportsTextureFormat(RagePixelFormat_PAL)) {
		auto pGrayscale = RageSurfaceUtils::PalettizeToGrayscale(
		  pImg, actualID.iGrayscaleBits, actualID.iAlphaBits);

		delete pImg;
		pImg = pGrayscale;
	}

	// Figure out which texture format we want the renderer to use.
	RagePixelFormat pixfmt;

	// If the source is palleted, always load as paletted if supported.
	if (pImg->fmt.BitsPerPixel == 8 &&
		DISPLAY->SupportsTextureFormat(RagePixelFormat_PAL)) {
		pixfmt = RagePixelFormat_PAL;
	} else {
		// not paletted
		switch (actualID.iColorDepth) {
			case 16: {
				// Bits of alpha in the source:
				auto iSourceAlphaBits = 8 - pImg->fmt.Loss[3];

				// Don't use more than we were hinted to.
				iSourceAlphaBits = min(actualID.iAlphaBits, iSourceAlphaBits);

				switch (iSourceAlphaBits) {
					case 0:
					case 1:
						pixfmt = RagePixelFormat_RGB5A1;
						break;
					default:
						pixfmt = RagePixelFormat_RGBA4;
						break;
				}
			} break;
			case 32:
				pixfmt = RagePixelFormat_RGBA8;
				break;
			default:
				FAIL_M(ssprintf("%i", actualID.iColorDepth));
		}
	}

	// Make we're using a supported format. Every card supports either RGBA8 or
	// RGBA4.
	if (!DISPLAY->SupportsTextureFormat(pixfmt)) {
		pixfmt = RagePixelFormat_RGBA8;
		if (!DISPLAY->SupportsTextureFormat(pixfmt))
			pixfmt = RagePixelFormat_RGBA4;
	}

	auto pfd = DISPLAY->GetPixelFormatDesc(pixfmt);

	/* Dither if appropriate.
	 * XXX: This is a special case: don't bother dithering to RGBA8888.
	 * We actually want to dither only if the destination has greater color
	 * depth on at least one color channel than the source. For example, it
	 * doesn't make sense to do this when pixfmt is RGBA5551 if the image is
	 * only RGBA555. */
	if (actualID.bDither &&
		(pixfmt == RagePixelFormat_RGBA4 || pixfmt == RagePixelFormat_RGB5A1)) {
		// Dither down to the destination format.
		auto dst = CreateSurface(pImg->w,
								 pImg->h,
								 pfd->bpp,
								 pfd->masks[0],
								 pfd->masks[1],
								 pfd->masks[2],
								 pfd->masks[3]);

		RageSurfaceUtils::ErrorDiffusionDither(pImg, dst);
		delete pImg;
		pImg = dst;
	}

	/* This needs to be done *after* the final resize, since that resize
	 * may introduce new alpha bits that need to be set.  It needs to be
	 * done *before* we set up the palette, since it might change it. */
	RageSurfaceUtils::FixHiddenAlpha(pImg);

	/* Convert the surface to the format the display wants, so we don't have
	 * to do this every time on reupload. */
	RageSurfaceUtils::ConvertSurface(pImg,
									 out.textureW,
									 out.textureH,
									 pfd->bpp,
									 pfd->masks[0],
									 pfd->masks[1],
									 pfd->masks[2],
									 pfd->masks[3]);

	out.img = pImg;
	out.actualID = actualID;
	out.pixfmt = pixfmt;
	out.hints = sHintString;
	return true;
}

void
RageBitmapTexture::Create()
{
	delete m_pSurface;
	m_pSurface = nullptr;

	Prepared prep;
	if (!RageTexturePreload::Take(GetID(), prep)) {
		HitchProf::Timer profPrep("  load " + GetID().filename, 1.0);
		Prepare(GetID(), prep, true);
	}
	auto& actualID = prep.actualID;
	auto* pImg = prep.img;
	const auto pixfmt = prep.pixfmt;
	const auto& sHintString = prep.hints;
	m_iSourceWidth = prep.sourceW;
	m_iSourceHeight = prep.sourceH;
	m_iImageWidth = prep.imageW;
	m_iImageHeight = prep.imageH;
	m_iTextureWidth = prep.textureW;
	m_iTextureHeight = prep.textureH;

	{
		HitchProf::Timer prof(
		  fmt::format("  upload {}x{} {}", pImg->w, pImg->h, actualID.filename),
		  1.0);
		m_uTexHandle = DISPLAY->CreateTexture(pixfmt, pImg, actualID.bMipMaps);
	}

	CreateFrameRects();

	{
		// Enforce frames in the image have even dimensions.
		// Otherwise, pixel/texel alignment will be off.
		auto iDimensionMultiple = 2;

		if (sHintString.find("doubleres") != string::npos) {
			iDimensionMultiple = 4;
		}

		auto bRunCheck = true;

		// Don't check if the artist intentionally blanked the image by making
		// it very tiny.
		if (this->GetSourceWidth() <= iDimensionMultiple ||
			this->GetSourceHeight() <= iDimensionMultiple)
			bRunCheck = false;

		// HACK: Don't check song graphics. Many of them are weird dimensions.
		if (!TEXTUREMAN->GetOddDimensionWarning())
			bRunCheck = false;

		// Don't check if this is the screen texture, the theme can't do
		// anything about it. -Kyz
		if (actualID == TEXTUREMAN->GetScreenTextureID()) {
			bRunCheck = false;
		}

		if (bRunCheck) {
			auto fFrameWidth = this->GetSourceWidth() /
							   static_cast<float>(this->GetFramesWide());
			auto fFrameHeight = this->GetSourceHeight() /
								static_cast<float>(this->GetFramesHigh());
			auto fBetterFrameWidth =
			  ceilf(fFrameWidth / iDimensionMultiple) * iDimensionMultiple;
			auto fBetterFrameHeight =
			  ceilf(fFrameHeight / iDimensionMultiple) * iDimensionMultiple;
			auto fBetterSourceWidth = this->GetFramesWide() * fBetterFrameWidth;
			auto fBetterSourceHeight =
			  this->GetFramesHigh() * fBetterFrameHeight;
			if (fFrameWidth != fBetterFrameWidth ||
				fFrameHeight != fBetterFrameHeight) {
				auto sWarning = ssprintf(
				  "The graphic '%s' has frame dimensions that aren't a "
				  "multiple of %d.\n"
				  "The entire image is %dx%d and frame size is %.1fx%.1f.\n"
				  "Image quality will be much improved if you resize the "
				  "graphic to %.0fx%.0f, which is a frame size of %.0fx%.0f.",
				  actualID.filename.c_str(),
				  iDimensionMultiple,
				  this->GetSourceWidth(),
				  this->GetSourceHeight(),
				  fFrameWidth,
				  fFrameHeight,
				  fBetterSourceWidth,
				  fBetterSourceHeight,
				  fBetterFrameWidth,
				  fBetterFrameHeight);
				// dont care about this for now....
				// // dont forget about it
				// // // TODO
				// // // TODO
				Locator::getLogger()->debug("{}", sWarning.c_str());
				// Dialog::OK(sWarning, "FRAME_DIMENSIONS_WARNING");
			}
		}
	}

	m_pSurface = pImg;

	// Check for hints that override the apparent "size".
	// They are for the whole image, so rows that were cut off come off after.
	const auto trimmed_height = m_iSourceHeight;
	m_iSourceHeight = prep.untrimmedH;
	GetResolutionFromFileName(
	  actualID.filename, m_iSourceWidth, m_iSourceHeight);
	if (trimmed_height != prep.untrimmedH)
		m_iSourceHeight = max(
		  1,
		  static_cast<int>(static_cast<int64_t>(m_iSourceHeight) *
						   trimmed_height / prep.untrimmedH));

	/* if "doubleres" (high resolution) then we want the image to appear in-game
	 * with dimensions 1/2 of the source. So, cut down the source dimension here
	 * after everything above is finished operating with the real image
	 * source dimensions. */
	if (sHintString.find("doubleres") != string::npos) {
		m_iSourceWidth = m_iSourceWidth / 2;
		m_iSourceHeight = m_iSourceHeight / 2;
	}

	std::string sProperties;
	sProperties += RagePixelFormatToString(pixfmt) + " ";
	if (actualID.iAlphaBits == 0)
		sProperties += "opaque ";
	if (actualID.iAlphaBits == 1)
		sProperties += "matte ";
	if (actualID.bStretch)
		sProperties += "stretch ";
	if (actualID.bDither)
		sProperties += "dither ";
	sProperties.erase(sProperties.size() - 1);
	// LOG->Trace( "RageBitmapTexture: Loaded '%s' (%ux%u); %s, source %d,%d;
	// image %d,%d.", 	actualID.filename.c_str(), GetTextureWidth(),
	// GetTextureHeight(), 	sProperties.c_str(), m_iSourceWidth,
	// m_iSourceHeight, 	m_iImageWidth, m_iImageHeight );
}

void
RageBitmapTexture::Destroy()
{
	// if DISPLAY is dead at this point, the program is probably dead
	// memory will be free.... hopefully....
	if (DISPLAY != nullptr)
		DISPLAY->DeleteTexture(m_uTexHandle);
}

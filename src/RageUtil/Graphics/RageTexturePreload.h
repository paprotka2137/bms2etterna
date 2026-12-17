/* RageTexturePreload - reads images in the background.
 *
 * Loading a song's picture on the main thread froze the song select for
 * 30-300 ms each time the wheel stopped (reading the file, decoding it and
 * converting it for the display). Request() hands that work to a background
 * thread; once it's done the texture loads in a moment, because
 * RageBitmapTexture takes the prepared image with Take() instead of reading
 * the file again. Only the hand-over to the display stays on the main
 * thread. */

#ifndef RAGE_TEXTURE_PRELOAD_H
#define RAGE_TEXTURE_PRELOAD_H

#include "RageBitmapTexture.h"
#include "RageTextureID.h"

namespace RageTexturePreload {
// Main thread. True when the texture can be loaded now without waiting: it is
// loaded already, or its image is prepared. Otherwise its image is queued
// (newest first; requests nobody waits for any more are dropped) and false is
// returned: ask again in a later frame.
bool
Request(const RageTextureID& id);
// RageBitmapTexture::Create: the prepared image for this texture, if there is
// one. The caller owns out.img.
bool
Take(const RageTextureID& id, RageBitmapTexture::Prepared& out);
// stops the background thread and frees what it prepared (on exit)
void
Shutdown();
} // namespace RageTexturePreload

#endif

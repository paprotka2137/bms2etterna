#import "Etterna/Globals/global.h"
#import "arch/LowLevelWindow/LowLevelWindow_MacOSX.h"
#import "Etterna/Models/Misc/DisplaySpec.h"
#import "RageUtil/Utils/RageUtil.h"
#import "RageUtil/Misc/RageThreads.h"
#import "RageUtil/Graphics/RageDisplay_OGL_Helpers.h"
#include "Core/Services/Locator.hpp"
#include "Etterna/Globals/GameLoop.h"
#include "RageUtil/Graphics/FramePacer.h"

#import <Cocoa/Cocoa.h>
#import <OpenGL/OpenGL.h>
#import <OpenGL/gl.h>
#import <CoreVideo/CVDisplayLink.h>
#import <CoreVideo/CVHostTime.h>
#import <mach-o/dyld.h>
#include <atomic>
#include <chrono>
#include <cmath>
#include <condition_variable>
#include <mutex>

// Bad header!
extern "C" {
#include <IOKit/graphics/IOGraphicsLib.h>
}


static const unsigned int g_iStyleMask = NSTitledWindowMask | NSClosableWindowMask |
					 NSMiniaturizableWindowMask | NSResizableWindowMask;
static bool g_bResized;
static int g_iWidth;
static int g_iHeight;
static RageMutex g_ResizeLock( "Window resize lock." );
// Whether the window is in (or on its way to) a full screen space, whoever
// asked for it: the options, Option+Enter or the green button.
static std::atomic<bool> g_bWindowIsFullScreen{ false };

/* Vsync. The swap interval of NSOpenGLContext does nothing since macOS 10.14
 * (SDL has the same workaround in SDL_cocoaopengl.m), so the refreshes of the
 * display are counted here and SwapBuffers waits for the next one. */
static CVDisplayLinkRef g_DisplayLink = NULL;
static std::mutex g_RefreshMutex;
static std::condition_variable g_RefreshCond;
static uint64_t g_iRefreshCount = 0; // guarded by g_RefreshMutex
static FramePacer::Time g_RefreshAt; // guarded by g_RefreshMutex
static FramePacer::Duration g_RefreshPeriod{ 0 }; // guarded by g_RefreshMutex
static bool g_bWaitForRefresh = false; // only the game thread uses it
static std::atomic<bool> g_bScreenChanged{ false };

static CVReturn DisplayRefreshed( CVDisplayLinkRef link, const CVTimeStamp *, const CVTimeStamp *output,
				  CVOptionFlags, CVOptionFlags *, void * )
{
	// The time stamp and not the time of this call, which comes a bit early or
	// late every time.
	const double fUntil = (double(output->hostTime) - double(CVGetCurrentHostTime())) /
		CVGetHostClockFrequency();
	const auto refresh = std::chrono::steady_clock::now() +
		std::chrono::nanoseconds( std::llround(fUntil * 1e9) );
	const CVTime nominal = CVDisplayLinkGetNominalOutputVideoRefreshPeriod( link );
	const bool bKnown = !(nominal.flags & kCVTimeIsIndefinite) &&
		nominal.timeValue > 0 && nominal.timeScale > 0;
	{
		std::lock_guard<std::mutex> lock( g_RefreshMutex );
		++g_iRefreshCount;
		g_RefreshAt = refresh;
		g_RefreshPeriod = std::chrono::nanoseconds( bKnown ?
			std::llround(double(nominal.timeValue) / double(nominal.timeScale) * 1e9) : 0 );
	}
	g_RefreshCond.notify_one();
	return kCVReturnSuccess;
}

static void WaitForRefresh()
{
	std::unique_lock<std::mutex> lock( g_RefreshMutex );
	const uint64_t iCount = g_iRefreshCount;
	// Nothing comes while the display sleeps: don't hang the game then.
	g_RefreshCond.wait_for( lock, std::chrono::milliseconds(100),
				[iCount] { return g_iRefreshCount != iCount; } );
}

bool GetDisplayRefresh( FramePacer::Time &refresh, FramePacer::Duration &period )
{
	std::lock_guard<std::mutex> lock( g_RefreshMutex );
	refresh = g_RefreshAt;
	period = g_RefreshPeriod;
	// It stops coming while the display sleeps.
	return period.count() > 0 &&
		std::chrono::steady_clock::now() - refresh < std::chrono::milliseconds(200);
}

// The refresh rate of the display that the window is on, 0 if unknown.
static int GetDisplayLinkRate()
{
	if( !g_DisplayLink )
		return 0;
	const CVTime period = CVDisplayLinkGetNominalOutputVideoRefreshPeriod( g_DisplayLink );
	if( (period.flags & kCVTimeIsIndefinite) || period.timeValue <= 0 )
		return 0;
	return int( std::lround(double(period.timeScale) / double(period.timeValue)) );
}

// Simple helper class
class AutoreleasePool
{
	AutoreleasePool( const AutoreleasePool& );
	AutoreleasePool &operator=( const AutoreleasePool& );
	NSAutoreleasePool *m_Pool;
	
public:
	AutoreleasePool() { m_Pool = [[NSAutoreleasePool alloc] init]; }
	~AutoreleasePool() { [m_Pool release]; }
};

#define POOL AutoreleasePool SM_UNIQUE_NAME(pool)

// Window delegate class
@interface SMWindowDelegate : NSObject
{
	@public
	NSWindow *m_Window;
	NSSize m_WindowedSize;	// the size to have outside of full screen
	BOOL m_bWantFullScreen;	// what setParams: asked for last
	BOOL m_bInTransition;	// the full screen animation is running
	BOOL m_bApplyAfterTransition;
	BOOL m_bResizeOnExit;
}
- (void) windowDidBecomeKey:(NSNotification *)aNotification;
- (void) windowDidResignKey:(NSNotification *)aNotification;
- (void) windowWillClose:(NSNotification *)aNotification;
- (void) windowDidResize:(NSNotification *)aNotification;
- (void) windowWillEnterFullScreen:(NSNotification *)aNotification;
- (void) windowDidEnterFullScreen:(NSNotification *)aNotification;
- (void) windowWillExitFullScreen:(NSNotification *)aNotification;
- (void) windowDidExitFullScreen:(NSNotification *)aNotification;
- (void) windowDidFailToEnterFullScreen:(NSWindow *)window;
- (void) windowDidFailToExitFullScreen:(NSWindow *)window;
- (void) windowDidChangeScreen:(NSNotification *)aNotification;

// Helper methods to perform actions on the main thread.
- (void) setupWindow;
- (void) closeWindow;
- (void) setParams:(NSValue *)params;
- (BOOL) isFullScreen;
- (void) applyFullScreen;
- (void) transitionEnded;
- (void) storeSize;
- (void) followScreen;
@end

@implementation SMWindowDelegate

- (void) windowDidBecomeKey:(NSNotification *)aNotification
{
    GameLoop::setGameFocused(true);
}

- (void) windowDidResignKey:(NSNotification *)aNotification
{
    GameLoop::setGameFocused(false);
}

- (void) windowWillClose:(NSNotification *)aNotification
{
	GameLoop::setUserQuit();
}

- (void) windowDidResize:(NSNotification *)aNotification
{
	[self storeSize];
}

- (void) windowDidChangeScreen:(NSNotification *)aNotification
{
	[self followScreen];
}

// Take the refreshes from the display that the window is on.
- (void) followScreen
{
	NSNumber *screen = [[[m_Window screen] deviceDescription] objectForKey:@"NSScreenNumber"];
	if( !screen || !g_DisplayLink )
		return;
	CVDisplayLinkSetCurrentCGDisplay( g_DisplayLink, CGDirectDisplayID([screen unsignedIntValue]) );
	g_bScreenChanged = true;
}

- (void) storeSize
{
	// The content view and not contentRectForFrameRect: with g_iStyleMask,
	// which takes off a title bar that a full screen window doesn't have.
	NSSize size = [[m_Window contentView] frame].size;
	
	LockMut( g_ResizeLock );
	g_bResized = true;
	g_iWidth = int( size.width );
	g_iHeight = int( size.height );
}

- (void) windowWillEnterFullScreen:(NSNotification *)aNotification
{
	m_bInTransition = YES;
	g_bWindowIsFullScreen = true;
}

- (void) windowDidEnterFullScreen:(NSNotification *)aNotification
{
	[self transitionEnded];
}

- (void) windowWillExitFullScreen:(NSNotification *)aNotification
{
	m_bInTransition = YES;
	g_bWindowIsFullScreen = false;
}

- (void) windowDidExitFullScreen:(NSNotification *)aNotification
{
	if( m_bResizeOnExit )
	{
		m_bResizeOnExit = NO;
		[m_Window setContentSize:m_WindowedSize];
		[m_Window center];
	}
	[self transitionEnded];
}

- (void) windowDidFailToEnterFullScreen:(NSWindow *)window
{
	g_bWindowIsFullScreen = false;
	[self transitionEnded];
}

- (void) windowDidFailToExitFullScreen:(NSWindow *)window
{
	g_bWindowIsFullScreen = true;
	[self transitionEnded];
}

- (void) transitionEnded
{
	m_bInTransition = NO;
	[self storeSize];
	if( m_bApplyAfterTransition )
	{
		m_bApplyAfterTransition = NO;
		// toggleFullScreen: is ignored while still inside the notification.
		[self performSelector:@selector(applyFullScreen) withObject:nil afterDelay:0];
	}
}

- (BOOL) isFullScreen
{
	return ([m_Window styleMask] & NSFullScreenWindowMask) != 0;
}

- (void) applyFullScreen
{
	// macOS ignores a toggle during the animation: do it when that is over.
	if( m_bInTransition )
	{
		m_bApplyAfterTransition = YES;
		return;
	}
	if( [self isFullScreen] != m_bWantFullScreen )
		[m_Window toggleFullScreen:nil];
}

- (void) setupWindow
{
	NSRect rect = NSMakeRect( 0, 0, 0, 0 );
	m_Window = [[NSWindow alloc] initWithContentRect:rect
					       styleMask:g_iStyleMask
						 backing:NSBackingStoreBuffered
						   defer:YES];
	
	[m_Window setExcludedFromWindowsMenu:YES];
	[m_Window useOptimizedDrawing:YES];
	[m_Window setReleasedWhenClosed:NO];
	[m_Window setCollectionBehavior:NSWindowCollectionBehaviorFullScreenPrimary];
	[m_Window setDelegate:static_cast<id<NSWindowDelegate> >(self)];
}

- (void) closeWindow
{
	[NSObject cancelPreviousPerformRequestsWithTarget:self];
	[m_Window setDelegate:nil];
	[m_Window close];
	[m_Window release];	
}

- (void) setParams:(NSValue *)params
{
	const VideoModeParams &p = *(const VideoModeParams *)[params pointerValue];

	m_WindowedSize = NSMakeSize( p.width, p.height );
	m_bWantFullScreen = !p.windowed || p.bWindowIsFullscreenBorderless;

	[m_Window setTitle:[NSString stringWithUTF8String:p.sWindowTitle.c_str()]];		
	if( m_bInTransition || [self isFullScreen] )
	{
		// The size of a full screen window is not ours to set.
		m_bResizeOnExit = !m_bWantFullScreen;
	}
	else
	{
		[m_Window setContentSize:m_WindowedSize];
		[m_Window center];
	}
	[m_Window makeKeyAndOrderFront:nil];
	[self followScreen];
	[self applyFullScreen];
}
@end

enum GLContextType
{
	WINDOWED,
	PIXEL_BUFFER
};

static NSOpenGLContext *CreateOGLContext( GLContextType type, int iColorSize, int iAlphaSize, int iDepthSize, NSOpenGLContext *share, bool &bShared )
{
	NSOpenGLPixelFormatAttribute attrs[] = {
		NSOpenGLPFANoRecovery,
		NSOpenGLPFAAccelerated,
		NSOpenGLPFAMinimumPolicy,
		NSOpenGLPFAColorSize, NSOpenGLPixelFormatAttribute(iColorSize),
		NSOpenGLPFAAlphaSize, NSOpenGLPixelFormatAttribute(iAlphaSize),
		NSOpenGLPFADepthSize, NSOpenGLPixelFormatAttribute(iDepthSize),
/*
		NSOpenGLPFAMultisample,
		NSOpenGLPFASampleBuffers, (NSOpenGLPixelFormatAttribute)1,
		NSOpenGLPFASamples, (NSOpenGLPixelFormatAttribute)4,
*/
		NSOpenGLPixelFormatAttribute(0), // 9
		NSOpenGLPixelFormatAttribute(0), // 10
		NSOpenGLPixelFormatAttribute(0), // 11
		NSOpenGLPixelFormatAttribute(0), // 12
		NSOpenGLPixelFormatAttribute(0)  // Must be at the end.
	};
	const int n = 9; // The first noncommon index.
	
	switch( type )
	{
	case WINDOWED:
		attrs[n+0] = NSOpenGLPFAWindow;
		attrs[n+1] = NSOpenGLPFADoubleBuffer;
		break;
	case PIXEL_BUFFER:
		attrs[n+0] = NSOpenGLPFAOffScreen;
		attrs[n+1] = NSOpenGLPFAPixelBuffer;
		break;
	}
	
	NSOpenGLPixelFormat *pixelFormat = [[NSOpenGLPixelFormat alloc] initWithAttributes:attrs];
	
	if( !pixelFormat )
		return nil;
	
	NSOpenGLContext *context = [[NSOpenGLContext alloc] initWithFormat:pixelFormat shareContext:share];
	
	bShared = share && context;
	if( !context )
		context = [[NSOpenGLContext alloc] initWithFormat:pixelFormat shareContext:nil];
	
	[pixelFormat release];
	
	return context;
}		


class RenderTarget_MacOSX : public RenderTarget
{
public:
	RenderTarget_MacOSX( id shareContext );
	~RenderTarget_MacOSX();
	void Create( const RenderTargetParam &param, int &iTextureWidthOut, int &iTextureHeightOut );
	unsigned GetTexture() const { return m_iTexHandle; }
	void StartRenderingTo();
	void FinishRenderingTo();
	
private:
	NSOpenGLContext *m_ShareContext, *m_OldContext, *m_PBufferContext;
	GLuint m_iTexHandle;
	int m_iWidth, m_iHeight;
};

RenderTarget_MacOSX::RenderTarget_MacOSX( id shareContext )
{
	m_ShareContext = shareContext;
	m_OldContext = nil;
	m_PBufferContext = nil;
	m_iTexHandle = 0;
	m_iWidth = 0;
	m_iHeight = 0;
}

RenderTarget_MacOSX::~RenderTarget_MacOSX()
{
	POOL;
	[m_PBufferContext release];
	if( m_iTexHandle )
		glDeleteTextures( 1, &m_iTexHandle );
}

void RenderTarget_MacOSX::Create( const RenderTargetParam &param, int &iTextureWidthOut, int &iTextureHeightOut )
{
	POOL;
	m_iWidth = param.iWidth;
	m_iHeight = param.iHeight;
	
	// PBuffer needs to be a power of 2.
	int iTextureWidth = power_of_two( param.iWidth );
	int iTextureHeight = power_of_two( param.iHeight );

	// Create the PBuffer.
	unsigned long format = param.bWithAlpha? GL_RGBA:GL_RGB;
	NSOpenGLPixelBuffer *PBuffer = [[NSOpenGLPixelBuffer alloc] initWithTextureTarget:GL_TEXTURE_2D
								    textureInternalFormat:format
								    textureMaxMipMapLevel:0 // No idea.
									       pixelsWide:iTextureWidth
									       pixelsHigh:iTextureHeight];
	DEBUG_ASSERT( PBuffer );
	
	// Create an OGL context.
	bool bShared = false;
	m_PBufferContext = CreateOGLContext( PIXEL_BUFFER, 24, param.bWithAlpha? 8:0, param.bWithDepthBuffer? 16:0, m_ShareContext, bShared );
	DEBUG_ASSERT( m_PBufferContext );
	DEBUG_ASSERT( bShared );
	[m_PBufferContext setPixelBuffer:PBuffer cubeMapFace:0 mipMapLevel:0
		    currentVirtualScreen:[m_ShareContext currentVirtualScreen]];
	[PBuffer release]; // XXX: Hopefully this is retained by the PBufferContext.
	
	glGenTextures( 1, &m_iTexHandle );
	glBindTexture( GL_TEXTURE_2D, m_iTexHandle );
	
	while( glGetError() != GL_NO_ERROR )
		;
	
	iTextureWidthOut = iTextureWidth;
	iTextureHeightOut = iTextureHeight;
	
	glTexImage2D( GL_TEXTURE_2D, 0, param.bWithAlpha? GL_RGBA8:GL_RGB8,
		      iTextureWidth, iTextureHeight, 0, param.bWithAlpha? GL_RGBA:GL_RGB,
		      GL_UNSIGNED_BYTE, NULL );
	GLenum error = glGetError();
	ASSERT_M(error == GL_NO_ERROR, RageDisplay_Legacy_Helpers::GLToString(error));
	
	glTexParameteri( GL_TEXTURE_2D, GL_TEXTURE_MAG_FILTER, GL_LINEAR );
	glTexParameteri( GL_TEXTURE_2D, GL_TEXTURE_MIN_FILTER, GL_LINEAR );
	glTexParameteri( GL_TEXTURE_2D, GL_TEXTURE_WRAP_S, GL_CLAMP_TO_EDGE );
	glTexParameteri( GL_TEXTURE_2D, GL_TEXTURE_WRAP_T, GL_CLAMP_TO_EDGE );
}

void RenderTarget_MacOSX::StartRenderingTo()
{
	DEBUG_ASSERT( !m_OldContext );
	m_OldContext = [NSOpenGLContext currentContext];
	[m_PBufferContext makeCurrentContext];
	glViewport( 0, 0, m_iWidth, m_iHeight );
}

void RenderTarget_MacOSX::FinishRenderingTo()
{
	DEBUG_ASSERT( m_OldContext );
	glBindTexture( GL_TEXTURE_2D, m_iTexHandle );
	
	while( glGetError() != GL_NO_ERROR )
		;
	
	glCopyTexSubImage2D( GL_TEXTURE_2D, 0, 0, 0, 0, 0, m_iWidth, m_iHeight );
	
	GLenum error = glGetError();
	ASSERT_M( error == GL_NO_ERROR, RageDisplay_Legacy_Helpers::GLToString(error) );
	
	glBindTexture( GL_TEXTURE_2D, 0 );
	
	[m_OldContext makeCurrentContext];
	m_OldContext = nil;
}


LowLevelWindow_MacOSX::LowLevelWindow_MacOSX() : m_Context(nil), m_BGContext(nil)
{
	POOL;
	if( CVDisplayLinkCreateWithCGDisplay(kCGDirectMainDisplay, &g_DisplayLink) != kCVReturnSuccess ||
	    CVDisplayLinkSetOutputCallback(g_DisplayLink, DisplayRefreshed, NULL) != kCVReturnSuccess )
	{
		Locator::getLogger()->warn( "No display link: vsync is left to OpenGL" );
		CVDisplayLinkRelease( g_DisplayLink );
		g_DisplayLink = NULL;
	}

	m_WindowDelegate = [[SMWindowDelegate alloc] init];
	[m_WindowDelegate performSelectorOnMainThread:@selector(setupWindow) withObject:nil waitUntilDone:YES];
	
	m_CurrentParams.windowed = true; // We are essentially windowed to begin with.
	SetActualParamsFromMode( CGDisplayCurrentMode(kCGDirectMainDisplay) );
	GameLoop::setGameFocused([NSApp isActive]);
}

LowLevelWindow_MacOSX::~LowLevelWindow_MacOSX()
{
	POOL;
	
	[m_Context clearDrawable];
	[m_Context release];
	[m_BGContext clearDrawable];
	[m_BGContext release];
	// After this the main thread doesn't use the display link any more.
	[m_WindowDelegate performSelectorOnMainThread:@selector(closeWindow) withObject:nil waitUntilDone:YES];
	[m_WindowDelegate release];

	g_bWaitForRefresh = false;
	if( g_DisplayLink )
	{
		CVDisplayLinkStop( g_DisplayLink );
		CVDisplayLinkRelease( g_DisplayLink );
		g_DisplayLink = NULL;
	}
}

void *LowLevelWindow_MacOSX::GetProcAddress( const std::string &s )
{
	// http://developer.apple.com/qa/qa2001/qa1188.html
	// Both functions mentioned in there are deprecated in 10.4.
	const std::string& symbolName( '_' + s );
	const uint32_t count = _dyld_image_count();
	NSSymbol symbol = NULL;
	const uint32_t options = NSLOOKUPSYMBOLINIMAGE_OPTION_RETURN_ON_ERROR;
	
	for( uint32_t i = 0; i < count && !symbol; ++i )
		symbol = NSLookupSymbolInImage( _dyld_get_image_header(i), symbolName.c_str(), options );
	return symbol ? NSAddressOfSymbol( symbol ) : NULL;
}

std::string LowLevelWindow_MacOSX::TryVideoMode( const VideoModeParams& p, bool& newDeviceOut )
{
	// Always set these params.
	m_CurrentParams.bSmoothLines = p.bSmoothLines;
	m_CurrentParams.bTrilinearFiltering = p.bTrilinearFiltering;
	m_CurrentParams.bAnisotropicFiltering = p.bAnisotropicFiltering;
	m_CurrentParams.interlaced = p.interlaced;
	m_CurrentParams.PAL = p.PAL;
	m_CurrentParams.fDisplayAspectRatio = p.fDisplayAspectRatio;
	
	/* Full screen is the window in its own macOS space, the same thing as
	 * Option+Enter. Capturing the display and [NSOpenGLContext setFullScreen]
	 * (deprecated since 10.7) leave the screen black on current macOS: the
	 * captured display covers everything and nothing we draw gets to it.
	 * The window stays the size of the desktop, so the display mode is never
	 * changed and the context is the same one in both modes. */
	const bool bFullScreen = !p.windowed || p.bWindowIsFullscreenBorderless;

#define X(x) p.x != m_CurrentParams.x
	const bool bRebuildContext = X(bpp) || !m_Context;
	const bool bChangeMode = X(width) || X(height) || X(rate) || X(windowed) ||
		X(bWindowIsFullscreenBorderless) ||
		bFullScreen != g_bWindowIsFullScreen || bRebuildContext;
	const bool bChangeVsync = X(vsync) || bRebuildContext;
#undef X
	
	if( !bChangeMode && !bChangeVsync )
		return std::string();
	
	POOL;
	newDeviceOut = false;
	
	ASSERT( p.bpp == 16 || p.bpp == 32 );
	
	if( bRebuildContext )
	{
		bool bShared;
		NSOpenGLContext *newContext = CreateOGLContext( WINDOWED, p.bpp == 16? 16:24, p.bpp == 16? 1:8, 16, m_Context, bShared );
		
		if( !newContext )
			return "Failed to create OGL context.";
		[m_Context release];
		m_Context = newContext;
		newDeviceOut = !bShared;
		m_CurrentParams.bpp = p.bpp;
		[m_BGContext release];
		m_BGContext = nil;
		m_BGContext = CreateOGLContext( WINDOWED, p.bpp == 16? 16:24, p.bpp == 16? 1:8, 16, m_Context, bShared );
		
		if( m_BGContext && !bShared )
		{
			[m_BGContext release];
			m_BGContext = nil;
		}
	}
	
	[m_WindowDelegate performSelectorOnMainThread:@selector(setParams:) withObject:[NSValue valueWithPointer:&p] waitUntilDone:YES];

	dispatch_async(dispatch_get_main_queue(), ^{
		[m_Context setView:[((SMWindowDelegate *)m_WindowDelegate)->m_Window contentView]];
		[m_Context update];
	});
	[m_Context makeCurrentContext];
	
	// In a window too: the game skips its frame limit when vsync is on, so
	// without waiting here nothing would pace the frames.
	g_bWaitForRefresh = false;
	if( g_DisplayLink )
	{
		// Without vsync too: FramePacer goes by the refreshes then.
		const bool bRunning = CVDisplayLinkIsRunning( g_DisplayLink ) ||
			CVDisplayLinkStart( g_DisplayLink ) == kCVReturnSuccess;
		if( !bRunning )
			Locator::getLogger()->warn( "The display link didn't start: vsync is left to OpenGL" );
		g_bWaitForRefresh = p.vsync && bRunning;
	}
	GLint swap = p.vsync && !g_bWaitForRefresh ? 1 : 0;
	[m_Context setValues:&swap forParameter:NSOpenGLCPSwapInterval];
	
	m_CurrentParams.windowed = p.windowed;
	m_CurrentParams.bWindowIsFullscreenBorderless = p.bWindowIsFullscreenBorderless;
	m_CurrentParams.width = p.width;
	m_CurrentParams.height = p.height;
	m_CurrentParams.vsync = p.vsync;
	SetActualParamsFromMode( CGDisplayCurrentMode(kCGDirectMainDisplay) );

	return std::string();
}

// http://lukassen.wordpress.com/2010/01/18/taming-snow-leopard-cgdisplaybitsperpixel-deprication/
static size_t GetDisplayBitsPerPixel( CGDirectDisplayID displayId )
{
	
	CGDisplayModeRef mode = CGDisplayCopyDisplayMode(displayId);
	size_t depth = 0;
	
	CFStringRef pixEnc = CGDisplayModeCopyPixelEncoding(mode);
	if(CFStringCompare(pixEnc, CFSTR(IO32BitDirectPixels), kCFCompareCaseInsensitive) == kCFCompareEqualTo)
		depth = 32;
	else if(CFStringCompare(pixEnc, CFSTR(IO16BitDirectPixels), kCFCompareCaseInsensitive) == kCFCompareEqualTo)
		depth = 16;
	else if(CFStringCompare(pixEnc, CFSTR(IO8BitIndexedPixels), kCFCompareCaseInsensitive) == kCFCompareEqualTo)
		depth = 8;
	
	return depth;

}

void LowLevelWindow_MacOSX::SetActualParamsFromMode( CFDictionaryRef mode )
{
	SInt32 rate;
	bool ret = CFNumberGetValue( (CFNumberRef)CFDictionaryGetValue(mode, CFSTR("RefreshRate")),
				     kCFNumberSInt32Type, &rate );
	
	// The mode has no rate for built-in displays; the display link knows it.
	if( const int iLinkRate = GetDisplayLinkRate() )
		rate = iLinkRate;
	else if( !ret || rate == 0)
		rate = 60;
	m_CurrentParams.rate = rate;

	// The window may still be on its way to its full screen size: Update()
	// takes over the new size when it gets there.
	NSSize size = [[((SMWindowDelegate *)m_WindowDelegate)->m_Window contentView] frame].size;
	
	// In full screen the width and height stay the ones in the options, for
	// the window to come back to.
	if( m_CurrentParams.windowed && !m_CurrentParams.bWindowIsFullscreenBorderless )
	{
		m_CurrentParams.width = int(size.width);
		m_CurrentParams.height = int(size.height);
	}

	m_CurrentParams.bpp = GetDisplayBitsPerPixel( kCGDirectMainDisplay );
	m_ActualParams = ActualVideoModeParams( m_CurrentParams, int(size.width), int(size.height), false );
}

static int GetIntValue( CFTypeRef r )
{
	int ret;
	
	if( !r || CFGetTypeID(r) != CFNumberGetTypeID() || !CFNumberGetValue(CFNumberRef(r), kCFNumberIntType, &ret) )
		return 0;
	return ret;
}

static bool GetBoolValue( CFTypeRef r )
{
	return r && CFGetTypeID( r ) == CFBooleanGetTypeID() && CFBooleanGetValue( CFBooleanRef(r) );
}

static double GetDoubleValue( CFTypeRef r )
{
	double ret;

	if( !r || CFGetTypeID(r) != CFNumberGetTypeID() || !CFNumberGetValue(CFNumberRef(r), kCFNumberDoubleType, &ret) )
		return 0;
	return ret;
}

static DisplayMode ConvertDisplayMode( CFDictionaryRef dict )
{
	int width = GetIntValue( CFDictionaryGetValue(dict, kCGDisplayWidth) );
	int height = GetIntValue( CFDictionaryGetValue(dict, kCGDisplayHeight) );
	double rate = GetDoubleValue( CFDictionaryGetValue(dict, kCGDisplayRefreshRate) );

	return { static_cast<unsigned int> (width), static_cast<unsigned int> (height), rate};
}

void LowLevelWindow_MacOSX::GetDisplaySpecs( DisplaySpecs &specs ) const
{
	CFArrayRef modes = CGDisplayAvailableModes( kCGDirectMainDisplay );
	ASSERT( modes );
	const CFIndex count = CFArrayGetCount( modes );
	
	std::set<DisplayMode> available;
	CFDictionaryRef currentModeDict = CGDisplayCurrentMode( kCGDirectMainDisplay );
	DisplayMode current = ConvertDisplayMode( currentModeDict );
	
	for( CFIndex i = 0; i < count; ++i )
	{
		CFDictionaryRef dict = (CFDictionaryRef)CFArrayGetValueAtIndex( modes, i );
		CFTypeRef safe = CFDictionaryGetValue( dict, kCGDisplayModeIsSafeForHardware );
		
		DisplayMode mode = ConvertDisplayMode( dict );

		if( !mode.width || !mode.height )
			continue;
		if( safe && !GetBoolValue( safe ) )
			continue;
		available.insert( mode );
	}
	// Do not release modes! We don't own them here.
	RectI bounds( 0, 0, current.width, current.height );
	DisplaySpec s( "", "Fullscreen", available, current, bounds );
	specs.insert( s );
}

void LowLevelWindow_MacOSX::SwapBuffers()
{
	if( g_bWaitForRefresh )
		WaitForRefresh();
	CGLFlushDrawable( CGLGetCurrentContext() );
}

void LowLevelWindow_MacOSX::Update()
{
	// Keep the system from sleeping or the screen saver from activating.
	// This talks to another process, so not on every frame: 30 seconds is
	// what Apple recommends.
	static auto nextActivity = std::chrono::steady_clock::time_point::min();
	const auto now = std::chrono::steady_clock::now();
	if( now >= nextActivity )
	{
		UpdateSystemActivity( IdleActivity );
		nextActivity = now + std::chrono::seconds(30);
	}

	if( g_bScreenChanged.exchange(false) )
	{
		if( const int iRate = GetDisplayLinkRate() )
		{
			m_CurrentParams.rate = iRate;
			m_ActualParams.rate = iRate;
		}
	}
	
	LockMutex lock( g_ResizeLock );
	if( likely(!g_bResized) )
		return;
	g_bResized = false;
	if( m_ActualParams.windowWidth == g_iWidth && m_ActualParams.windowHeight == g_iHeight )
		return;
	if( m_CurrentParams.windowed && !m_CurrentParams.bWindowIsFullscreenBorderless )
	{
		m_CurrentParams.width = g_iWidth;
		m_CurrentParams.height = g_iHeight;
	}
	m_ActualParams.windowWidth = g_iWidth;
	m_ActualParams.windowHeight = g_iHeight;
	lock.Unlock(); // Unlock before calling ResolutionChanged().
	dispatch_async(dispatch_get_main_queue(), ^{
	  [m_Context update];
	});
	if (DISPLAY != nullptr)
		DISPLAY->ResolutionChanged();
}

RenderTarget *LowLevelWindow_MacOSX::CreateRenderTarget()
{
	return new RenderTarget_MacOSX( m_Context );
}

void LowLevelWindow_MacOSX::BeginConcurrentRendering()
{
	[m_BGContext setView:[((SMWindowDelegate *)m_WindowDelegate)->m_Window contentView]];
	[m_BGContext makeCurrentContext];
}

/*
 * (c) 2005-2006, 2008 Steve Checkoway
 * All rights reserved.
 * 
 * Permission is hereby granted, free of charge, to any person obtaining a
 * copy of this software and associated documentation files (the
 * "Software"), to deal in the Software without restriction, including
 * without limitation the rights to use, copy, modify, merge, publish,
 * distribute, and/or sell copies of the Software, and to permit persons to
 * whom the Software is furnished to do so, provided that the above
 * copyright notice(s) and this permission notice appear in all copies of
 * the Software and that both the above copyright notice(s) and this
 * permission notice appear in supporting documentation.
 * 
 * THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS
 * OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF
 * MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT OF
 * THIRD PARTY RIGHTS. IN NO EVENT SHALL THE COPYRIGHT HOLDER OR HOLDERS
 * INCLUDED IN THIS NOTICE BE LIABLE FOR ANY CLAIM, OR ANY SPECIAL INDIRECT
 * OR CONSEQUENTIAL DAMAGES, OR ANY DAMAGES WHATSOEVER RESULTING FROM LOSS
 * OF USE, DATA OR PROFITS, WHETHER IN AN ACTION OF CONTRACT, NEGLIGENCE OR
 * OTHER TORTIOUS ACTION, ARISING OUT OF OR IN CONNECTION WITH THE USE OR
 * PERFORMANCE OF THIS SOFTWARE.
 */

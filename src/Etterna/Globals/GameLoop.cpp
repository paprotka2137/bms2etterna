#include "global.h"
#include "IdleWork.h"
#include "Etterna/Models/HighScore/KeyData.h"
#include "Etterna/Models/HighScore/O2JamRecalc.h"
#include "Etterna/Singletons/ReplayRender.h"
#include "RageUtil/Misc/RageTimer.h"
#include "GameLoop.h"
#include "HitchProfiler.h"
#include "Etterna/Singletons/PrefsManager.h"
#include "RageUtil/Graphics/RageDisplay.h"
#include "RageUtil/Graphics/FramePacer.h"
#include "RageUtil/Sound/RageSoundManager.h"
#include "RageUtil/Graphics/RageTextureManager.h"
#include "Core/Services/Locator.hpp"
#include "Etterna/Singletons/GameSoundManager.h"
#include "Etterna/Singletons/ThemeManager.h"
#include "Etterna/Singletons/SongManager.h"
#include "Etterna/Singletons/DownloadManager.h"
#include "Etterna/Singletons/GameState.h"
#include "Etterna/Singletons/InputFilter.h"
#include "Etterna/Singletons/InputMapper.h"
#include "Etterna/Singletons/NetworkSyncManager.h"
#include "RageUtil/Misc/RageInput.h"
#include "Etterna/Singletons/ScreenManager.h"

#include <chrono>
#include <mutex>
#include <thread>

#include "Core/Platform/Platform.hpp"

#ifdef _WIN32
#include <WinUser.h>
#endif

// Static Variables
//// On the next update, change themes, and load sNewScreen.
static std::mutex archMutex;
static bool toggleWindowed, focusChanged;
static bool hasFocus = true;

static bool userQuit = false;
static std::string g_NewTheme;
static std::string g_NewGame;
static bool g_bApplyGraphicsLater = false;
static auto g_AccurateGameplayTimer = RageTimer::Now();
static float g_fUpdateRate = 1;
static Preference<bool> g_bNeverBoostAppPriority("NeverBoostAppPriority",false);
/* experimental: force a specific update rate. This prevents big  animation jumps on frame skips. 0 to disable. */
static Preference<float> g_fConstantUpdateDeltaSeconds("ConstantUpdateDeltaSeconds",0);
static Preference<bool> g_prefFixKeyboardLayout("FixKeyboardLayout", false);
static std::string g_previousLayoutName;
static bool g_bNeverFixKeyboardLayout = false;

#ifdef __APPLE__
/* Without vsync: draw one frame per refresh of the display, just before it,
 * instead of as many as the frame limit allows. See FramePacer.h. */
static Preference<bool> g_bMacFramePacing("MacFramePacing", true);
static FramePacer g_FramePacer;

bool
AreFramesPaced()
{
	return g_FramePacer.IsActive();
}

static void
BeginPacedStep()
{
	FramePacer::Time refresh;
	FramePacer::Duration period{ 0 };
	const bool bActive =
	  g_bMacFramePacing && !PREFSMAN->m_bVsync && GameLoop::isGameFocused() &&
	  !ReplayRender::IsRendering() && !DISPLAY->IsPredictiveFrameLimit() &&
	  GetDisplayRefresh(refresh, period) &&
	  // a frame limit below the refresh rate does its own thing
	  GetFrameLimitTime() <=
		std::chrono::duration<double>(period).count() * 1.05;
	g_FramePacer.BeginStep(
	  FramePacer::Clock::now(), bActive, refresh, period);
}

static void
EndPacedStep()
{
	if (!g_FramePacer.IsActive())
		return;
	// input is handled as often as the frame limit says, 1000 times a second
	// at most
	const auto step = std::max<FramePacer::Duration>(
	  std::chrono::milliseconds(1),
	  std::chrono::duration_cast<FramePacer::Duration>(
		std::chrono::duration<double>(GetFrameLimitTime())));
	const auto until = g_FramePacer.NextStep(FramePacer::Clock::now(), step);
	// a sleep may take a bit longer than asked, so only yield near the end
	const auto sleepUntil = until - std::chrono::microseconds(500);
	if (sleepUntil > FramePacer::Clock::now())
		std::this_thread::sleep_until(sleepUntil);
	while (FramePacer::Clock::now() < until)
		std::this_thread::yield();
}
#endif

static void
setEnglishLayout()
{
#ifdef _WIN32
	char buffer2[KL_NAMELENGTH];
	GetKeyboardLayoutName(buffer2);
	std::string layout2(buffer2);
	g_previousLayoutName = layout2;

	// to require a game restart if it is turned on midgame
	if (!g_prefFixKeyboardLayout.Get()) {
		g_bNeverFixKeyboardLayout = true;
	}
	if (g_bNeverFixKeyboardLayout) {
		return;
	}

	Locator::getLogger()->info(
	  "Keyboard layout is switching from {} to English 00000409", layout2);

	// 00000409 is US standard
	LoadKeyboardLayoutA("00000409", KLF_ACTIVATE | KLF_SETFORPROCESS);
#endif
}

static void
loadPreviousLayout()
{

	// this is unguarded because it should Just Work
	// but if peoples layouts start breaking, this is why

#ifdef _WIN32
	LoadKeyboardLayoutA(g_previousLayoutName.c_str(),
						KLF_ACTIVATE | KLF_SETFORPROCESS);

	char buffer1[KL_NAMELENGTH];
	GetKeyboardLayoutName(buffer1);
	std::string layout1(buffer1);
	Locator::getLogger()->info("Loaded external keyboard layout {}", layout1);
#endif
}

// Static Functions
static void CheckGameLoopTimerSkips(float fDeltaTime) {
	if (!PREFSMAN->m_bLogSkips)
		return;

	static int iLastFPS = 0;
	int iThisFPS = DISPLAY->GetFPS();

	/* If vsync is on, and we have a solid framerate (vsync == refresh and we've
	 * sustained this for at least one second), we expect the amount of time for
	 * the last frame to be 1/FPS. */
	if (iThisFPS != (*DISPLAY->GetActualVideoModeParams()).rate ||
		iThisFPS != iLastFPS) {
		iLastFPS = iThisFPS;
		return;
	}

	const float fExpectedTime = 1.0f / iThisFPS;
	const float fDifference = fDeltaTime - fExpectedTime;
	if (fabsf(fDifference) > 0.002f && fabsf(fDifference) < 0.100f)
		Locator::getLogger()->trace("GameLoop timer skip: {} FPS, expected {:.3f}, got {:.3f} ({:.3f} difference)",
				   iThisFPS, fExpectedTime, fDeltaTime, fDifference);
}

static void CheckFocus() {
	if (!GameLoop::didFocusChange())
		return;
	// If we lose focus, we may lose input events, especially key releases.
	INPUTFILTER->Reset();

	if (hasFocus) {
		setEnglishLayout();
	} else {
		loadPreviousLayout();
	}

	// Maintain the Application priority at Above-Normal
	// This helps to mitigate game stutter caused by CPU scheduling between frames
	if (hasFocus)
		Core::Platform::boostPriority();
	else
		Core::Platform::unboostPriority();
}

// Anonymous Namespace
#include "Etterna/Models/Misc/Game.h"
#include "Etterna/Singletons/GameManager.h"
#include "StepMania.h" // XXX
#include "Etterna/Singletons/LuaManager.h"
#include "Etterna/Singletons/MessageManager.h"
#include "Etterna/Models/Misc/ScreenDimensions.h"

// res extensa: the display preferences, applied at the top of a frame (not
// in the middle of input or a draw), the way Options applies them but
// without starting the theme over. When the screen's shape changed, SCREEN_*
// and the metrics that use them are read again and the overlay screens are
// built again (as Options does before its theme reload); the screen that is
// up is the theme's to load again (GraphicOptionsApplied, aspectChanged).
static void
DoApplyGraphicsLater()
{
	g_bApplyGraphicsLater = false;
	std::string sError;
	const bool bOk = StepMania::TryApplyGraphicOptions(sError);

	// SCREEN_* as Lua has them (from the last time they were set) against
	// what the display preferences give now
	int iLuaW = 0;
	int iLuaH = 0;
	{
		Lua* L = LUA->Get();
		lua_getglobal(L, "SCREEN_WIDTH");
		iLuaW = static_cast<int>(lua_tonumber(L, -1));
		lua_pop(L, 1);
		lua_getglobal(L, "SCREEN_HEIGHT");
		iLuaH = static_cast<int>(lua_tonumber(L, -1));
		lua_pop(L, 1);
		LUA->Release(L);
	}
	const bool bAspectChanged =
	  iLuaW != static_cast<int>(SCREEN_WIDTH) ||
	  iLuaH != static_cast<int>(SCREEN_HEIGHT);
	if (bAspectChanged) {
		THEME->UpdateLuaGlobals();
		THEME->ReloadSubscribers();
		SCREENMAN->ThemeChanged();
		MESSAGEMAN->Broadcast("ReloadedScripts");
	}

	Message msg("GraphicOptionsApplied");
	msg.SetParam("ok", bOk);
	msg.SetParam("error", sError);
	msg.SetParam("aspectChanged", bAspectChanged);
	MESSAGEMAN->Broadcast(msg);
}
namespace {
    void DoChangeTheme() {
        SAFE_DELETE(SCREENMAN);
        TEXTUREMAN->DoDelayedDelete();

        // In case the previous theme overloaded class bindings, reinitialize them.
        LUA->RegisterTypes();

        // We always need to force the theme to reload because we cleared the lua
        // state by calling RegisterTypes so the scripts in Scripts/ need to run.
        THEME->SwitchThemeAndLanguage(
          g_NewTheme, THEME->GetCurLanguage(), PREFSMAN->m_bPseudoLocalize, true);
        PREFSMAN->m_sTheme.Set(g_NewTheme);

        // Apply the new window title, icon and aspect ratio.
        StepMania::ApplyGraphicOptions();

        SCREENMAN = new ScreenManager();

		if (SOUND)
			SOUND->StopMusic();

        StepMania::ResetGame();
        SCREENMAN->ThemeChanged();
        // The previous system for changing the theme fetched the "NextScreen"
        // metric from the current theme, then changed the theme, then tried to
        // set the new screen to the name that had been fetched.
        // If the new screen didn't exist in the new theme, there would be a
        // crash.
        // So now the correct thing to do is for a theme to specify its entry
        // point after a theme change, ensuring that we are going to a valid
        // screen and not crashing. -Kyz
        std::string new_screen = THEME->GetMetric("Common", "InitialScreen");
        if (THEME->HasMetric("Common", "AfterThemeChangeScreen")) {
            std::string after_screen =
              THEME->GetMetric("Common", "AfterThemeChangeScreen");
            if (SCREENMAN->IsScreenNameValid(after_screen)) {
                new_screen = after_screen;
            }
        }
        if (!SCREENMAN->IsScreenNameValid(new_screen)) {
            new_screen = "ScreenInitialScreenIsInvalid";
        }
        SCREENMAN->SetNewScreen(new_screen);

        g_NewTheme = std::string();
    }
    void DoChangeGame() {
        const Game* g = GAMEMAN->StringToGame(g_NewGame);
        ASSERT(g != nullptr);
        GAMESTATE->SetCurGame(g);

		bool theme_changing = false;
		// The prefs allow specifying a different default theme to use for each
		// game type.  So if a theme name isn't passed in, fetch from the prefs.
		if (g_NewTheme.empty()) {
			g_NewTheme = PREFSMAN->m_sTheme.Get();
		}
		if (g_NewTheme != THEME->GetCurThemeName() &&
			THEME->IsThemeSelectable(g_NewTheme)) {
			theme_changing = true;
		}

		if (theme_changing) {
			SAFE_DELETE(SCREENMAN);
			TEXTUREMAN->DoDelayedDelete();
			LUA->RegisterTypes();
			THEME->SwitchThemeAndLanguage(
			  g_NewTheme, THEME->GetCurLanguage(), PREFSMAN->m_bPseudoLocalize);
			PREFSMAN->m_sTheme.Set(g_NewTheme);
			StepMania::ApplyGraphicOptions();
			SCREENMAN = new ScreenManager();
		}

        // reset gamestate to deal with new Game
        StepMania::ResetGame();

        // point us to the new Screen to end up on after Game change
        // either the initialscreen or something else
        std::string new_screen = THEME->GetMetric("Common", "InitialScreen");
        std::string after_screen;
		if (theme_changing) {
			SCREENMAN->ThemeChanged();
			if (THEME->HasMetric("Common", "AfterGameAndThemeChangeScreen")) {
				after_screen =
				  THEME->GetMetric("Common", "AfterGameAndThemeChangeScreen");
			}
		} else {
			if (THEME->HasMetric("Common", "AfterGameChangeScreen")) {
				after_screen =
				  THEME->GetMetric("Common", "AfterGameChangeScreen");
			}
		}
        if (SCREENMAN->IsScreenNameValid(after_screen)) {
            new_screen = after_screen;
        }
        SCREENMAN->SetNewScreen(new_screen);

        // Set the input scheme for the new game, and load keymaps.
        if (INPUTMAPPER != nullptr) {
            INPUTMAPPER->SetInputScheme(&g->m_InputScheme);
            INPUTMAPPER->ReadMappingsFromDisk();
        }
        // aj's comment transplanted from ScreenOptionsMasterPrefs.cpp:GameSel. -Kyz
        /* Reload metrics to force a refresh of CommonMetrics::DIFFICULTIES_TO_SHOW,
         * mainly if we're not switching themes. I'm not sure if this was the
         * case going from theme to theme, but if it was, it should be fixed
         * now. There's probably be a better way to do it, but I'm not sure
         * what it'd be. -aj */
        THEME->UpdateLuaGlobals();
		SCREENMAN->ReloadOverlayScreens();
        THEME->ReloadMetrics();
        g_NewGame = std::string();
        g_NewTheme = std::string();
        MESSAGEMAN->Broadcast("ReloadedScripts");
        MESSAGEMAN->Broadcast("GameChanged");
    }
} // namespace

namespace GameLoop {
    bool hasUserQuit(){
        return userQuit;
    }

    void setUserQuit(){
        userQuit = true;
    }

	void loadSavedLayout()
	{
		loadPreviousLayout();
	}

    void setGameFocused(bool isFocused){
        if(isFocused == hasFocus)
            return;
        hasFocus = isFocused;

        Locator::getLogger()->trace("App {} focus", isFocused ? "has" : "doesn't have");
        std::lock_guard<std::mutex> lock(archMutex);
        focusChanged = true;
    }

    bool isGameFocused(){
        return hasFocus;
    }

    bool didFocusChange(){
        std::lock_guard<std::mutex> lock(archMutex);
        bool temp = focusChanged;
        focusChanged = false;
        return temp;
    }

    void setToggleWindowed(){
        std::lock_guard<std::mutex> lock(archMutex);
        toggleWindowed = true;
    }

    bool GetAndClearToggleWindowed(){
        std::lock_guard<std::mutex> lock(archMutex);
        bool temp = toggleWindowed;
        toggleWindowed = false;
        return temp;
    }

    void SetUpdateRate(float fUpdateRate) {
        g_fUpdateRate = fUpdateRate;
    }

	float GetUpdateRate() {
		return g_fUpdateRate;
    }

    void ChangeTheme(const std::string& sNewTheme) {
        g_NewTheme = sNewTheme;
    }

    void ApplyGraphicOptionsLater() {
        g_bApplyGraphicsLater = true;
    }

    void ChangeGame(const std::string& new_game, const std::string& new_theme) {
        g_NewGame = new_game;
        g_NewTheme = new_theme;
    }

    void RunGameLoop() {
		Core::Platform::boostPriority();

		// set to the english layout if applicable
		// this saves the system layout for the first time
		setEnglishLayout();

        while (!GameLoop::hasUserQuit()) {
            // a game or theme change applies the display preferences itself
            const bool bStartingOver = !g_NewGame.empty() || !g_NewTheme.empty();
            if (!g_NewGame.empty()) {
                DoChangeGame();
            }
            if (!g_NewTheme.empty()) {
                DoChangeTheme();
            }
            if (g_bApplyGraphicsLater) {
                if (!bStartingOver)
                    DoApplyGraphicsLater();
                g_bApplyGraphicsLater = false;
            }

            // Update
            // res extensa: while a replay is rendered to a video, this moves
            // the clock
            ReplayRender::BeginStep();
#ifdef __APPLE__
            BeginPacedStep();
#endif
            auto now = RageTimer::Now();
            std::chrono::duration<float> frameStart = now - g_AccurateGameplayTimer;
            float fDeltaTime = frameStart.count();
            g_AccurateGameplayTimer = now;

            if (g_fConstantUpdateDeltaSeconds > 0)
                fDeltaTime = g_fConstantUpdateDeltaSeconds;

            CheckGameLoopTimerSkips(fDeltaTime);

            fDeltaTime *= g_fUpdateRate;

            HitchProf::BeginFrame();
            CheckFocus();

            // Update SOUNDMAN early (before any RageSound::GetPosition calls), to
            // flush position data.
            SOUNDMAN->Update();

            /* Update song beat information -before- calling update on all the
             * classes that depend on it. If you don't do this first, the classes
             * are all acting on old information and will lag. (but no longer
             * fatally, due to timestamping -glenn) */
            SOUND->Update(fDeltaTime);
            HitchProf::EndPhase("sound");
            TEXTUREMAN->Update(fDeltaTime);
            HitchProf::EndPhase("textures");
            GAMESTATE->Update(fDeltaTime);
            HitchProf::EndPhase("gamestate");
            SCREENMAN->Update(fDeltaTime);
            HitchProf::EndPhase("screens");
            NSMAN->Update(fDeltaTime);
            DLMAN->Update(fDeltaTime);
            IdleWork::Update(fDeltaTime);
            O2JamRecalc::Update(fDeltaTime);
            KeyData::Update(fDeltaTime);
            HitchProf::EndPhase("net");

            /* Important: Process input AFTER updating game logic, or input will be
             * acting on song beat from last frame */
            StepMania::HandleInputEvents(fDeltaTime);
            HitchProf::EndPhase("input");

            static float deviceCheckWait = 0.f;
            deviceCheckWait += fDeltaTime;

            if (deviceCheckWait >= 1.0f) {
                deviceCheckWait = 0.f;

                if (INPUTMAN->DevicesChanged()) {
                    INPUTFILTER->Reset(); // fix "buttons stuck" if button held
                                          // while unplugged
                    INPUTMAN->LoadDrivers();
                    std::string sMessage;
                    if (INPUTMAPPER->CheckForChangedInputDevicesAndRemap(sMessage))
                        SCREENMAN->SystemMessage(sMessage);
                }
            }

            // Render
#ifdef __APPLE__
            if (g_FramePacer.DrawsThisStep()) {
                if (ReplayRender::DrawsThisStep())
                    SCREENMAN->Draw();
                g_FramePacer.Drawn(FramePacer::Clock::now());
            }
#else
            if (ReplayRender::DrawsThisStep())
                SCREENMAN->Draw();
#endif
            HitchProf::EndPhase("draw");
            ReplayRender::EndStep();
            ReplayRender::Update();

			// Don't burn CPU while unfocused
			if (!GameLoop::isGameFocused() && !ReplayRender::IsRendering() &&
				PREFSMAN->m_UnfocusedSleepMillisecs > 0)
				std::this_thread::sleep_for(std::chrono::milliseconds(
				  PREFSMAN->m_UnfocusedSleepMillisecs));
            HitchProf::EndFrame();
#ifdef __APPLE__
            EndPacedStep();
#endif
        }

        ReplayRender::Shutdown();
    	Core::Platform::unboostPriority();
    }

}






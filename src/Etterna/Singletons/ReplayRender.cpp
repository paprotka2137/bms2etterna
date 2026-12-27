#include "Etterna/Globals/global.h"
#include "ReplayRender.h"

#include "Core/Platform/Platform.hpp"
#include "Core/Services/Locator.hpp"
#include "Etterna/Actor/Base/BitmapText.h"
#include "Etterna/Actor/Base/Quad.h"
#include "Etterna/Globals/GameLoop.h"
#include "Etterna/Models/HighScore/HighScore.h"
#include "Etterna/Models/Misc/InputEventPlus.h"
#include "Etterna/Models/Misc/LocalizedString.h"
#include "Etterna/Models/Misc/ScreenDimensions.h"
#include "Etterna/Models/Songs/Song.h"
#include "Etterna/Models/Songs/SongOptions.h"
#include "Etterna/Models/StepsAndStyles/Steps.h"
#include "Etterna/Screen/Gameplay/ScreenGameplay.h"
#include "Etterna/Screen/Others/ScreenWithMenuElements.h"
#include "GameSoundManager.h"
#include "GameState.h"
#include "LuaManager.h"
#include "MessageManager.h"
#include "RageUtil/Graphics/RageDisplay.h"
#include "RageUtil/Misc/RageTimer.h"
#include "RageUtil/Sound/RageSoundManager.h"
#include "RageUtil/Sound/RageSoundReader_PostBuffering.h"
#include "RageUtil/Utils/RageUtil.h"
#include "ReplayManager.h"
#include "ScreenManager.h"
#include "ThemeManager.h"

#ifdef RX_VIDEO_WRITER
#include "arch/MovieTexture/VideoWriter_FFMpeg.h"
#endif

#include <algorithm>
#include <chrono>
#include <cmath>
#include <cstdlib>
#include <memory>
#include <thread>

#ifndef RX_VIDEO_WRITER

// No FFmpeg in this build (Linux on ARM).
namespace ReplayRender {
bool
IsAvailable()
{
	return false;
}
void
Arm(const Options& /*options*/)
{
}
void
OnReplayBegins()
{
}
bool
IsRendering()
{
	return false;
}
bool
IsActive()
{
	return false;
}
void
BeginStep()
{
}
bool
DrawsThisStep()
{
	return true;
}
void
EndStep()
{
}
void
Update()
{
}
void
Input(const InputEventPlus& /*input*/)
{
}
void
Cancel(const std::string& /*sReason*/)
{
}
void
Shutdown()
{
}
bool
WantsFrame()
{
	return false;
}
uint8_t*
GetFrameBuffer(int /*iWidth*/, int /*iHeight*/, int /*iPitch*/)
{
	return nullptr;
}
void
FrameDone(bool /*bBGR*/, bool /*bBottomUp*/)
{
}
void
DrawOverlay()
{
}
}

#else

namespace fs = ghc::filesystem;
using SteadyClock = std::chrono::steady_clock;

namespace {
/* Updates per frame of the video. A sound that starts in one of them is heard
 * from the next one on, so this is how exact hit sounds are: 1/240 s. */
constexpr int steps_per_frame = 4;

/* Discord takes files up to 20 MB... */
constexpr double discord_bytes = 18.6e6; // ...with room for the mp4 itself
constexpr int discord_audio_bitrate = 128000;
constexpr int discord_height = 720;

enum State
{
	STATE_IDLE,
	STATE_ARMED,
	STATE_RENDERING,
	STATE_FINISHING // the game goes on, the encoder writes the rest
};

struct File
{
	fs::path temporary;
	fs::path finished;
};

State g_State = STATE_IDLE;
ReplayRender::Options g_Options;
std::unique_ptr<VideoWriter> g_pWriter;
std::vector<File> g_vFiles;
bool g_bKeepFiles = false;
std::string g_sReason; // of a cancelled rendering

SteadyClock::time_point g_Start;	 // on the game's clock
SteadyClock::time_point g_RealStart; // on the real one
int64_t g_iStep = 0;
bool g_bDraws = false;
bool g_bGotFrame = false;
bool g_bHadFrame = false;
int g_iWidth = 0, g_iHeight = 0;
std::unique_ptr<VideoWriter::Picture> g_pPicture;

double g_fExpectedSeconds = 0; // of the whole video
int64_t g_iResultStep = -1;	   // when the result screen came
int64_t g_iOtherStep = -1;	   // when any other screen came
SteadyClock::time_point g_LastCancelPress;

std::unique_ptr<BitmapText> g_pText;
std::unique_ptr<Quad> g_pBack, g_pBar;

double
StepsToSeconds(int64_t iSteps)
{
	return static_cast<double>(iSteps) / (g_Options.iFPS * steps_per_frame);
}

double
SecondsSince(SteadyClock::time_point when)
{
	const std::chrono::duration<double> passed = SteadyClock::now() - when;
	return passed.count();
}

fs::path
VideoFolder()
{
	const char* pRoot = std::getenv("ETTERNA_ROOT_DIR");
	const fs::path root = pRoot != nullptr && *pRoot != '\0'
							? fs::u8path(pRoot)
							: Core::Platform::getAppDirectory();
	return root / "Videos";
}

std::string
FileNameFor(const HighScore* pScore)
{
	std::string sName = "replay";
	if (GAMESTATE->m_pCurSong != nullptr)
		sName = GAMESTATE->m_pCurSong->GetDisplayMainTitle();
	if (sName.size() > 80) {
		sName.resize(80);
		// not in the middle of a character
		while (!sName.empty() && (sName.back() & 0xC0) == 0x80)
			sName.pop_back();
		if (!sName.empty() && (sName.back() & 0x80) != 0)
			sName.pop_back();
	}
	if (GAMESTATE->m_pCurSteps != nullptr)
		sName += " [" +
				 DifficultyToString(GAMESTATE->m_pCurSteps->GetDifficulty()) +
				 "]";
	if (pScore != nullptr)
		sName += ssprintf(" %.2f%% %s",
						  pScore->GetWifeScore() * 100.f,
						  pScore->GetScoreKey().substr(0, 8).c_str());
	for (auto& c : sName) {
		if (static_cast<unsigned char>(c) < 32 ||
			std::string("<>:\"/\\|?*").find(c) != std::string::npos)
			c = '_';
	}
	return sName;
}

/* A new video of the same score takes the place of the old one. Windows
 * refuses that while the old one is open in a player: then it gets a number.
 * Returns where the video is now. */
fs::path
MoveToFinal(const File& file)
{
	for (int i = 1; i < 100; ++i) {
		auto to = file.finished;
		if (i > 1)
			to.replace_filename(fs::u8path(file.finished.stem().u8string() +
										   ssprintf(" (%d).mp4", i)));
		std::error_code error;
		fs::rename(file.temporary, to, error);
		if (!error)
			return to;
	}
	return file.temporary;
}

void
MakeOverlay()
{
	g_pText = std::make_unique<BitmapText>();
	g_pText->LoadFromFont(THEME->GetPathF("Common", "normal"));
	g_pText->SetXY(SCREEN_CENTER_X, 14);
	g_pText->SetZoom(0.45F);
	g_pText->SetShadowLength(0);
	g_pBack = std::make_unique<Quad>();
	g_pBack->SetWidth(360);
	g_pBack->SetHeight(28);
	g_pBack->SetXY(SCREEN_CENTER_X, 14);
	g_pBack->SetDiffuse(RageColor(0, 0, 0, 0.85F));
	g_pBar = std::make_unique<Quad>();
	g_pBar->SetHeight(2);
	g_pBar->SetHorizAlign(align_left);
	g_pBar->SetXY(SCREEN_CENTER_X - 180, 27);
	g_pBar->SetDiffuse(RageColor(1, 1, 1, 0.9F));
}

void
DeleteOverlay()
{
	g_pText.reset();
	g_pBack.reset();
	g_pBar.reset();
}

/* Give the clock and the sound back. bKeep: the video is complete. */
void
Stop(bool bKeep)
{
	if (g_State != STATE_RENDERING)
		return;

	Locator::getLogger()->info(
	  "ReplayRender: {} after {:.2f} s of video, {:.2f} s of work",
	  bKeep ? "done" : "cancelled",
	  StepsToSeconds(g_iStep),
	  SecondsSince(g_RealStart));

	SOUNDMAN->StopRendering();
	SOUNDMAN->SetMixVolume();
	RageTimer::StopManualClock();
	g_pPicture.reset();
	DeleteOverlay();

	g_bKeepFiles = bKeep;
	if (bKeep)
		g_pWriter->Finish();
	else
		g_pWriter->Abort();
	g_State = STATE_FINISHING;
}

/* The replay is over, back to where it was started. */
void
LeaveScreen()
{
	auto* pScreen = SCREENMAN->GetTopScreen();
	if (pScreen == nullptr)
		return;
	if (auto* pGameplay = dynamic_cast<ScreenGameplay*>(pScreen))
		pGameplay->BeginBackingOutFromGameplay();
	else if (pScreen->GetScreenType() == evaluation) {
		if (auto* pMenu = dynamic_cast<ScreenWithMenuElements*>(pScreen))
			pMenu->StartTransitioningScreen(SM_GoToNextScreen);
	}
}

void
Announce(const std::string& sText, bool bSaved)
{
	Locator::getLogger()->info("ReplayRender: {}", sText);
	SCREENMAN->SystemMessage(sText);
	Message msg("ReplayRenderEnded");
	msg.SetParam("Saved", bSaved);
	msg.SetParam("Text", sText);
	MESSAGEMAN->Broadcast(msg);
}
}

bool
ReplayRender::IsAvailable()
{
	return true;
}

void
ReplayRender::Arm(const Options& options)
{
	// a second one has to wait until the first file is written
	if (g_State == STATE_RENDERING)
		return;
	if (g_State == STATE_FINISHING) {
		SCREENMAN->SystemMessage("The last video is still being saved");
		return;
	}
	g_Options = options;
	g_Options.iFPS = std::clamp(g_Options.iFPS, 10, 240);
	g_Options.fResultSeconds = std::clamp(g_Options.fResultSeconds, 0.f, 60.f);
	g_State = STATE_ARMED;
}

void
ReplayRender::OnReplayBegins()
{
	if (g_State != STATE_ARMED)
		return;
	g_State = STATE_IDLE;

	const auto* pMode = DISPLAY->GetActualVideoModeParams();
	// H.264 with 4:2:0 color only has even sizes
	g_iWidth = pMode->windowWidth & ~1;
	g_iHeight = pMode->windowHeight & ~1;

	auto* pSong = GAMESTATE->m_pCurSong.Get();
	const float fRate =
	  std::max(GAMESTATE->m_SongOptions.GetCurrent().m_fMusicRate, 0.05F);
	// some seconds before and after the notes
	g_fExpectedSeconds = 8 + g_Options.fResultSeconds;
	if (pSong != nullptr)
		g_fExpectedSeconds += pSong->GetLastSecond() / fRate;

	std::error_code error;
	const auto folder = VideoFolder();
	fs::create_directories(folder, error);
	const auto sName = FileNameFor(REPLAYS->GetActiveReplayScore());

	VideoWriter::Settings settings;
	settings.iFPS = g_Options.iFPS;
	settings.iSampleRate = SOUNDMAN->GetDriverSampleRate();
	g_vFiles.clear();
	const auto add = [&](VideoWriter::Output output,
						 const std::string& sTemporary,
						 const std::string& sSuffix) {
		File file;
		file.temporary = folder / sTemporary;
		file.finished = folder / fs::u8path(sName + sSuffix + ".mp4");
		output.sPath = file.temporary.u8string();
		settings.vOutputs.push_back(output);
		g_vFiles.push_back(file);
	};

	VideoWriter::Output full;
	full.iWidth = g_iWidth;
	full.iHeight = g_iHeight;
	add(full, "rendering.tmp", "");

	if (g_Options.bDiscord) {
		VideoWriter::Output discord;
		discord.iHeight = std::min(g_iHeight, discord_height) & ~1;
		discord.iWidth =
		  static_cast<int>(
			std::lround(static_cast<double>(g_iWidth) * discord.iHeight /
						g_iHeight)) &
		  ~1;
		discord.iAudioBitrate = discord_audio_bitrate;
		discord.iVideoBitrate = static_cast<int>(
		  std::clamp(discord_bytes * 8 / g_fExpectedSeconds -
					   discord_audio_bitrate,
					 150e3,
					 8e6));
		// it has few bits to spend, so spend time on them
		discord.sPreset = "medium";
		add(discord, "rendering-discord.tmp", " discord");
	}

	std::string sError;
	g_pWriter = VideoWriter::Open(settings, sError);
	if (g_pWriter == nullptr) {
		for (const auto& file : g_vFiles)
			fs::remove(file.temporary, error);
		Announce("Can't render the replay: " + sError, false);
		return;
	}

	Locator::getLogger()->info(
	  "ReplayRender: \"{}\", {}x{}, {} fps, {} Hz, about {:.0f} s",
	  sName,
	  g_iWidth,
	  g_iHeight,
	  g_Options.iFPS,
	  settings.iSampleRate,
	  g_fExpectedSeconds);

	SOUND->StopMusic();
	SOUND->Flush();
	RageTimer::StartManualClock();
	SOUNDMAN->StartRendering();

	/* The volume of the video is not the player's: people play with quiet
	 * music, a video has to be as loud as others. The balance between music
	 * and hit sounds stays. VideoWriter takes care of peaks. */
	const float fBGM = SOUNDMAN->GetBGMVolume();
	const float fActions = SOUNDMAN->GetActionVolume();
	const float fScale = fBGM > 0.01F ? 0.8F / fBGM : 1.F;
	RageSoundReader_PostBuffering::SetMasterVolume(1.F);
	RageSoundReader_PostBuffering::SetBGMVolume(std::min(fBGM * fScale, 1.F));
	RageSoundReader_PostBuffering::SetActionVolume(
	  std::min(fActions * fScale, 1.F));

	MakeOverlay();
	g_Start = RageTimer::Now();
	g_RealStart = SteadyClock::now();
	g_LastCancelPress = SteadyClock::time_point();
	g_iStep = 0;
	g_iResultStep = -1;
	g_iOtherStep = -1;
	g_bHadFrame = false;
	g_sReason.clear();
	g_State = STATE_RENDERING;
}

bool
ReplayRender::IsActive()
{
	return g_State == STATE_ARMED || g_State == STATE_RENDERING;
}

bool
ReplayRender::IsRendering()
{
	return g_State == STATE_RENDERING;
}

void
ReplayRender::BeginStep()
{
	if (g_State != STATE_RENDERING)
		return;

	RageTimer::SetManualNow(
	  g_Start + std::chrono::duration_cast<SteadyClock::duration>(
				  std::chrono::duration<double>(StepsToSeconds(g_iStep))));

	// sounds that were asked for but not started yet
	SOUND->Flush();
	const auto& vSound = SOUNDMAN->MixRendered(StepsToSeconds(g_iStep + 1));
	if (!vSound.empty())
		g_pWriter->AddSound(vSound.data(),
							static_cast<int>(vSound.size() / 2));

	g_bDraws = g_iStep % steps_per_frame == 0;
	g_bGotFrame = false;
	++g_iStep;
}

bool
ReplayRender::DrawsThisStep()
{
	return g_State != STATE_RENDERING || g_bDraws;
}

void
ReplayRender::EndStep()
{
	if (g_State != STATE_RENDERING)
		return;

	auto* pScreen = SCREENMAN->GetTopScreen();
	if (g_bDraws) {
		/* A minimized window can't be drawn. Stand still until it is back. A
		 * screen that is not updated yet is not drawn either, but that one is
		 * only for this step. */
		while (g_State == STATE_RENDERING && !g_bGotFrame &&
			   !GameLoop::hasUserQuit() &&
			   (pScreen == nullptr || !pScreen->IsFirstUpdate())) {
			std::this_thread::sleep_for(std::chrono::milliseconds(10));
			SCREENMAN->Draw();
		}
		if (g_State != STATE_RENDERING)
			return;
		if (!g_bGotFrame) {
			if (!g_bHadFrame) {
				auto pBlack = std::make_unique<VideoWriter::Picture>();
				pBlack->iWidth = g_iWidth;
				pBlack->iHeight = g_iHeight;
				pBlack->iPitch = g_iWidth * 4;
				pBlack->vPixels.resize(pBlack->iPitch * g_iHeight);
				g_pWriter->AddFrame(std::move(pBlack));
				g_bHadFrame = true;
			} else {
				g_pWriter->RepeatFrame();
			}
		}
	}

	if (g_pWriter->HasFailed()) {
		Cancel(g_pWriter->GetError());
		return;
	}

	if (pScreen == nullptr)
		return;
	switch (pScreen->GetScreenType()) {
		case gameplay:
			break;
		case evaluation:
			if (g_iResultStep < 0)
				g_iResultStep = g_iStep;
			if (StepsToSeconds(g_iStep - g_iResultStep) >=
				  g_Options.fResultSeconds &&
				g_iStep % steps_per_frame == 0) {
				Stop(true);
				LeaveScreen();
			}
			break;
		default:
			// between two screens, or the theme shows no result
			if (g_iOtherStep < 0)
				g_iOtherStep = g_iStep;
			if (StepsToSeconds(g_iStep - g_iOtherStep) >= 2 ||
				pScreen->GetScreenType() == game_menu)
				Stop(true);
			break;
	}
}

void
ReplayRender::Update()
{
	if (g_State != STATE_FINISHING || !g_pWriter->IsDone())
		return;

	const auto sError = g_pWriter->GetError();
	g_pWriter.reset();
	g_State = STATE_IDLE;

	std::error_code error;
	if (!g_bKeepFiles || !sError.empty()) {
		for (const auto& file : g_vFiles)
			fs::remove(file.temporary, error);
		if (!sError.empty())
			Announce("The video could not be saved: " + sError, false);
		else
			Announce(g_sReason.empty() ? "Rendering cancelled" : g_sReason,
					 false);
		return;
	}

	std::string sText;
	for (const auto& file : g_vFiles) {
		const auto path = MoveToFinal(file);
		std::error_code sizeError;
		const auto iSize = fs::file_size(path, sizeError);
		sText += ssprintf("%sVideos/%s (%.1f MB)",
						  sText.empty() ? "Video saved: " : "\n",
						  path.filename().u8string().c_str(),
						  sizeError ? 0.0 : iSize / 1e6);
	}
	Announce(sText, true);
}

void
ReplayRender::Input(const InputEventPlus& input)
{
	if (g_State != STATE_RENDERING || input.type != IET_FIRST_PRESS)
		return;
	if (input.DeviceI.button != KEY_ESC && input.MenuI != GAME_BUTTON_BACK)
		return;
	if (g_LastCancelPress != SteadyClock::time_point() &&
		SecondsSince(g_LastCancelPress) < 4)
		Cancel("Rendering cancelled");
	else
		g_LastCancelPress = SteadyClock::now();
}

void
ReplayRender::Cancel(const std::string& sReason)
{
	if (g_State == STATE_ARMED)
		g_State = STATE_IDLE;
	if (g_State != STATE_RENDERING)
		return;
	g_sReason = sReason;
	Stop(false);
	LeaveScreen();
}

void
ReplayRender::Shutdown()
{
	Stop(false);
	DeleteOverlay();
	if (g_pWriter == nullptr)
		return;
	// a video that only has to be written to the end is kept
	while (!g_pWriter->IsDone())
		std::this_thread::sleep_for(std::chrono::milliseconds(5));
	const bool bGood = g_bKeepFiles && g_pWriter->GetError().empty();
	g_pWriter.reset();
	std::error_code error;
	for (const auto& file : g_vFiles) {
		if (bGood)
			MoveToFinal(file);
		else
			fs::remove(file.temporary, error);
	}
	g_State = STATE_IDLE;
}

bool
ReplayRender::WantsFrame()
{
	return g_State == STATE_RENDERING && g_bDraws && !g_bGotFrame;
}

uint8_t*
ReplayRender::GetFrameBuffer(int iWidth, int iHeight, int iPitch)
{
	if (!WantsFrame() || iWidth <= 0 || iHeight <= 0)
		return nullptr;
	if (g_pPicture == nullptr)
		g_pPicture = g_pWriter->GetPicture();
	g_pPicture->iWidth = iWidth;
	g_pPicture->iHeight = iHeight;
	g_pPicture->iPitch = iPitch;
	g_pPicture->vPixels.resize(static_cast<size_t>(iPitch) * iHeight);
	return g_pPicture->vPixels.data();
}

void
ReplayRender::FrameDone(bool bBGR, bool bBottomUp)
{
	g_pPicture->order =
	  bBGR ? VideoWriter::ORDER_BGRA : VideoWriter::ORDER_RGBA;
	g_pPicture->bBottomUp = bBottomUp;
	g_pWriter->AddFrame(std::move(g_pPicture));
	g_bGotFrame = true;
	g_bHadFrame = true;
}

void
ReplayRender::DrawOverlay()
{
	if (g_State != STATE_RENDERING || g_pText == nullptr)
		return;

	const double fDone = std::clamp(
	  StepsToSeconds(g_iStep) / std::max(g_fExpectedSeconds, 1.0), 0.0, 0.999);
	const double fPassed = SecondsSince(g_RealStart);
	std::string sText =
	  ssprintf("Rendering video  %d%%", static_cast<int>(fDone * 100));
	if (fPassed > 3 && fDone > 0.01) {
		const int iLeft =
		  static_cast<int>(std::ceil(fPassed / fDone * (1 - fDone)));
		sText += ssprintf("   %d:%02d left", iLeft / 60, iLeft % 60);
	}
	const bool bAsking = g_LastCancelPress != SteadyClock::time_point() &&
						 SecondsSince(g_LastCancelPress) < 4;
	sText += bAsking ? "   Esc again: cancel" : "   Esc: cancel";
	g_pText->SetText(sText);
	g_pBar->SetWidth(static_cast<float>(360 * fDone));

	DISPLAY->CameraPushMatrix();
	DISPLAY->LoadMenuPerspective(
	  0, SCREEN_WIDTH, SCREEN_HEIGHT, SCREEN_CENTER_X, SCREEN_CENTER_Y);
	g_pBack->Draw();
	g_pBar->Draw();
	g_pText->Draw();
	DISPLAY->CameraPopMatrix();
}

#endif

// lua: whether the "render video" buttons make sense
static int
LuaFunc_ReplayRenderAvailable(lua_State* L)
{
	lua_pushboolean(L, static_cast<int>(ReplayRender::IsAvailable()));
	return 1;
}
LUAFUNC_REGISTER_COMMON(ReplayRenderAvailable);

// lua: whether this replay goes into a video, so the buttons are left out
static int
LuaFunc_ReplayRenderActive(lua_State* L)
{
	lua_pushboolean(L, static_cast<int>(ReplayRender::IsActive()));
	return 1;
}
LUAFUNC_REGISTER_COMMON(ReplayRenderActive);

#include "Etterna/Globals/global.h"
#include "ScreenGameplaySpectate.h"
#include "Etterna/Models/Misc/Difficulty.h"
#include "Etterna/Singletons/GameState.h"
#include "Etterna/Singletons/PrefsManager.h"
#include "Etterna/Singletons/ScreenManager.h"
#include "Etterna/Singletons/StatsManager.h"
#include "Etterna/Models/Songs/Song.h"
#include "Etterna/Actor/Gameplay/ArrowEffects.h"
#include "Etterna/Models/StepsAndStyles/Style.h"
#include "Etterna/Models/Misc/GameConstantsAndTypes.h"
#include "Etterna/Models/Misc/GamePreferences.h"
#include "Etterna/Models/Misc/PlayerInfo.h"
#include "Etterna/Models/Misc/PlayerStageStats.h"
#include "Etterna/Models/NoteData/NoteData.h"
#include "Etterna/Actor/Gameplay/Player.h"
#include "Etterna/Singletons/DownloadManager.h"
#include "Etterna/Singletons/GameSoundManager.h"
#include "Core/Services/Locator.hpp"
#include "Etterna/Singletons/ReplayManager.h"
#include "Etterna/Models/ScoreKeepers/ScoreKeeperNormal.h"
#include "Etterna/Singletons/NetworkSyncManager.h"
#include "Etterna/Singletons/NoteSkinManager.h"
#include "Etterna/Singletons/MessageManager.h"
#include "Etterna/Models/HighScore/Replay.h"

#include "Etterna/Models/Lua/LuaBinding.h"
#include "Etterna/Singletons/LuaManager.h"
#include "Etterna/Models/Misc/PlayerState.h"
#include "Etterna/Models/Songs/SongOptions.h"
#include "Etterna/Actor/Gameplay/LifeMeter.h"
#include "Etterna/Singletons/SongManager.h"

REGISTER_SCREEN_CLASS(ScreenGameplaySpectate);

void
ScreenGameplaySpectate::FillPlayerInfo(std::vector<PlayerInfo>& playerInfoOut)
{
	playerInfoOut.clear();

	playerInfoOut.push_back(PlayerInfo());

	// for now, only 1 can be spectated
	playerInfoOut[0].Load(PLAYER_1,
						MultiPlayer_Invalid,
						true,
						Difficulty_Invalid,
						GameplayMode_Spectate);
}

ScreenGameplaySpectate::ScreenGameplaySpectate()
{
	ASSERT_M(
	  NSMAN->spectating,
	  "You tried to go into ScreenGameplaySpectate while not spectating.");

	auto* replay = REPLAYS->GetSpectateReplay(NSMAN->spectatingWho);
	if (replay != nullptr) {
		auto& pos = GAMESTATE->m_pPlayerState->m_PlayerOptions;
		if (NSMAN->liveSpectate) {
			m_bRestoreOptions = true;
			m_OldPlayerOptions = pos.GetPreferred();
			m_OldSongOptions = GAMESTATE->m_SongOptions.GetPreferred();
			m_iOldStageSeed = GAMESTATE->m_iStageSeed;
			m_iSpectateSeed = replay->GetRngSeed();
		}

		const auto r = replay->GetMusicRate();
		// Set up rate
		GAMESTATE->m_SongOptions.GetPreferred().m_fMusicRate = r;
		GAMESTATE->m_SongOptions.GetCurrent().m_fMusicRate = r;
		GAMESTATE->m_SongOptions.GetSong().m_fMusicRate = r;
		GAMESTATE->m_SongOptions.GetStage().m_fMusicRate = r;

		PlayerOptions po;
		po.Init();
		po.SetForReplay(true);
		po.FromString(replay->GetModifiers());

		if (NSMAN->liveSpectate) {
			// live: everything the player plays with (scroll speed, lanes and
			// random, gauge, noteskin when the spectator has it too)
			const auto& mine = m_OldPlayerOptions;
			if (po.m_sNoteSkin.empty() ||
				!NOTESKIN->DoesNoteSkinExist(po.m_sNoteSkin))
				po.m_sNoteSkin = mine.m_sNoteSkin;
			po.m_bPractice = false;
			// no seed: a random lane option would not match the player's
			if (m_iSpectateSeed == 0) {
				po.m_bTurns[PlayerOptions::TURN_SHUFFLE] = false;
				po.m_bTurns[PlayerOptions::TURN_SOFT_SHUFFLE] = false;
				po.m_bTurns[PlayerOptions::TURN_SUPER_SHUFFLE] = false;
				po.m_bTurns[PlayerOptions::TURN_HRAN_SHUFFLE] = false;
				po.DropSeededBMSArrange();
			}
			po.SetForReplay(false);
			pos.Assign(ModsLevel_Preferred, po);
		} else {
			// Set up transforming mods
			auto f = [&po](PlayerOptions& playerOptions) {
				std::copy(std::begin(po.m_bTurns),
						  std::end(po.m_bTurns),
						  std::begin(playerOptions.m_bTurns));
			};
			f(pos.GetPreferred());
			f(pos.GetCurrent());
			f(pos.GetSong());
			f(pos.GetStage());
		}
	}
}

void
ScreenGameplaySpectate::Init()
{
	ScreenGameplay::Init();
}

void
ScreenGameplaySpectate::LoadPlayer()
{
	// the player's seed, so Random / Shuffle give the same lanes
	if (m_iSpectateSeed != 0)
		GAMESTATE->m_iStageSeed = m_iSpectateSeed;
	GetPlayerInfo()->m_pPlayer->Load();
}

void
ScreenGameplaySpectate::LoadScoreKeeper()
{
	if (m_iSpectateSeed != 0)
		GAMESTATE->m_iStageSeed = m_iSpectateSeed;
	if (GetPlayerInfo()->m_pPrimaryScoreKeeper != nullptr) {
		GetPlayerInfo()->m_pPrimaryScoreKeeper->Load(
		  m_apSongsQueue, GetPlayerInfo()->m_vpStepsQueue);
	}
}

ScreenGameplaySpectate::~ScreenGameplaySpectate()
{
	Locator::getLogger()->debug("ScreenGameplaySpectate::~ScreenGameplaySpectate()");

	if (m_bRestoreOptions) {
		GAMESTATE->m_pPlayerState->m_PlayerOptions.Assign(ModsLevel_Preferred,
														  m_OldPlayerOptions);
		GAMESTATE->m_SongOptions.Assign(ModsLevel_Preferred, m_OldSongOptions);
		GAMESTATE->m_iStageSeed = m_iOldStageSeed;
		MESSAGEMAN->Broadcast("RateChanged");
		MESSAGEMAN->Broadcast("CurrentRateChanged");
	}
	if (m_bLiveBuffering) {
		GAMESTATE->SetPaused(false);
		NSMAN->liveBuffering = false;
	}
	// live: one song at a time, the theme starts the next one again
	if (NSMAN->liveSpectate) {
		NSMAN->spectating = false;
		NSMAN->spectatingWho.clear();
		NSMAN->liveSpectate = false;
	}
}

void
ScreenGameplaySpectate::HandleScreenMessage(const ScreenMessage& SM)
{
	ScreenGameplay::HandleScreenMessage(SM);
}

void
ScreenGameplaySpectate::Update(const float fDeltaTime)
{
	if (GAMESTATE->m_pCurSong == nullptr) {
		ScreenWithMenuElements::Update(fDeltaTime); // NOLINT(bugprone-parent-virtual-call)
		return;
	}

	UpdateLiveBuffer();
	UpdateSongPosition();

	if (m_bZeroDeltaOnNextUpdate) {
		ScreenWithMenuElements::Update(0); // NOLINT(bugprone-parent-virtual-call)
		m_bZeroDeltaOnNextUpdate = false;
	} else {
		ScreenWithMenuElements::Update(fDeltaTime); // NOLINT(bugprone-parent-virtual-call)
	}

	if (SCREENMAN->GetTopScreen() != this) {
		return;
	}

	m_AutoKeysounds.Update(fDeltaTime);

	// the gauge here is filled by the same judgments the player got, so it
	// fails (and ends the song) where theirs did; same rules as ScreenGameplay
	auto failtype =
	  GAMESTATE->GetPlayerFailType(GetPlayerInfo()->GetPlayerState());
	if (failtype == FailType_Off && GetPlayerInfo()->m_pLifeMeter != nullptr &&
		GetPlayerInfo()->m_pLifeMeter->IsBMSGauge()) {
		failtype = FailType_ImmediateContinue;
	}
	if (SONGMAN->InBMSCourse() && GetPlayerInfo()->m_pLifeMeter != nullptr &&
		GetPlayerInfo()->m_pLifeMeter->IsBMSGauge()) {
		failtype = FailType_Immediate;
	}
	if (GetPlayerInfo()->m_pLifeMeter != nullptr) {
		auto& hs = GetPlayerInfo()->GetPlayerState()->m_HealthState;
		const auto OldHealthState = hs;
		if (failtype != FailType_Off &&
			GetPlayerInfo()->m_pLifeMeter->IsFailing()) {
			hs = HealthState_Dead;
		} else if (GetPlayerInfo()->m_pLifeMeter->IsHot()) {
			hs = HealthState_Hot;
		} else if (failtype != FailType_Off &&
				   GetPlayerInfo()->m_pLifeMeter->IsInDanger()) {
			hs = HealthState_Danger;
		} else {
			hs = HealthState_Alive;
		}
		if (hs != OldHealthState) {
			Message msg("HealthStateChanged");
			msg.SetParam("PlayerNumber", GetPlayerInfo()->m_pn);
			msg.SetParam("HealthState", hs);
			msg.SetParam("OldHealthState", OldHealthState);
			MESSAGEMAN->Broadcast(msg);
		}
	}

	GetPlayerInfo()->m_SoundEffectControl.Update(fDeltaTime);

	{
		const auto fSpeed = GAMESTATE->m_SongOptions.GetCurrent().m_fMusicRate;
		auto p = m_pSoundMusic->GetParams();
		if (std::fabs(p.m_fSpeed - fSpeed) > 0.01F && fSpeed >= 0.0F) {
			p.m_fSpeed = fSpeed;
			m_pSoundMusic->SetParams(p);
		}
	}

	switch (m_DancingState) {
		case STATE_DANCING: {
			if (GetPlayerInfo()->m_pLifeMeter != nullptr &&
				failtype != FailType_Off &&
				GetPlayerInfo()->m_pLifeMeter->IsFailing() &&
				!GetPlayerInfo()->GetPlayerStageStats()->m_bFailed) {
				GetPlayerInfo()->GetPlayerStageStats()->m_bFailed = true;
				Message msg("PlayerFailed");
				msg.SetParam("PlayerNumber", GetPlayerInfo()->m_pn);
				MESSAGEMAN->Broadcast(msg);
				if (failtype == FailType_Immediate) {
					m_pSoundMusic->StopPlaying();
					SCREENMAN->PostMessageToTopScreen(SM_NotesEnded, 0);
					m_LyricDisplay.Stop();
				}
			}
			{
				float fSecondsToStartFadingOutMusic;
				float fSecondsToStartTransitioningOut;
				GetMusicEndTiming(fSecondsToStartFadingOutMusic,
								  fSecondsToStartTransitioningOut);

				const auto bAllReallyFailed =
				  STATSMAN->m_CurStageStats.Failed();
				if (bAllReallyFailed) {
					fSecondsToStartTransitioningOut += BEGIN_FAILED_DELAY;
				}

				if (GAMESTATE->m_Position.m_fMusicSeconds >=
					  fSecondsToStartTransitioningOut &&
					!m_NextSong.IsTransitioning() && !GAMESTATE->GetPaused()) {
					this->PostScreenMessage(SM_NotesEnded, 0);
				}
			}
		}
		default:
			break;
	}

	PlayTicks();
	SendCrossedMessages();

	// ArrowEffects::Update call moved because having it happen once per
	// NoteField (which means twice in two player) seemed wasteful. -Kyz
	ArrowEffects::Update();
}

// Live spectating: the presses come from the site about a second at a time.
// Judging past the last one that came would miss notes the player hit, and
// drop long notes they held, so the song waits (music paused) until the
// stream is a couple of seconds ahead again.
static const float LIVE_BUFFER_SECONDS = 2.5F;

void
ScreenGameplaySpectate::UpdateLiveBuffer()
{
	if (!NSMAN->liveSpectate) {
		return;
	}
	const auto done = NSMAN->liveDataComplete ||
					  m_DancingState == STATE_OUTRO ||
					  m_pSoundMusic == nullptr || !m_pSoundMusic->IsPlaying();
	const auto now = GAMESTATE->m_Position.m_fMusicSeconds;
	const auto have = NSMAN->liveDataSeconds;

	if (!m_bLiveBuffering) {
		if (done || now < have - 0.02F) {
			return;
		}
		Locator::getLogger()->info(
		  "Live spectate: waiting for the stream at {:.2f}s (have {:.2f}s)",
		  now,
		  have);
		m_bLiveBuffering = true;
		NSMAN->liveBuffering = true;
		m_pSoundMusic->Pause(true);
		GAMESTATE->SetPaused(true);
		MESSAGEMAN->Broadcast("LiveSpectateBuffering");
		return;
	}

	if (!done && have < now + LIVE_BUFFER_SECONDS) {
		return;
	}

	// go on from where it stopped (as practice mode's unpause)
	Locator::getLogger()->info("Live spectate: going on at {:.2f}s", now);
	m_bLiveBuffering = false;
	NSMAN->liveBuffering = false;
	if (m_pSoundMusic != nullptr && m_pSoundMusic->IsPlaying()) {
		const auto rate = GAMESTATE->m_SongOptions.GetCurrent().m_fMusicRate;
		RageTimer tm;
		const auto fSeconds = m_pSoundMusic->GetPositionSeconds(nullptr, &tm);
		m_pSoundMusic->Stop();
		float fSecondsToStartFadingOutMusic;
		float fSecondsToStartTransitioningOut;
		GetMusicEndTiming(fSecondsToStartFadingOutMusic,
						  fSecondsToStartTransitioningOut);
		auto p = m_pSoundMusic->GetParams();
		p.m_StartSecond = fSeconds - 0.01F;
		p.m_fSpeed = rate;
		p.m_fFadeOutSeconds = MUSIC_FADE_OUT_SECONDS;
		p.m_LengthSeconds = fSecondsToStartFadingOutMusic +
							MUSIC_FADE_OUT_SECONDS - p.m_StartSecond;
		p.StopMode = RageSoundParams::M_CONTINUE;
		p.m_bAccurateSync = true;
		m_pSoundMusic->Play(false, &p);
	}
	if (m_pSoundMusic != nullptr)
		m_pSoundMusic->Pause(false);
	GAMESTATE->SetPaused(false);
	MESSAGEMAN->Broadcast("LiveSpectateBuffering");
}

auto
ScreenGameplaySpectate::Input(const InputEventPlus& input) -> bool
{
	// LOG->Trace( "ScreenGameplaySpectate::Input()" );

	Message msg("");
	if (m_Codes.InputMessage(input, msg)) {
		this->HandleMessage(msg);
	}

	if (m_DancingState != STATE_OUTRO && GAMESTATE->IsHumanPlayer(input.pn) &&
		!m_Cancel.IsTransitioning()) {

		// Exiting gameplay by pressing Back (Immediate Exit)
		auto bHoldingBack = false;
		if (GAMESTATE->GetCurrentStyle(input.pn)->GameInputToColumn(
			  input.GameI) == Column_Invalid) {
			bHoldingBack |= input.MenuI == GAME_BUTTON_BACK;
		}

		if (bHoldingBack) {
			if (((!PREFSMAN->m_bDelayedBack && input.type == IET_FIRST_PRESS) ||
				 (input.DeviceI.device == DEVICE_KEYBOARD &&
				  input.type == IET_REPEAT) ||
				 (input.DeviceI.device != DEVICE_KEYBOARD &&
				  INPUTFILTER->GetSecsHeld(input.DeviceI) >= 1.0F))) {
				Locator::getLogger()->info("Player {} went back", input.pn + 1);
				BeginBackingOutFromGameplay();
			} else if (PREFSMAN->m_bDelayedBack &&
					   input.type == IET_FIRST_PRESS) {
				m_textDebug.SetText(GIVE_UP_BACK_TEXT);
				m_textDebug.PlayCommand("BackOn");
			} else if (PREFSMAN->m_bDelayedBack && input.type == IET_RELEASE) {
				m_textDebug.PlayCommand("TweenOff");
			}

			return true;
		}
	}

	if (!input.GameI.IsValid()) {
		return false;
	}

	return false;
}

void
ScreenGameplaySpectate::SaveStats()
{
	// live: there is no score behind this replay, nothing to reload
	if (NSMAN->liveSpectate) {
		ScreenGameplay::SaveStats();
		return;
	}

	// Reload the notedata after finishing in case we truncated it
	SetupNoteDataFromRow(GAMESTATE->m_pCurSteps, -1);

	// Reload the replay data to make sure it is clean for calculations
	REPLAYS->InitReplayPlaybackForScore(REPLAYS->GetActiveReplayScore(),
										Player::GetTimingWindowScale());

	ScreenGameplay::SaveStats();
}

void
ScreenGameplaySpectate::StageFinished(bool bBackedOut)
{
	Locator::getLogger()->info("Finishing Stage");
	{
		// the theme (BMSSpectate.lua) waits for the player's next song
		Message msg("LiveSpectateFinished");
		msg.SetParam("BackedOut", bBackedOut);
		MESSAGEMAN->Broadcast(msg);
	}
	if (bBackedOut) {
		GAMESTATE->CancelStage();
		return;
	}

	// just to hide an error in eval
	auto ss = StageStats();
	ss.Init();
	STATSMAN->m_vPlayedStageStats.push_back(ss);

	Locator::getLogger()->info("Done Finishing Stage");
}

// lua
class LunaScreenGameplaySpectate : public Luna<ScreenGameplaySpectate>
{
  public:
	

	LunaScreenGameplaySpectate()
	{
		
	}
};

LUA_REGISTER_DERIVED_CLASS(ScreenGameplaySpectate, ScreenGameplay)

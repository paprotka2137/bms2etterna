#ifndef PLAYER_OPTIONS_H
#define PLAYER_OPTIONS_H

class Song;
class Steps;
struct lua_State;

#define ONE(arr)                                                               \
	{                                                                          \
		for (unsigned Z = 0; Z < ARRAYLEN(arr); ++Z)                           \
			(arr)[Z] = 1.0f;                                                   \
	}

#include "GameConstantsAndTypes.h"
#include "PlayerNumber.h"
#include "Etterna/Singletons/PrefsManager.h"

enum LifeType
{
	LifeType_Bar,
	LifeType_Battery,
	LifeType_Time,
	NUM_LifeType,
	LifeType_Invalid
};
auto
LifeTypeToString(LifeType cat) -> const std::string&;
auto
LifeTypeToLocalizedString(LifeType cat) -> const std::string&;
LuaDeclareType(LifeType);

enum DrainType
{
	DrainType_Normal,
	DrainType_NoRecover,
	DrainType_SuddenDeath,
	NUM_DrainType,
	DrainType_Invalid
};
auto
DrainTypeToString(DrainType cat) -> const std::string&;
auto
DrainTypeToLocalizedString(DrainType cat) -> const std::string&;
LuaDeclareType(DrainType);

/** @brief LR2 style life gauges, only used on 7k charts. */
enum BMSGauge
{
	BMSGauge_Easy,
	BMSGauge_Normal,
	BMSGauge_Hard,
	BMSGauge_ExHard,
	BMSGauge_Death,
	NUM_BMSGauge,
	BMSGauge_Invalid
};
auto
BMSGaugeToString(BMSGauge cat) -> const std::string&;
auto
BMSGaugeToLocalizedString(BMSGauge cat) -> const std::string&;
LuaDeclareType(BMSGauge);

/** @brief LR2 judge rank (timing windows), only used on 7k charts. */
enum BMSJudgeRank
{
	BMSJudgeRank_Easy,
	BMSJudgeRank_Normal,
	BMSJudgeRank_Hard,
	BMSJudgeRank_VeryHard,
	NUM_BMSJudgeRank,
	BMSJudgeRank_Invalid
};
auto
BMSJudgeRankToString(BMSJudgeRank cat) -> const std::string&;
auto
BMSJudgeRankToLocalizedString(BMSJudgeRank cat) -> const std::string&;
LuaDeclareType(BMSJudgeRank);

// LR2's windows of each judge rank in seconds (PGREAT, GREAT, GOOD). BAD
// reaches 200ms on every rank, past it a note is a POOR.
inline constexpr float BMS_LR2_BAD_WINDOW_SEC = 0.2F;
inline constexpr float BMS_LR2_WINDOWS[NUM_BMSJudgeRank][3] = {
	{ 0.021F, 0.060F, 0.120F }, // EASY
	{ 0.018F, 0.040F, 0.100F }, // NORMAL
	{ 0.015F, 0.030F, 0.060F }, // HARD
	{ 0.008F, 0.024F, 0.040F }, // VERY HARD
};
/** @brief judgment of a hit |offset| seconds off on a judge rank (W1 PGREAT,
 * W2 GREAT, W3 GOOD, W4 BAD, Miss POOR) */
auto
BMSJudgeOffset(BMSJudgeRank rank, float offset) -> TapNoteScore;
/** @brief judge rank of a bms #RANK (0 VERY HARD .. 3 EASY, 4 VERY EASY),
 * BMSJudgeRank_Invalid when the chart has none (-1) */
auto
BMSJudgeRankFromChartRank(int rank) -> BMSJudgeRank;
/** @brief judge rank saved in a score's modifiers (Easy when none is) */
auto
BMSJudgeRankFromModifiers(const std::string& mods) -> BMSJudgeRank;
/** @brief the modifiers with their judge rank token swapped for rank's */
auto
BMSModifiersWithJudgeRank(const std::string& mods, BMSJudgeRank rank)
  -> std::string;

/** @brief Rules a 7k chart plays by: Auto lets the chart decide (an O2Jam
 * .ojn plays by O2Jam rules, anything else by LR2's), BMS and O2Jam force
 * them for every chart. */
enum BMSPlayMode
{
	BMSPlayMode_Auto,
	BMSPlayMode_BMS,
	BMSPlayMode_O2Jam,
	NUM_BMSPlayMode,
	BMSPlayMode_Invalid
};
auto
BMSPlayModeToString(BMSPlayMode cat) -> const std::string&;
auto
BMSPlayModeToLocalizedString(BMSPlayMode cat) -> const std::string&;
LuaDeclareType(BMSPlayMode);

/** @brief O2Jam long note modifiers, only applied in O2Jam mode on 7k:
 * FLN turns every tap into a long note reaching the next note of its lane,
 * SLN into a short long note. */
enum BMSLNMod
{
	BMSLNMod_Off,
	BMSLNMod_FLN,
	BMSLNMod_SLN,
	NUM_BMSLNMod,
	BMSLNMod_Invalid
};
auto
BMSLNModToString(BMSLNMod cat) -> const std::string&;
auto
BMSLNModToLocalizedString(BMSLNMod cat) -> const std::string&;
LuaDeclareType(BMSLNMod);

/** @brief LR2 style lane arrangement, only applied to 7k charts. */
enum BMSArrange
{
	BMSArrange_Off,
	BMSArrange_Mirror,
	BMSArrange_Random,
	BMSArrange_RRandom,
	BMSArrange_SRandom,
	BMSArrange_HRandom,
	BMSArrange_Custom,
	// shuffles the white lanes (1 3 5 7) among white keys and the blue ones
	// (2 4 6) among blue keys
	BMSArrange_CRandom,
	NUM_BMSArrange,
	BMSArrange_Invalid
};
auto
BMSArrangeToString(BMSArrange cat) -> const std::string&;
auto
BMSArrangeToLocalizedString(BMSArrange cat) -> const std::string&;
LuaDeclareType(BMSArrange);

/** @brief Per-player options that are not saved between sessions. */
class PlayerOptions
{
  public:
	/**
	 * @brief Set up the PlayerOptions with some reasonable defaults.
	 *
	 * This code was taken from Init() to use proper initialization. */
	PlayerOptions()
	  : m_MinTNSToHideNotes(PREFSMAN->m_MinTNSToHideNotes)
	{
		m_sNoteSkin = "";
		ZERO(m_fAccels);
		ONE(m_SpeedfAccels);
		ZERO(m_fEffects);
		ONE(m_SpeedfEffects);
		ZERO(m_fAppearances);
		ONE(m_SpeedfAppearances);
		ZERO(m_fScrolls);
		ONE(m_SpeedfScrolls);
		ZERO(m_bTurns);
		ZERO(m_bTransforms);
	};
	void Init();
	void Approach(const PlayerOptions& other, float fDeltaSeconds);
	[[nodiscard]] auto GetString(bool bForceNoteSkin = false) const
	  -> std::string;
	[[nodiscard]] auto GetSavedPrefsString() const
	  -> std::string; // only the basic options that players would want for
					  // every song
	enum ResetPrefsType
	{
		saved_prefs,
	};
	void ResetPrefs(ResetPrefsType type);
	void ResetSavedPrefs() { ResetPrefs(saved_prefs); };
	void GetMods(std::vector<std::string>& AddTo,
				 bool bForceNoteSkin = false) const;
	void GetTurnMods(std::vector<std::string>& AddTo);
	void ResetModsToStringVector(std::vector<std::string> mods);
	void ResetToggleableMods();
	void GetLocalizedMods(std::vector<std::string>& AddTo) const;
	void FromString(const std::string& sMultipleMods);
	void SetForReplay(bool b) { forReplay = b; }
	bool GetForReplay() const { return forReplay; }
	auto FromOneModString(const std::string& sOneMod,
						  std::string& sErrorDetailOut)
	  -> bool; // On error, return
			   // false and optionally
			   // set sErrorDetailOut
	void ChooseRandomModifiers();
	// Returns true for modifiers that should invalidate a score or otherwise
	// make it impossible to calculate Replay info
	[[nodiscard]] auto ContainsTransformOrTurn() const -> bool;
	// lane arrangements that need the stage seed to be rebuilt
	[[nodiscard]] auto UsesSeededBMSArrange() const -> bool;
	// S-RANDOM or H-RANDOM on either side
	[[nodiscard]] auto UsesTapShuffleBMSArrange() const -> bool;
	// turns off the seeded arrangements (both sides), for replays with no seed
	void DropSeededBMSArrange();

	[[nodiscard]] auto GetInvalidatingModifiers() const
	  -> std::vector<std::string>;

	// Lua
	void PushSelf(lua_State* L);

	auto operator==(const PlayerOptions& other) const -> bool;
	auto operator!=(const PlayerOptions& other) const -> bool
	{
		return !operator==(other);
	}
	auto operator=(PlayerOptions const& other) -> PlayerOptions&;

	/** @brief The various acceleration mods. */
	enum Accel
	{
		ACCEL_BOOST, /**< The arrows start slow, then zoom towards the targets.
					  */
		ACCEL_BRAKE, /**< The arrows start fast, then slow down as they approach
						the targets. */
		ACCEL_WAVE,
		ACCEL_EXPAND,
		ACCEL_BOOMERANG, /**< The arrows start from above the targets, go down,
							then come back up. */
		NUM_ACCELS
	};
	enum Effect
	{
		EFFECT_DRUNK,
		EFFECT_DIZZY,
		EFFECT_CONFUSION,
		EFFECT_MINI,
		EFFECT_TINY,
		EFFECT_FLIP,
		EFFECT_INVERT,
		EFFECT_TORNADO,
		EFFECT_TIPSY,
		EFFECT_BUMPY,
		EFFECT_BEAT,
		EFFECT_XMODE,
		EFFECT_TWIRL,
		EFFECT_ROLL,
		NUM_EFFECTS
	};
	/** @brief The various appearance mods. */
	enum Appearance
	{
		APPEARANCE_HIDDEN,		  /**< The arrows disappear partway up. */
		APPEARANCE_HIDDEN_OFFSET, /**< This determines when the arrows
									 disappear. */
		APPEARANCE_SUDDEN,		  /**< The arrows appear partway up. */
		APPEARANCE_SUDDEN_OFFSET, /**< This determines when the arrows appear.
								   */
		APPEARANCE_STEALTH,		  /**< The arrows are not shown at all. */
		APPEARANCE_BLINK,		  /**< The arrows blink constantly. */
		APPEARANCE_RANDOMVANISH, /**< The arrows disappear, and then reappear in
									a different column. */
		NUM_APPEARANCES
	};
	/** @brief The various turn mods. */
	enum Turn
	{
		TURN_NONE = 0, /**< No turning of the arrows is performed. */
		TURN_MIRROR, /**< The arrows are mirrored from their normal position. */
		TURN_BACKWARDS, /**< The arrows are turned 180 degrees. This does NOT
						   always equal mirror. */
		TURN_LEFT,		/**< The arrows are turned 90 degrees to the left. */
		TURN_RIGHT,		/**< The arrows are turned 90 degress to the right. */
		TURN_SHUFFLE, /**< Some of the arrow columns are changed throughout the
						 whole song. */
		TURN_SOFT_SHUFFLE,	/**< Only shuffle arrow columns on an axis of
							   symmetry. */
		TURN_SUPER_SHUFFLE, /**< Every arrow is placed on a random column. */
		TURN_HRAN_SHUFFLE, // super shuffle but always avoid jacks when possible
		NUM_TURNS
	};
	enum Transform
	{
		TRANSFORM_NOHOLDS,
		TRANSFORM_NOROLLS,
		TRANSFORM_NOMINES,
		TRANSFORM_LITTLE,
		TRANSFORM_WIDE,
		TRANSFORM_BIG,
		TRANSFORM_QUICK,
		TRANSFORM_BMRIZE,
		TRANSFORM_SKIPPY,
		TRANSFORM_MINES,
		TRANSFORM_ATTACKMINES,
		TRANSFORM_ECHO,
		TRANSFORM_STOMP,
		TRANSFORM_JACKJS,
		TRANSFORM_ANCHORJS,
		TRANSFORM_ICYWORLD,
		TRANSFORM_PLANTED,
		TRANSFORM_FLOORED,
		TRANSFORM_TWISTER,
		TRANSFORM_HOLDROLLS,
		TRANSFORM_NOJUMPS,
		TRANSFORM_NOHANDS,
		TRANSFORM_NOLIFTS,
		TRANSFORM_NOFAKES,
		TRANSFORM_NOQUADS,
		TRANSFORM_NOSTRETCH,
		NUM_TRANSFORMS
	};
	enum Scroll
	{
		SCROLL_REVERSE = 0,
		SCROLL_SPLIT,
		SCROLL_ALTERNATE,
		SCROLL_CROSS,
		SCROLL_CENTERED,
		NUM_SCROLLS
	};

	[[nodiscard]] auto GetReversePercentForColumn(int iCol) const
	  -> float; // accounts for all Directions

	PlayerNumber m_pn{ PLAYER_1 }; // Needed for fetching the style.

	LifeType m_LifeType{ LifeType_Bar };
	DrainType m_DrainType{ DrainType_Normal }; // only used with LifeBar
	BMSGauge m_BMSGauge{ BMSGauge_Normal };	   // only used on 7k charts
	BMSJudgeRank m_BMSJudgeRank{ BMSJudgeRank_Easy }; // only used on 7k
	BMSArrange m_BMSArrange{ BMSArrange_Off };		   // only used on 7k
	BMSPlayMode m_BMSPlayMode{ BMSPlayMode_Auto };	   // only used on 7k
	BMSLNMod m_BMSLNMod{ BMSLNMod_Off }; // only used in O2Jam mode on 7k
	// FLN: rows (48 a beat) left free before the next note of the lane
	int m_iBMSFLNGap{ 6 };
	// SLN: rows (48 a beat) a long note lasts
	int m_iBMSSLNLength{ 12 };
	// lane order for BMSArrange_Custom, e.g. "3216547" (lane 1 plays the
	// notes of chart lane 3)
	std::string m_sBMSLanes{ "1234567" };
	// DP / 10K: the 2P side's keys get their own arrangement (m_BMSArrange2P,
	// m_sBMSLanes2P) instead of the 1P one; off = both sides use the 1P one
	bool m_bBMSArrange2P{ false };
	BMSArrange m_BMSArrange2P{ BMSArrange_Off };
	std::string m_sBMSLanes2P{ "1234567" };
	// DP / 10K: FLIP, the 1P and 2P sides (scratch included) swap places
	// before the arrangements are applied
	bool m_bBMSFlip{ false };
	// DP / 10K: S-RANDOM and H-RANDOM shuffle both sides on the same seed.
	// Only for scores from before each side had its own ("SplitSeed" in the
	// modifiers), so their replays keep their lanes; never on for a new play.
	bool m_bBMSSharedSeed{ false };
	// gauge auto shift: lower gauges run alongside the chosen one and the
	// best one that survives decides the clear, only used on 7k
	bool m_bBMSAutoShift{ false };
	// the lowest gauge auto shift drops to (Easy = all the way down); gauges
	// below it don't run, the shown gauge stays on it once all above fail
	BMSGauge m_BMSMinGauge{ BMSGauge_Easy };
	// 7k: judge on each chart's own #RANK (m_BMSJudgeRank for charts
	// without one); ScreenGameplay turns it into the rank for the stage
	bool m_bBMSJudgeAuto{ false };
	int m_BatteryLives{ 4 };
	/* All floats have a corresponding speed setting, which determines how fast
	 * PlayerOptions::Approach approaches. */
	bool m_bSetScrollSpeed{
		false
	}; // true if the scroll speed was set by FromString
	float m_fTimeSpacing{ 0 },
	  m_SpeedfTimeSpacing{ 1.0F }; // instead of Beat spacing (CMods, mMods)
	float m_fMaxScrollBPM{ 0 }, m_SpeedfMaxScrollBPM{ 1.0F };
	float m_fScrollSpeed{ 1.0F },
	  m_SpeedfScrollSpeed{ 1.0F }; // used if !m_bTimeSpacing (xMods)
	float m_fScrollBPM{ 200 },
	  m_SpeedfScrollBPM{ 1.0F }; // used if m_bTimeSpacing (CMod)
	float m_fAccels[NUM_ACCELS]{}, m_SpeedfAccels[NUM_ACCELS]{};
	float m_fEffects[NUM_EFFECTS]{}, m_SpeedfEffects[NUM_EFFECTS]{};
	float m_fAppearances[NUM_APPEARANCES]{},
	  m_SpeedfAppearances[NUM_APPEARANCES]{};
	float m_fScrolls[NUM_SCROLLS]{}, m_SpeedfScrolls[NUM_SCROLLS]{};
	float m_fDark{ 0 }, m_SpeedfDark{ 1.0F };
	float m_fBlind{ 0 }, m_SpeedfBlind{ 1.0F };
	float m_fCover{ 0 }, m_SpeedfCover{
		1.0F
	}; // hide the background per-player--can't think of a good name
	float m_fRandAttack{ 0 }, m_SpeedfRandAttack{ 1.0F };
	float m_fNoAttack{ 0 }, m_SpeedfNoAttack{ 1.0F };
	float m_fPlayerAutoPlay{ 0 }, m_SpeedfPlayerAutoPlay{ 1.0F };
	float m_fPerspectiveTilt{ 0 },
	  m_SpeedfPerspectiveTilt{ 1.0F }; // -1 = near, 0 = overhead, +1 = space
	float m_fSkew{ 0 }, m_SpeedfSkew{ 1.0F }; // 0 = vanish point is in center
											  // of player, 1 = vanish point is
											  // in center of screen

	/* If this is > 0, then the player must have life above this value at the
	 * end of the song to pass.  This is independent of SongOptions::m_FailType.
	 */
	float m_fPassmark{ 0 }, m_SpeedfPassmark{ 1.0F };

	float m_fRandomSpeed{ 0 }, m_SpeedfRandomSpeed{ 1.0F };

	bool m_bTurns[NUM_TURNS]{};
	bool m_bTransforms[NUM_TRANSFORMS]{};
	bool m_bForceHoldReleases{ false };
	bool m_bMuteOnError{ false };
	bool m_bPractice{ false };
	/** @brief The method for which a player can fail a song. */
	FailType m_FailType{ FailType_Immediate };
	TapNoteScore m_MinTNSToHideNotes;

	/**
	 * @brief The Noteskin to use.
	 *
	 * If an empty string, it means to not change from the default. */
	std::string m_sNoteSkin{};
	bool forReplay{ false };

	void NextAccel();
	void NextEffect();
	void NextAppearance();
	void NextTurn();
	void NextTransform();
	void NextPerspective();
	void NextScroll();

	auto GetFirstAccel() -> Accel;
	auto GetFirstEffect() -> Effect;
	auto GetFirstAppearance() -> Appearance;
	auto GetFirstScroll() -> Scroll;

	void SetOneAccel(Accel a);
	void SetOneEffect(Effect e);
	void SetOneAppearance(Appearance a);
	void SetOneScroll(Scroll s);
	void ToggleOneTurn(Turn t);

	// return true if any mods being used will make the song(s) easier
	auto IsEasierForSongAndSteps(Song* pSong,
								 Steps* pSteps,
								 PlayerNumber pn) const -> bool;
};

#endif

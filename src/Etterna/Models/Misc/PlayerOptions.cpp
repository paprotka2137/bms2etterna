#include "Etterna/Globals/global.h"
#include "CommonMetrics.h"
#include "Etterna/Singletons/GameState.h"
#include "Etterna/Singletons/NoteSkinManager.h"
#include "PlayerOptions.h"
#include "RageUtil/Utils/RageUtil.h"
#include "Etterna/Models/Songs/Song.h"
#include "Etterna/Models/StepsAndStyles/Steps.h"
#include "Etterna/Models/StepsAndStyles/Style.h"
#include "Etterna/Singletons/DownloadManager.h"
#include "Etterna/Globals/rngthing.h"
#include "Core/Services/Locator.hpp"

#include <cmath>

static const char* LifeTypeNames[] = {
	"Bar",
	"Battery",
	"Time",
};
XToString(LifeType);
XToLocalizedString(LifeType);
LuaXType(LifeType);

static const char* DrainTypeNames[] = {
	"Normal",
	"NoRecover",
	"SuddenDeath",
};
XToString(DrainType);
XToLocalizedString(DrainType);
LuaXType(DrainType);

static const char* BMSGaugeNames[] = {
	"Easy",
	"Normal",
	"Hard",
	"ExHard",
	"Death",
};
XToString(BMSGauge);
XToLocalizedString(BMSGauge);
LuaXType(BMSGauge);

static const char* BMSJudgeRankNames[] = {
	"Easy",
	"Normal",
	"Hard",
	"VeryHard",
};
XToString(BMSJudgeRank);
XToLocalizedString(BMSJudgeRank);
LuaXType(BMSJudgeRank);

auto
BMSJudgeOffset(BMSJudgeRank rank, float offset) -> TapNoteScore
{
	if (rank < 0 || rank >= NUM_BMSJudgeRank)
		rank = BMSJudgeRank_Easy;
	const auto o = std::fabs(offset);
	if (o <= BMS_LR2_WINDOWS[rank][0])
		return TNS_W1;
	if (o <= BMS_LR2_WINDOWS[rank][1])
		return TNS_W2;
	if (o <= BMS_LR2_WINDOWS[rank][2])
		return TNS_W3;
	if (o <= BMS_LR2_BAD_WINDOW_SEC)
		return TNS_W4;
	return TNS_Miss;
}

auto
BMSJudgeRankFromChartRank(int rank) -> BMSJudgeRank
{
	switch (rank) {
		case 0:
			return BMSJudgeRank_VeryHard;
		case 1:
			return BMSJudgeRank_Hard;
		case 2:
			return BMSJudgeRank_Normal;
		case 3:
		case 4: // VERY EASY, wider than LR2's EASY, which is the widest we have
			return BMSJudgeRank_Easy;
		default:
			return BMSJudgeRank_Invalid;
	}
}

// the tokens PlayerOptions::GetString writes for a judge rank
static auto
IsBMSJudgeToken(const std::string& lower) -> bool
{
	return lower == "easyjudge" || lower == "normaljudge" ||
		   lower == "hardjudge" || lower == "veryhardjudge";
}

auto
BMSJudgeRankFromModifiers(const std::string& mods) -> BMSJudgeRank
{
	const auto m = make_lower(mods);
	if (m.find("veryhardjudge") != std::string::npos)
		return BMSJudgeRank_VeryHard;
	if (m.find("hardjudge") != std::string::npos)
		return BMSJudgeRank_Hard;
	if (m.find("normaljudge") != std::string::npos)
		return BMSJudgeRank_Normal;
	return BMSJudgeRank_Easy;
}

auto
BMSModifiersWithJudgeRank(const std::string& mods, BMSJudgeRank rank)
  -> std::string
{
	std::vector<std::string> tokens;
	split(mods, ",", tokens, true);
	std::vector<std::string> out;
	for (auto t : tokens) {
		Trim(t);
		if (t.empty() || IsBMSJudgeToken(make_lower(t)))
			continue;
		out.push_back(t);
	}
	static const char* names[] = { nullptr,
								   "NormalJudge",
								   "HardJudge",
								   "VeryHardJudge" };
	if (rank > BMSJudgeRank_Easy && rank < NUM_BMSJudgeRank)
		out.emplace_back(names[rank]);
	return join(", ", out);
}

static const char* BMSArrangeNames[] = {
	"Off", "Mirror", "Random", "RRandom", "SRandom", "HRandom", "Custom", "CRandom",
};
XToString(BMSArrange);
XToLocalizedString(BMSArrange);
LuaXType(BMSArrange);

static const char* BMSPlayModeNames[] = {
	"Auto",
	"BMS",
	"O2Jam",
};
XToString(BMSPlayMode);
XToLocalizedString(BMSPlayMode);
LuaXType(BMSPlayMode);

static const char* BMSLNModNames[] = {
	"Off",
	"FLN",
	"SLN",
};
XToString(BMSLNMod);
XToLocalizedString(BMSLNMod);
LuaXType(BMSLNMod);

void
NextFloat(float fValues[], int size);
void
NextBool(bool bValues[], int size);

ThemeMetric<float> RANDOM_SPEED_CHANCE("PlayerOptions", "RandomSpeedChance");
ThemeMetric<float> RANDOM_REVERSE_CHANCE("PlayerOptions",
										 "RandomReverseChance");
ThemeMetric<float> RANDOM_DARK_CHANCE("PlayerOptions", "RandomDarkChance");
ThemeMetric<float> RANDOM_ACCEL_CHANCE("PlayerOptions", "RandomAccelChance");
ThemeMetric<float> RANDOM_EFFECT_CHANCE("PlayerOptions", "RandomEffectChance");
ThemeMetric<float> RANDOM_HIDDEN_CHANCE("PlayerOptions", "RandomHiddenChance");
ThemeMetric<float> RANDOM_SUDDEN_CHANCE("PlayerOptions", "RandomSuddenChance");

static const float CMOD_DEFAULT = 200.0f;
// Is there a better place for this?
// It needs to be a named constant because it's used in several places in
// this file, but nothing else has a named constant for its default value.
// -Kyz

void
PlayerOptions::Init()
{
	m_LifeType = LifeType_Bar;
	m_DrainType = DrainType_Normal;
	m_BMSGauge = BMSGauge_Normal;
	m_BMSJudgeRank = BMSJudgeRank_Easy;
	m_BMSArrange = BMSArrange_Off;
	m_BMSPlayMode = BMSPlayMode_Auto;
	m_BMSLNMod = BMSLNMod_Off;
	m_iBMSFLNGap = 6;
	m_iBMSSLNLength = 12;
	m_sBMSLanes = "1234567";
	m_bBMSArrange2P = false;
	m_BMSArrange2P = BMSArrange_Off;
	m_sBMSLanes2P = "1234567";
	m_bBMSFlip = false;
	m_bBMSSharedSeed = false;
	m_bBMSAutoShift = false;
	m_BMSMinGauge = BMSGauge_Easy;
	m_bBMSJudgeAuto = false;
	m_BatteryLives = 4;
	m_MinTNSToHideNotes = PREFSMAN->m_MinTNSToHideNotes.Get();
	m_bSetScrollSpeed = false;
	m_fMaxScrollBPM = 0;
	m_SpeedfMaxScrollBPM = 1.0f;
	m_fTimeSpacing = 0;
	m_SpeedfTimeSpacing = 1.0f;
	m_fScrollSpeed = 1.0f;
	m_SpeedfScrollSpeed = 1.0f;
	m_fScrollBPM = CMOD_DEFAULT;
	m_SpeedfScrollBPM = 1.0f;
	ZERO(m_fAccels);
	ONE(m_SpeedfAccels);
	ZERO(m_fEffects);
	ONE(m_SpeedfEffects);
	ZERO(m_fAppearances);
	ONE(m_SpeedfAppearances);
	ZERO(m_fScrolls);
	ONE(m_SpeedfScrolls);
	m_fDark = 0;
	m_SpeedfDark = 1.0f;
	m_fBlind = 0;
	m_SpeedfBlind = 1.0f;
	m_fCover = 0;
	m_SpeedfCover = 1.0f;
	m_fRandAttack = 0;
	m_SpeedfRandAttack = 1.0f;
	m_fNoAttack = 0;
	m_SpeedfNoAttack = 1.0f;
	m_fPlayerAutoPlay = 0;
	m_SpeedfPlayerAutoPlay = 1.0f;
	m_fPerspectiveTilt = 0;
	m_SpeedfPerspectiveTilt = 1.0f;
	m_fSkew = 0;
	m_SpeedfSkew = 1.0f;
	m_fPassmark = 0;
	m_SpeedfPassmark = 1.0f;
	m_fRandomSpeed = 0;
	m_SpeedfRandomSpeed = 1.0f;
	ZERO(m_bTurns);
	ZERO(m_bTransforms);
	m_bForceHoldReleases = false;
	m_bMuteOnError = false;
	m_bPractice = false;
	m_sNoteSkin = "";
}

void
PlayerOptions::Approach(const PlayerOptions& other, float fDeltaSeconds)
{
#define APPROACH(opt)                                                          \
	fapproach(m_##opt, other.m_##opt, fDeltaSeconds* other.m_Speed##opt);
#define DO_COPY(x) x = other.x;

	DO_COPY(m_LifeType);
	DO_COPY(m_DrainType);
	DO_COPY(m_BMSGauge);
	DO_COPY(m_BMSJudgeRank);
	DO_COPY(m_BMSArrange);
	DO_COPY(m_BMSPlayMode);
	DO_COPY(m_BMSLNMod);
	DO_COPY(m_iBMSFLNGap);
	DO_COPY(m_iBMSSLNLength);
	DO_COPY(m_sBMSLanes);
	DO_COPY(m_bBMSArrange2P);
	DO_COPY(m_BMSArrange2P);
	DO_COPY(m_sBMSLanes2P);
	DO_COPY(m_bBMSFlip);
	DO_COPY(m_bBMSSharedSeed);
	DO_COPY(m_bBMSAutoShift);
	DO_COPY(m_BMSMinGauge);
	DO_COPY(m_bBMSJudgeAuto);
	DO_COPY(m_BatteryLives);
	APPROACH(fTimeSpacing);
	APPROACH(fScrollSpeed);
	APPROACH(fMaxScrollBPM);
	fapproach(m_fScrollBPM,
			  other.m_fScrollBPM,
			  fDeltaSeconds * other.m_SpeedfScrollBPM * 150);
	for (auto i = 0; i < NUM_ACCELS; i++)
		APPROACH(fAccels[i]);
	for (auto i = 0; i < NUM_EFFECTS; i++)
		APPROACH(fEffects[i]);
	for (auto i = 0; i < NUM_APPEARANCES; i++)
		APPROACH(fAppearances[i]);
	for (auto i = 0; i < NUM_SCROLLS; i++)
		APPROACH(fScrolls[i]);
	APPROACH(fDark);
	APPROACH(fBlind);
	APPROACH(fCover);
	APPROACH(fRandAttack);
	APPROACH(fNoAttack);
	APPROACH(fPlayerAutoPlay);
	APPROACH(fPerspectiveTilt);
	APPROACH(fSkew);
	APPROACH(fPassmark);
	APPROACH(fRandomSpeed);

	DO_COPY(m_bSetScrollSpeed);
	for (auto i = 0; i < NUM_TURNS; i++)
		DO_COPY(m_bTurns[i]);
	for (auto i = 0; i < NUM_TRANSFORMS; i++)
		DO_COPY(m_bTransforms[i]);
	DO_COPY(m_bMuteOnError);
	DO_COPY(m_bForceHoldReleases);
	DO_COPY(m_FailType);
	DO_COPY(m_MinTNSToHideNotes);
	DO_COPY(m_sNoteSkin);
#undef APPROACH
#undef DO_COPY
}

static void
AddPart(std::vector<std::string>& AddTo, float level, std::string name)
{
	if (level == 0)
		return;

	const auto LevelStr =
	  (level == 1) ? std::string("") : ssprintf("%ld%% ", lround(level * 100));

	AddTo.push_back(LevelStr + name);
}

std::string
PlayerOptions::GetString(bool bForceNoteSkin) const
{
	std::vector<std::string> v;
	GetMods(v, bForceNoteSkin);
	return join(", ", v);
}

// mod names of one side's lane arrangement, prefix "" (1P / whole chart)
// or "P2" (DP / 10K 2P side)
static void
AddBMSArrangeMods(std::vector<std::string>& AddTo,
				  BMSArrange arrange,
				  const std::string& lanes,
				  const std::string& prefix)
{
	switch (arrange) {
		case BMSArrange_Mirror:
			AddTo.push_back(prefix + "BMSMirror");
			break;
		case BMSArrange_Random:
			AddTo.push_back(prefix + "BMSRandom");
			break;
		case BMSArrange_RRandom:
			AddTo.push_back(prefix + "BMSRRandom");
			break;
		case BMSArrange_CRandom:
			AddTo.push_back(prefix + "BMSCRandom");
			// the white/blue pattern the lanes keep
			AddTo.push_back(prefix + "Colors" + lanes);
			break;
		case BMSArrange_SRandom:
			AddTo.push_back(prefix + "BMSSRandom");
			break;
		case BMSArrange_HRandom:
			AddTo.push_back(prefix + "BMSHRandom");
			break;
		case BMSArrange_Custom:
			AddTo.push_back(prefix + "Lanes" + lanes);
			break;
		case BMSArrange_Off:
		default:
			break;
	}
}

void
PlayerOptions::GetMods(std::vector<std::string>& AddTo, bool bForceNoteSkin) const
{
	// std::string sReturn;

	switch (m_LifeType) {
		case LifeType_Bar:
			switch (m_DrainType) {
				case DrainType_NoRecover:
					AddTo.push_back("NoRecover");
					break;
				case DrainType_SuddenDeath:
					AddTo.push_back("SuddenDeath");
					break;
				case DrainType_Normal:
				default:
					break;
			}
			break;
		case LifeType_Battery:
			AddTo.push_back(ssprintf("%dLives", m_BatteryLives));
			break;
		case LifeType_Time:
			AddTo.push_back("LifeTime");
			break;
		default:
			FAIL_M(ssprintf("Invalid LifeType: %i", m_LifeType));
	}

	if (!m_fTimeSpacing) {
		if (m_fMaxScrollBPM) {
			const auto s = ssprintf("m%.0f", m_fMaxScrollBPM);
			AddTo.push_back(s);
		} else if (m_bSetScrollSpeed || m_fScrollSpeed != 1) {
			/* -> 1.00 */
			auto s = ssprintf("%2.2f", m_fScrollSpeed);
			if (s[s.size() - 1] == '0') {
				/* -> 1.0 */
				s.erase(s.size() - 1); // delete last char
				if (s[s.size() - 1] == '0') {
					/* -> 1 */
					s.erase(s.size() - 2); // delete last 2 chars
				}
			}
			AddTo.push_back(s + "x");
		}
	} else {
		const auto s = ssprintf("C%.0f", m_fScrollBPM);
		AddTo.push_back(s);
	}

	AddPart(AddTo, m_fAccels[ACCEL_BOOST], "Boost");
	AddPart(AddTo, m_fAccels[ACCEL_BRAKE], "Brake");
	AddPart(AddTo, m_fAccels[ACCEL_WAVE], "Wave");
	AddPart(AddTo, m_fAccels[ACCEL_EXPAND], "Expand");
	AddPart(AddTo, m_fAccels[ACCEL_BOOMERANG], "Boomerang");

	AddPart(AddTo, m_fEffects[EFFECT_DRUNK], "Drunk");
	AddPart(AddTo, m_fEffects[EFFECT_DIZZY], "Dizzy");
	AddPart(AddTo, m_fEffects[EFFECT_CONFUSION], "Confusion");
	AddPart(AddTo, m_fEffects[EFFECT_MINI], "Mini");
	AddPart(AddTo, m_fEffects[EFFECT_TINY], "Tiny");
	AddPart(AddTo, m_fEffects[EFFECT_FLIP], "Flip");
	AddPart(AddTo, m_fEffects[EFFECT_INVERT], "Invert");
	AddPart(AddTo, m_fEffects[EFFECT_TORNADO], "Tornado");
	AddPart(AddTo, m_fEffects[EFFECT_TIPSY], "Tipsy");
	AddPart(AddTo, m_fEffects[EFFECT_BUMPY], "Bumpy");
	AddPart(AddTo, m_fEffects[EFFECT_BEAT], "Beat");
	AddPart(AddTo, m_fEffects[EFFECT_XMODE], "XMode");
	AddPart(AddTo, m_fEffects[EFFECT_TWIRL], "Twirl");
	AddPart(AddTo, m_fEffects[EFFECT_ROLL], "Roll");

	AddPart(AddTo, m_fAppearances[APPEARANCE_HIDDEN], "Hidden");
	AddPart(AddTo, m_fAppearances[APPEARANCE_HIDDEN_OFFSET], "HiddenOffset");
	AddPart(AddTo, m_fAppearances[APPEARANCE_SUDDEN], "Sudden");
	AddPart(AddTo, m_fAppearances[APPEARANCE_SUDDEN_OFFSET], "SuddenOffset");
	AddPart(AddTo, m_fAppearances[APPEARANCE_STEALTH], "Stealth");
	AddPart(AddTo, m_fAppearances[APPEARANCE_BLINK], "Blink");
	AddPart(AddTo, m_fAppearances[APPEARANCE_RANDOMVANISH], "RandomVanish");

	AddPart(AddTo, m_fScrolls[SCROLL_REVERSE], "Reverse");
	AddPart(AddTo, m_fScrolls[SCROLL_SPLIT], "Split");
	AddPart(AddTo, m_fScrolls[SCROLL_ALTERNATE], "Alternate");
	AddPart(AddTo, m_fScrolls[SCROLL_CROSS], "Cross");
	AddPart(AddTo, m_fScrolls[SCROLL_CENTERED], "Centered");

	AddPart(AddTo, m_fDark, "Dark");

	AddPart(AddTo, m_fBlind, "Blind");
	AddPart(AddTo, m_fCover, "Cover");

	AddPart(AddTo, m_fRandAttack, "RandomAttacks");
	AddPart(AddTo, m_fNoAttack, "NoAttacks");
	AddPart(AddTo, m_fPlayerAutoPlay, "PlayerAutoPlay");
	AddPart(AddTo, m_bForceHoldReleases, "HoldReleases");

	AddPart(AddTo, m_fPassmark, "Passmark");

	AddPart(AddTo, m_fRandomSpeed, "RandomSpeed");

	if (m_bTurns[TURN_MIRROR])
		AddTo.push_back("Mirror");
	if (m_bTurns[TURN_BACKWARDS])
		AddTo.push_back("Backwards");
	if (m_bTurns[TURN_LEFT])
		AddTo.push_back("Left");
	if (m_bTurns[TURN_RIGHT])
		AddTo.push_back("Right");
	if (m_bTurns[TURN_SHUFFLE])
		AddTo.push_back("Shuffle");
	if (m_bTurns[TURN_SOFT_SHUFFLE])
		AddTo.push_back("SoftShuffle");
	if (m_bTurns[TURN_SUPER_SHUFFLE])
		AddTo.push_back("SuperShuffle");
	if (m_bTurns[TURN_HRAN_SHUFFLE])
		AddTo.push_back("HRanShuffle");

	if (m_bTransforms[TRANSFORM_NOHOLDS])
		AddTo.push_back("NoHolds");
	if (m_bTransforms[TRANSFORM_NOROLLS])
		AddTo.push_back("NoRolls");
	if (m_bTransforms[TRANSFORM_NOMINES])
		AddTo.push_back("NoMines");
	if (m_bTransforms[TRANSFORM_LITTLE])
		AddTo.push_back("Little");
	if (m_bTransforms[TRANSFORM_WIDE])
		AddTo.push_back("Wide");
	if (m_bTransforms[TRANSFORM_BIG])
		AddTo.push_back("Big");
	if (m_bTransforms[TRANSFORM_QUICK])
		AddTo.push_back("Quick");
	if (m_bTransforms[TRANSFORM_BMRIZE])
		AddTo.push_back("BMRize");
	if (m_bTransforms[TRANSFORM_SKIPPY])
		AddTo.push_back("Skippy");
	if (m_bTransforms[TRANSFORM_MINES])
		AddTo.push_back("Mines");
	if (m_bTransforms[TRANSFORM_ATTACKMINES])
		AddTo.push_back("AttackMines");
	if (m_bTransforms[TRANSFORM_ECHO])
		AddTo.push_back("Echo");
	if (m_bTransforms[TRANSFORM_STOMP])
		AddTo.push_back("Stomp");
	if (m_bTransforms[TRANSFORM_JACKJS])
		AddTo.push_back("JackJS");
	if (m_bTransforms[TRANSFORM_ANCHORJS])
		AddTo.push_back("AnchorJS");
	if (m_bTransforms[TRANSFORM_ICYWORLD])
		AddTo.push_back("IcyWorld");
	if (m_bTransforms[TRANSFORM_PLANTED])
		AddTo.push_back("Planted");
	if (m_bTransforms[TRANSFORM_FLOORED])
		AddTo.push_back("Floored");
	if (m_bTransforms[TRANSFORM_TWISTER])
		AddTo.push_back("Twister");
	if (m_bTransforms[TRANSFORM_HOLDROLLS])
		AddTo.push_back("HoldsToRolls");
	if (m_bTransforms[TRANSFORM_NOJUMPS])
		AddTo.push_back("NoJumps");
	if (m_bTransforms[TRANSFORM_NOHANDS])
		AddTo.push_back("NoHands");
	if (m_bTransforms[TRANSFORM_NOLIFTS])
		AddTo.push_back("NoLifts");
	if (m_bTransforms[TRANSFORM_NOFAKES])
		AddTo.push_back("NoFakes");
	if (m_bTransforms[TRANSFORM_NOQUADS])
		AddTo.push_back("NoQuads");
	if (m_bTransforms[TRANSFORM_NOSTRETCH])
		AddTo.push_back("NoStretch");
	if (m_bMuteOnError)
		AddTo.push_back("MuteOnError");
	if (m_bPractice)
		AddTo.push_back("PracticeMode");

	switch (m_BMSGauge) {
		case BMSGauge_Easy:
			AddTo.push_back("EasyGauge");
			break;
		case BMSGauge_Hard:
			AddTo.push_back("HardGauge");
			break;
		case BMSGauge_ExHard:
			AddTo.push_back("ExHardGauge");
			break;
		case BMSGauge_Death:
			AddTo.push_back("DeathGauge");
			break;
		case BMSGauge_Normal:
		default:
			break;
	}

	if (m_bBMSAutoShift)
		AddTo.push_back("GAS");
	// the lowest gauge auto shift may drop to (Easy writes nothing)
	switch (m_BMSMinGauge) {
		case BMSGauge_Normal:
			AddTo.push_back("GASMinGroove");
			break;
		case BMSGauge_Hard:
			AddTo.push_back("GASMinHard");
			break;
		case BMSGauge_ExHard:
			AddTo.push_back("GASMinExHard");
			break;
		default:
			break;
	}

	switch (m_BMSJudgeRank) {
		case BMSJudgeRank_Normal:
			AddTo.push_back("NormalJudge");
			break;
		case BMSJudgeRank_Hard:
			AddTo.push_back("HardJudge");
			break;
		case BMSJudgeRank_VeryHard:
			AddTo.push_back("VeryHardJudge");
			break;
		case BMSJudgeRank_Easy:
		default:
			break;
	}
	// after the rank: parsing "AutoJudge" back must come last
	if (m_bBMSJudgeAuto)
		AddTo.push_back("AutoJudge");

	AddBMSArrangeMods(AddTo, m_BMSArrange, m_sBMSLanes, "");
	// DP / 10K 2P side: the same names with a P2 prefix ("P2BMSOff" when the
	// 2P side is played as is while the 1P side is arranged)
	if (m_bBMSArrange2P) {
		if (m_BMSArrange2P == BMSArrange_Off)
			AddTo.push_back("P2BMSOff");
		else
			AddBMSArrangeMods(AddTo, m_BMSArrange2P, m_sBMSLanes2P, "P2");
	}
	if (m_bBMSFlip)
		AddTo.push_back("BMSFlip");
	// S-RANDOM / H-RANDOM with a seed for each side of DP / 10K. Scores from
	// before this have no "SplitSeed" and rebuild both sides on one seed.
	if (UsesTapShuffleBMSArrange() && !m_bBMSSharedSeed)
		AddTo.push_back("SplitSeed");

	switch (m_BMSPlayMode) {
		case BMSPlayMode_BMS:
			AddTo.push_back("BMSMode");
			break;
		case BMSPlayMode_O2Jam:
			AddTo.push_back("O2JamMode");
			break;
		case BMSPlayMode_Auto:
		default:
			break;
	}

	switch (m_BMSLNMod) {
		case BMSLNMod_FLN:
			AddTo.push_back("FLN" + std::to_string(m_iBMSFLNGap));
			break;
		case BMSLNMod_SLN:
			AddTo.push_back("SLN" + std::to_string(m_iBMSSLNLength));
			break;
		case BMSLNMod_Off:
		default:
			break;
	}

	switch (m_FailType) {
		case FailType_Immediate:
			break;
		case FailType_ImmediateContinue:
			AddTo.push_back("FailImmediateContinue");
			break;
		case FailType_Off:
			AddTo.push_back("FailOff");
			break;
		default:
			FAIL_M(ssprintf("Invalid FailType: %i", m_FailType));
	}

	if (m_fSkew == 0 && m_fPerspectiveTilt == 0) {
		AddTo.push_back("Overhead");
	} else if (m_fSkew == 0) {
		if (m_fPerspectiveTilt > 0)
			AddPart(AddTo, m_fPerspectiveTilt, "Distant");
		else
			AddPart(AddTo, -m_fPerspectiveTilt, "Hallway");
	} else if (fabsf(m_fSkew - m_fPerspectiveTilt) < 0.0001f) {
		AddPart(AddTo, m_fSkew, "Space");
	} else if (fabsf(m_fSkew + m_fPerspectiveTilt) < 0.0001f) {
		AddPart(AddTo, m_fSkew, "Incoming");
	} else {
		AddPart(AddTo, m_fSkew, "Skew");
		AddPart(AddTo, m_fPerspectiveTilt, "Tilt");
	}

	// Don't display a string if using the default NoteSkin unless we force it.
	if (bForceNoteSkin ||
		(!m_sNoteSkin.empty() &&
		 m_sNoteSkin != CommonMetrics::DEFAULT_NOTESKIN_NAME.GetValue())) {
		const auto s = m_sNoteSkin;
		Capitalize(s);
		AddTo.push_back(s);
	}
}

void
PlayerOptions::GetTurnMods(std::vector<std::string>& AddTo)
{
	if (m_bTurns[TURN_MIRROR])
		AddTo.push_back("Mirror");
	if (m_bTurns[TURN_BACKWARDS])
		AddTo.push_back("Backwards");
	if (m_bTurns[TURN_LEFT])
		AddTo.push_back("Left");
	if (m_bTurns[TURN_RIGHT])
		AddTo.push_back("Right");
	if (m_bTurns[TURN_SHUFFLE])
		AddTo.push_back("Shuffle");
	if (m_bTurns[TURN_SOFT_SHUFFLE])
		AddTo.push_back("SoftShuffle");
	if (m_bTurns[TURN_SUPER_SHUFFLE])
		AddTo.push_back("SuperShuffle");
	if (m_bTurns[TURN_HRAN_SHUFFLE])
		AddTo.push_back("HRanShuffle");
}

// At the moment this only supports turns.
// Do not use this for anything else.
// It will not work.
void
PlayerOptions::ResetModsToStringVector(std::vector<std::string> mods)
{
	std::string error;
	ResetToggleableMods();
	for (const auto& mod : mods) {
		FromOneModString(mod, error);
	}
}

// At the moment this only supports turns.
// Do not use this for anything else.
// It will not work.
void
PlayerOptions::ResetToggleableMods()
{
	ZERO(m_bTurns);
}

/* Options are added to the current settings; call Init() beforehand if
 * you don't want this. */
void
PlayerOptions::FromString(const std::string& sMultipleMods)
{
	const auto sTemp = sMultipleMods;
	std::vector<std::string> vs;
	split(sTemp, ",", vs, true);
	std::string sThrowAway;
	m_bBMSSharedSeed = false;
	auto splitSeed = false;
	for (auto& s : vs) {
		auto bit = make_lower(s);
		Trim(bit);
		// GetString(true) writes an empty noteskin as an empty part, which
		// FromOneModString can't take
		if (bit.empty())
			continue;
		if (bit == "splitseed") {
			splitSeed = true;
			continue;
		}
		if (!FromOneModString(s, sThrowAway)) {
			Locator::getLogger()->trace("Attempted to load a non-existing mod \'{}\' for the "
					   "Player. Ignoring.", s.c_str());
		}
	}
	// a score's S-RANDOM / H-RANDOM without it is from before each side of DP
	// and 10K had its own seed: keep the lanes it was played on
	if (forReplay && !splitSeed && UsesTapShuffleBMSArrange())
		m_bBMSSharedSeed = true;
}

// one side's arrangement mod (lower case, without a P2 prefix) into
// arrange/lanes; false when it isn't one
static auto
ParseBMSArrangeMod(const std::string& sBit,
				   bool on,
				   BMSArrange& arrange,
				   std::string& lanes) -> bool
{
	if (sBit == "bmsoff" || sBit == "bmsmirror" || sBit == "bmsrandom" ||
		sBit == "bmsrrandom" || sBit == "bmscrandom" || sBit == "bmssrandom" ||
		sBit == "bmshrandom") {
		if (!on || sBit == "bmsoff")
			arrange = BMSArrange_Off;
		else if (sBit == "bmsmirror")
			arrange = BMSArrange_Mirror;
		else if (sBit == "bmsrandom")
			arrange = BMSArrange_Random;
		else if (sBit == "bmsrrandom")
			arrange = BMSArrange_RRandom;
		else if (sBit == "bmscrandom")
			arrange = BMSArrange_CRandom;
		else if (sBit == "bmssrandom")
			arrange = BMSArrange_SRandom;
		else
			arrange = BMSArrange_HRandom;
		return true;
	}
	if (sBit.size() == 13 && sBit.compare(0, 6, "colors") == 0) {
		if (on) {
			lanes = sBit.substr(6);
			arrange = BMSArrange_CRandom;
		}
		return true;
	}
	if (sBit.size() > 5 && sBit.compare(0, 5, "lanes") == 0) {
		if (!on)
			arrange = BMSArrange_Off;
		else {
			lanes = sBit.substr(5);
			arrange = BMSArrange_Custom;
		}
		return true;
	}
	return false;
}

bool
PlayerOptions::FromOneModString(const std::string& sOneMod,
								std::string& sErrorOut)
{
	ASSERT_M(NOTESKIN != NULL,
			 "The Noteskin Manager must be loaded in order to process mods.");

	auto sBit = make_lower(sOneMod);
	Trim(sBit);

	/* "drunk"
	 * "no drunk"
	 * "150% drunk"
	 * "*2 100% drunk": approach at 2x normal speed */

	float level = 1;
	float speed = 1;
	std::vector<std::string> asParts;
	split(sBit, " ", asParts, true);

	for (auto& s : asParts) {
		if (s == "no") {
			level = 0;
		} else if (isdigit(s[0]) || s[0] == '-') {
			/* If the last character is a *, they probably said "123*" when
			 * they meant "*123". */
			if (s.back() == '*') {
				// XXX: We know what they want, is there any reason not to
				// handle it? Yes. We should be strict in handling the format.
				// -Chris
				sErrorOut =
				  ssprintf("Invalid player options \"%s\"; did you mean '*%d'?",
						   s.c_str(),
						   StringToInt(s));
				return false;
			} else {
				level = StringToFloat(s) / 100.0f;
			}
		} else if (s[0] == '*') {
			sscanf(s.c_str(), "*%f", &speed);
			if (!std::isfinite(speed))
				speed = 1.0f;
		}
	}

	sBit = asParts.back();

#define SET_FLOAT(opt)                                                         \
	{                                                                          \
		m_##opt = level;                                                       \
		m_Speed##opt = speed;                                                  \
	}
	const auto on = (level > 0.5f);

	static Regex mult("^([0-9]+(\\.[0-9]+)?)x$");
	std::vector<std::string> matches;
	if (mult.Compare(sBit, matches)) {
		StringConversion::FromString(matches[0], level);
		SET_FLOAT(fScrollSpeed)
		SET_FLOAT(fTimeSpacing)
		m_fTimeSpacing = 0;
		m_fMaxScrollBPM = 0;
	} else if (sscanf(sBit.c_str(), "c%f", &level) == 1) {
		if (!std::isfinite(level) || level <= 0.0f)
			level = CMOD_DEFAULT;
		SET_FLOAT(fScrollBPM)
		SET_FLOAT(fTimeSpacing)
		m_fTimeSpacing = 1;
		m_fMaxScrollBPM = 0;
	}
	// oITG's m-mods
	else if (sscanf(sBit.c_str(), "m%f", &level) == 1) {
		// OpenITG doesn't have this block:
		/*
		if( !isfinite(level) || level <= 0.0f )
			level = CMOD_DEFAULT;
		*/
		SET_FLOAT(fMaxScrollBPM)
		m_fTimeSpacing = 0;
	}

	else if (sBit == "clearall" && (forReplay || !DLMAN->InGameplay())) {
		Init();
		m_sNoteSkin = NOTESKIN->GetDefaultNoteSkinName();
	} else if (sBit == "resetspeed") {
		/* level is set to the values from Init() because all speed related
		   fields are being reset to initial values, and they each have
		   different initial values.  -kyz */
		level = 0;
		SET_FLOAT(fMaxScrollBPM);
		SET_FLOAT(fTimeSpacing);
		level = 1.0f;
		SET_FLOAT(fScrollSpeed);
		level = CMOD_DEFAULT;
		SET_FLOAT(fScrollBPM)
	} else if (sBit == "life" || sBit == "lives" && (forReplay || !DLMAN->InGameplay())) {
		// level is a percentage for every other option, so multiply by 100.
		// -Kyz
		m_BatteryLives = static_cast<int>(level * 100.0f);
	} else if (sBit == "bar" && (forReplay || !DLMAN->InGameplay())) {
		m_LifeType = LifeType_Bar;
	} else if (sBit == "battery" && (forReplay || !DLMAN->InGameplay())) {
		m_LifeType = LifeType_Battery;
	} else if (sBit == "lifetime" && (forReplay || !DLMAN->InGameplay())) {
		m_LifeType = LifeType_Time;
	} else if (sBit == "norecover" ||
			   sBit == "power-drop" && (forReplay || !DLMAN->InGameplay())) {
		m_DrainType = DrainType_NoRecover;
	} else if (sBit == "suddendeath" || sBit == "death" && (forReplay || !DLMAN->InGameplay())) {
		m_DrainType = DrainType_SuddenDeath;
	} else if (sBit == "normal-drain" && (forReplay || !DLMAN->InGameplay())) {
		m_DrainType = DrainType_Normal;
	} else if ((sBit == "easygauge" || sBit == "normalgauge" ||
				sBit == "groovegauge" || sBit == "hardgauge" ||
				sBit == "exhardgauge" || sBit == "deathgauge") &&
			   (forReplay || !DLMAN->InGameplay())) {
		if (sBit == "easygauge")
			m_BMSGauge = BMSGauge_Easy;
		else if (sBit == "hardgauge")
			m_BMSGauge = BMSGauge_Hard;
		else if (sBit == "exhardgauge")
			m_BMSGauge = BMSGauge_ExHard;
		else if (sBit == "deathgauge")
			m_BMSGauge = BMSGauge_Death;
		else
			m_BMSGauge = BMSGauge_Normal;
	} else if ((sBit == "easyjudge" || sBit == "normaljudge" ||
				sBit == "hardjudge" || sBit == "veryhardjudge") &&
			   (forReplay || !DLMAN->InGameplay())) {
		// picking a rank by hand leaves AUTO
		m_bBMSJudgeAuto = false;
		if (sBit == "normaljudge")
			m_BMSJudgeRank = BMSJudgeRank_Normal;
		else if (sBit == "hardjudge")
			m_BMSJudgeRank = BMSJudgeRank_Hard;
		else if (sBit == "veryhardjudge")
			m_BMSJudgeRank = BMSJudgeRank_VeryHard;
		else
			m_BMSJudgeRank = BMSJudgeRank_Easy;
	} else if (sBit == "bmsflip" && (forReplay || !DLMAN->InGameplay())) {
		m_bBMSFlip = on;
	} else if (sBit.size() > 2 && sBit.compare(0, 2, "p2") == 0 &&
			   (forReplay || !DLMAN->InGameplay()) &&
			   ParseBMSArrangeMod(sBit.substr(2),
								  on,
								  m_BMSArrange2P,
								  m_sBMSLanes2P)) {
		// the 2P side's own arrangement: "no P2BMSRandom" gives the 2P
		// side back to the 1P option
		m_bBMSArrange2P = on;
		if (!on)
			m_BMSArrange2P = BMSArrange_Off;
	} else if ((sBit == "bmsoff" || sBit == "bmsmirror" ||
				sBit == "bmsrandom" || sBit == "bmsrrandom" ||
				sBit == "bmscrandom" ||
				sBit == "bmssrandom" || sBit == "bmshrandom") &&
			   (forReplay || !DLMAN->InGameplay())) {
		if (!on || sBit == "bmsoff")
			m_BMSArrange = BMSArrange_Off;
		else if (sBit == "bmsmirror")
			m_BMSArrange = BMSArrange_Mirror;
		else if (sBit == "bmsrandom")
			m_BMSArrange = BMSArrange_Random;
		else if (sBit == "bmsrrandom")
			m_BMSArrange = BMSArrange_RRandom;
		else if (sBit == "bmscrandom")
			m_BMSArrange = BMSArrange_CRandom;
		else if (sBit == "bmssrandom")
			m_BMSArrange = BMSArrange_SRandom;
		else
			m_BMSArrange = BMSArrange_HRandom;
	} else if ((sBit == "automode" || sBit == "bmsmode" ||
				sBit == "o2jammode") &&
			   (forReplay || !DLMAN->InGameplay())) {
		if (!on || sBit == "automode")
			m_BMSPlayMode = BMSPlayMode_Auto;
		else if (sBit == "bmsmode")
			m_BMSPlayMode = BMSPlayMode_BMS;
		else
			m_BMSPlayMode = BMSPlayMode_O2Jam;
	} else if ((sBit == "nolnmod" ||
				((sBit.compare(0, 3, "fln") == 0 ||
				  sBit.compare(0, 3, "sln") == 0) &&
				 sBit.find_first_not_of("0123456789", 3) ==
				   std::string::npos)) &&
			   (forReplay || !DLMAN->InGameplay())) {
		// "FLN6": FLN with a gap of 6 rows, "SLN12": SLN 12 rows long
		const auto rows =
		  sBit.size() > 3 ? std::clamp(StringToInt(sBit.substr(3)), 1, 192) : 0;
		if (!on || sBit == "nolnmod") {
			m_BMSLNMod = BMSLNMod_Off;
		} else if (sBit[0] == 'f') {
			m_BMSLNMod = BMSLNMod_FLN;
			if (rows > 0)
				m_iBMSFLNGap = rows;
		} else {
			m_BMSLNMod = BMSLNMod_SLN;
			if (rows > 0)
				m_iBMSSLNLength = rows;
		}
	} else if (sBit == "autojudge" && (forReplay || !DLMAN->InGameplay())) {
		m_bBMSJudgeAuto = on;
	} else if (sBit == "gas" && (forReplay || !DLMAN->InGameplay())) {
		m_bBMSAutoShift = on;
	} else if ((sBit == "gasmineasy" || sBit == "gasmingroove" ||
				sBit == "gasminhard" || sBit == "gasminexhard") &&
			   (forReplay || !DLMAN->InGameplay())) {
		if (!on || sBit == "gasmineasy")
			m_BMSMinGauge = BMSGauge_Easy;
		else if (sBit == "gasmingroove")
			m_BMSMinGauge = BMSGauge_Normal;
		else if (sBit == "gasminhard")
			m_BMSMinGauge = BMSGauge_Hard;
		else
			m_BMSMinGauge = BMSGauge_ExHard;
	} else if (sBit.size() == 13 && sBit.compare(0, 6, "colors") == 0 &&
			   (forReplay || !DLMAN->InGameplay())) {
		// pattern of a color random
		if (on) {
			m_sBMSLanes = sBit.substr(6);
			m_BMSArrange = BMSArrange_CRandom;
		}
	} else if (sBit.size() > 5 && sBit.compare(0, 5, "lanes") == 0 &&
			   (forReplay || !DLMAN->InGameplay())) {
		if (!on) {
			m_BMSArrange = BMSArrange_Off;
		} else {
			m_sBMSLanes = sBit.substr(5);
			m_BMSArrange = BMSArrange_Custom;
		}
	} else if (sBit == "boost")
		SET_FLOAT(fAccels[ACCEL_BOOST])
	else if (sBit == "brake" || sBit == "land")
		SET_FLOAT(fAccels[ACCEL_BRAKE])
	else if (sBit == "wave")
		SET_FLOAT(fAccels[ACCEL_WAVE])
	else if (sBit == "expand" || sBit == "dwiwave")
		SET_FLOAT(fAccels[ACCEL_EXPAND])
	else if (sBit == "boomerang")
		SET_FLOAT(fAccels[ACCEL_BOOMERANG])
	else if (sBit == "drunk")
		SET_FLOAT(fEffects[EFFECT_DRUNK])
	else if (sBit == "dizzy")
		SET_FLOAT(fEffects[EFFECT_DIZZY])
	else if (sBit == "confusion")
		SET_FLOAT(fEffects[EFFECT_CONFUSION])
	else if (sBit == "mini")
		SET_FLOAT(fEffects[EFFECT_MINI])
	else if (sBit == "tiny")
		SET_FLOAT(fEffects[EFFECT_TINY])
	else if (sBit == "flip")
		SET_FLOAT(fEffects[EFFECT_FLIP])
	else if (sBit == "invert" && (forReplay || !DLMAN->InGameplay()))
		SET_FLOAT(fEffects[EFFECT_INVERT])
	else if (sBit == "tornado")
		SET_FLOAT(fEffects[EFFECT_TORNADO])
	else if (sBit == "tipsy")
		SET_FLOAT(fEffects[EFFECT_TIPSY])
	else if (sBit == "bumpy")
		SET_FLOAT(fEffects[EFFECT_BUMPY])
	else if (sBit == "beat")
		SET_FLOAT(fEffects[EFFECT_BEAT])
	else if (sBit == "xmode")
		SET_FLOAT(fEffects[EFFECT_XMODE])
	else if (sBit == "twirl")
		SET_FLOAT(fEffects[EFFECT_TWIRL])
	else if (sBit == "roll")
		SET_FLOAT(fEffects[EFFECT_ROLL])
	else if (sBit == "hidden")
		SET_FLOAT(fAppearances[APPEARANCE_HIDDEN])
	else if (sBit == "hiddenoffset")
		SET_FLOAT(fAppearances[APPEARANCE_HIDDEN_OFFSET])
	else if (sBit == "sudden")
		SET_FLOAT(fAppearances[APPEARANCE_SUDDEN])
	else if (sBit == "suddenoffset")
		SET_FLOAT(fAppearances[APPEARANCE_SUDDEN_OFFSET])
	else if (sBit == "stealth")
		SET_FLOAT(fAppearances[APPEARANCE_STEALTH])
	else if (sBit == "blink")
		SET_FLOAT(fAppearances[APPEARANCE_BLINK])
	else if (sBit == "randomvanish")
		SET_FLOAT(fAppearances[APPEARANCE_RANDOMVANISH])
	else if (sBit == "turn" && !on)
		ZERO(m_bTurns); /* "no turn" */
	else if (sBit == "mirror" && (forReplay || !DLMAN->InGameplay()))
		m_bTurns[TURN_MIRROR] = on;
	else if (sBit == "backwards" && (forReplay || !DLMAN->InGameplay()))
		m_bTurns[TURN_BACKWARDS] = on;
	else if (sBit == "left" && (forReplay || !DLMAN->InGameplay()))
		m_bTurns[TURN_LEFT] = on;
	else if (sBit == "right" && (forReplay || !DLMAN->InGameplay()))
		m_bTurns[TURN_RIGHT] = on;
	else if (sBit == "shuffle" && (forReplay || !DLMAN->InGameplay()))
		m_bTurns[TURN_SHUFFLE] = on;
	else if (sBit == "softshuffle" && (forReplay || !DLMAN->InGameplay()))
		m_bTurns[TURN_SOFT_SHUFFLE] = on;
	else if (sBit == "supershuffle" && (forReplay || !DLMAN->InGameplay()))
		m_bTurns[TURN_SUPER_SHUFFLE] = on;
	else if (sBit == "hranshuffle" && (forReplay || !DLMAN->InGameplay()))
		m_bTurns[TURN_HRAN_SHUFFLE] = on;
	else if (sBit == "little" && (forReplay || !DLMAN->InGameplay()))
		m_bTransforms[TRANSFORM_LITTLE] = on;
	else if (sBit == "wide" && (forReplay || !DLMAN->InGameplay()))
		m_bTransforms[TRANSFORM_WIDE] = on;
	else if (sBit == "big" && (forReplay || !DLMAN->InGameplay()))
		m_bTransforms[TRANSFORM_BIG] = on;
	else if (sBit == "quick" && (forReplay || !DLMAN->InGameplay()))
		m_bTransforms[TRANSFORM_QUICK] = on;
	else if (sBit == "bmrize" && (forReplay || !DLMAN->InGameplay()))
		m_bTransforms[TRANSFORM_BMRIZE] = on;
	else if (sBit == "skippy" && (forReplay || !DLMAN->InGameplay()))
		m_bTransforms[TRANSFORM_SKIPPY] = on;
	else if (sBit == "mines" && (forReplay || !DLMAN->InGameplay()))
		m_bTransforms[TRANSFORM_MINES] = on;
	else if (sBit == "attackmines" && (forReplay || !DLMAN->InGameplay()))
		m_bTransforms[TRANSFORM_ATTACKMINES] = on;
	else if (sBit == "echo" && (forReplay || !DLMAN->InGameplay()))
		m_bTransforms[TRANSFORM_ECHO] = on;
	else if (sBit == "stomp" && (forReplay || !DLMAN->InGameplay()))
		m_bTransforms[TRANSFORM_STOMP] = on;
	else if (sBit == "jackjs" && (forReplay || !DLMAN->InGameplay()))
		m_bTransforms[TRANSFORM_JACKJS] = on;
	else if (sBit == "anchorjs" && (forReplay || !DLMAN->InGameplay()))
		m_bTransforms[TRANSFORM_ANCHORJS] = on;
	else if (sBit == "icyworld" && (forReplay || !DLMAN->InGameplay()))
		m_bTransforms[TRANSFORM_ICYWORLD] = on;
	else if (sBit == "planted" && (forReplay || !DLMAN->InGameplay()))
		m_bTransforms[TRANSFORM_PLANTED] = on;
	else if (sBit == "floored" && (forReplay || !DLMAN->InGameplay()))
		m_bTransforms[TRANSFORM_FLOORED] = on;
	else if (sBit == "twister" && (forReplay || !DLMAN->InGameplay()))
		m_bTransforms[TRANSFORM_TWISTER] = on;
	else if (sBit == "holdrolls" && (forReplay || !DLMAN->InGameplay()))
		m_bTransforms[TRANSFORM_HOLDROLLS] = on;
	else if (sBit == "nojumps" && (forReplay || !DLMAN->InGameplay()))
		m_bTransforms[TRANSFORM_NOJUMPS] = on;
	else if (sBit == "nohands" && (forReplay || !DLMAN->InGameplay()))
		m_bTransforms[TRANSFORM_NOHANDS] = on;
	else if (sBit == "noquads" && (forReplay || !DLMAN->InGameplay()))
		m_bTransforms[TRANSFORM_NOQUADS] = on;
	else if (sBit == "reverse")
		SET_FLOAT(fScrolls[SCROLL_REVERSE])
	else if (sBit == "split")
		SET_FLOAT(fScrolls[SCROLL_SPLIT])
	else if (sBit == "alternate")
		SET_FLOAT(fScrolls[SCROLL_ALTERNATE])
	else if (sBit == "cross")
		SET_FLOAT(fScrolls[SCROLL_CROSS])
	else if (sBit == "centered")
		SET_FLOAT(fScrolls[SCROLL_CENTERED])
	else if (sBit == "noholds" && (forReplay || !DLMAN->InGameplay()))
		m_bTransforms[TRANSFORM_NOHOLDS] = on;
	else if (sBit == "norolls" && (forReplay || !DLMAN->InGameplay()))
		m_bTransforms[TRANSFORM_NOROLLS] = on;
	else if (sBit == "nomines" && (forReplay || !DLMAN->InGameplay()))
		m_bTransforms[TRANSFORM_NOMINES] = on;
	else if (sBit == "nostretch" && (forReplay || !DLMAN->InGameplay()))
		m_bTransforms[TRANSFORM_NOSTRETCH] = on;
	else if (sBit == "nolifts" && (forReplay || !DLMAN->InGameplay()))
		m_bTransforms[TRANSFORM_NOLIFTS] = on;
	else if (sBit == "nofakes" && (forReplay || !DLMAN->InGameplay()))
		m_bTransforms[TRANSFORM_NOFAKES] = on;
	else if (sBit == "dark")
		SET_FLOAT(fDark)
	else if (sBit == "blind")
		SET_FLOAT(fBlind)
	else if (sBit == "cover")
		SET_FLOAT(fCover)
	else if (sBit == "randomattacks")
		SET_FLOAT(fRandAttack)
	else if (sBit == "noattacks")
		SET_FLOAT(fNoAttack)
	else if (sBit == "playerautoplay")
		SET_FLOAT(fPlayerAutoPlay)
	else if (sBit == "holdreleases")
		m_bForceHoldReleases = on;
	else if (sBit == "passmark" && (forReplay || !DLMAN->InGameplay()))
		SET_FLOAT(fPassmark)
	else if (sBit == "overhead") {
		m_fSkew = 0;
		m_fPerspectiveTilt = 0;
		m_SpeedfSkew = m_SpeedfPerspectiveTilt = speed;
	} else if (sBit == "incoming") {
		m_fSkew = level;
		m_fPerspectiveTilt = -level;
		m_SpeedfSkew = m_SpeedfPerspectiveTilt = speed;
	} else if (sBit == "space") {
		m_fSkew = level;
		m_fPerspectiveTilt = +level;
		m_SpeedfSkew = m_SpeedfPerspectiveTilt = speed;
	} else if (sBit == "hallway") {
		m_fSkew = 0;
		m_fPerspectiveTilt = -level;
		m_SpeedfSkew = m_SpeedfPerspectiveTilt = speed;
	} else if (sBit == "distant") {
		m_fSkew = 0;
		m_fPerspectiveTilt = +level;
		m_SpeedfSkew = m_SpeedfPerspectiveTilt = speed;
	} else if (NOTESKIN && NOTESKIN->DoesNoteSkinExist(sBit)) {
		m_sNoteSkin = sBit;
	} else if (sBit == "skew")
		SET_FLOAT(fSkew)
	else if (sBit == "tilt")
		SET_FLOAT(fPerspectiveTilt)
	else if (sBit == "noteskin" && !on) /* "no noteskin" */
	{
		m_sNoteSkin = CommonMetrics::DEFAULT_NOTESKIN_NAME;
	} else if (sBit == "randomspeed")
		SET_FLOAT(fRandomSpeed)
	else if (sBit == "failarcade" || sBit == "failimmediate")
		m_FailType = FailType_Immediate;
	else if ((sBit == "failendofsong" || sBit == "failimmediatecontinue" ||
			 sBit == "failatend") && (forReplay || !DLMAN->InGameplay()))
		m_FailType = FailType_ImmediateContinue;
	else if (sBit == "failoff" && (forReplay || !DLMAN->InGameplay()))
		m_FailType = FailType_Off;
	else if (sBit == "faildefault") {
		PlayerOptions po;
		GAMESTATE->GetDefaultPlayerOptions(po);
		m_FailType = po.m_FailType;
	} else if (sBit == "muteonerror")
		m_bMuteOnError = on;
	else if (sBit == "random")
		ChooseRandomModifiers();
	else if (sBit == "practicemode" && (forReplay || !DLMAN->InGameplay()))
		m_bPractice = on;
	// deprecated mods/left in for compatibility
	else if (sBit == "converge")
		SET_FLOAT(fScrolls[SCROLL_CENTERED])
	// end of the list
	else {
		return false;
	}

	return true;
}

void
NextFloat(float fValues[], int size)
{
	auto index = -1;
	for (auto i = 0; i < size; i++) {
		if (fValues[i] == 1) {
			index = i;
			break;
		}
	}

	for (auto i = 0; i < size; i++)
		fValues[i] = 0;

	if (index ==
		size - 1) // if true, then the last float in the list was selected
		;		  // leave all off
	else
		fValues[index + 1] = 1;
}

void
NextBool(bool bValues[], int size)
{
	auto index = -1;
	for (auto i = 0; i < size; i++) {
		if (bValues[i]) {
			index = i;
			break;
		}
	}

	for (auto i = 0; i < size; i++)
		bValues[i] = false;

	if (index ==
		size - 1) // if true, then the last float in the list was selected
		;		  // leave all off
	else
		bValues[index + 1] = 1;
}

void
PlayerOptions::NextAccel()
{
	NextFloat(m_fAccels, NUM_ACCELS);
}

void
PlayerOptions::NextEffect()
{
	NextFloat(m_fEffects, NUM_EFFECTS);
}

void
PlayerOptions::NextAppearance()
{
	NextFloat(m_fAppearances, NUM_APPEARANCES);
}

void
PlayerOptions::NextTurn()
{
	NextBool(m_bTurns, NUM_TURNS);
}

void
PlayerOptions::NextTransform()
{
	NextBool(m_bTransforms, NUM_TRANSFORMS);
}

void
PlayerOptions::NextScroll()
{
	NextFloat(m_fScrolls, NUM_SCROLLS);
}

void
PlayerOptions::NextPerspective()
{
	switch ((int)m_fPerspectiveTilt) {
		case -1:
			m_fPerspectiveTilt = 0;
			break;
		case 0:
			m_fPerspectiveTilt = +1;
			break;
		case +1:
		default:
			m_fPerspectiveTilt = -1;
			break;
	}
}

void
PlayerOptions::ChooseRandomModifiers()
{
	if (RandomFloat(0, 1) < RANDOM_SPEED_CHANCE)
		m_fScrollSpeed = 1.5f;
	if (RandomFloat(0, 1) < RANDOM_REVERSE_CHANCE)
		m_fScrolls[SCROLL_REVERSE] = 1;
	if (RandomFloat(0, 1) < RANDOM_DARK_CHANCE)
		m_fDark = 1;
	float f;
	f = RandomFloat(0, 1);
	if (f < RANDOM_ACCEL_CHANCE)
		m_fAccels[RandomInt(NUM_ACCELS)] = 1;
	else if (f < RANDOM_EFFECT_CHANCE)
		m_fEffects[RandomInt(NUM_EFFECTS)] = 1;
	f = RandomFloat(0, 1);
	if (f < RANDOM_HIDDEN_CHANCE)
		m_fAppearances[APPEARANCE_HIDDEN] = 1;
	else if (f < RANDOM_SUDDEN_CHANCE)
		m_fAppearances[APPEARANCE_SUDDEN] = 1;
}

PlayerOptions::Accel
PlayerOptions::GetFirstAccel()
{
	for (auto i = 0; i < NUM_ACCELS; i++)
		if (m_fAccels[i] == 1.f)
			return (Accel)i;
	return (Accel)-1;
}

PlayerOptions::Effect
PlayerOptions::GetFirstEffect()
{
	for (auto i = 0; i < NUM_EFFECTS; i++)
		if (m_fEffects[i] == 1.f)
			return (Effect)i;
	return (Effect)-1;
}

PlayerOptions::Appearance
PlayerOptions::GetFirstAppearance()
{
	for (auto i = 0; i < NUM_APPEARANCES; i++)
		if (m_fAppearances[i] == 1.f)
			return (Appearance)i;
	return (Appearance)-1;
}

PlayerOptions::Scroll
PlayerOptions::GetFirstScroll()
{
	for (auto i = 0; i < NUM_SCROLLS; i++)
		if (m_fScrolls[i] == 1.f)
			return (Scroll)i;
	return (Scroll)-1;
}

void
PlayerOptions::SetOneAccel(Accel a)
{
	ZERO(m_fAccels);
	m_fAccels[a] = 1;
}

void
PlayerOptions::SetOneEffect(Effect e)
{
	ZERO(m_fEffects);
	m_fEffects[e] = 1;
}

void
PlayerOptions::SetOneAppearance(Appearance a)
{
	ZERO(m_fAppearances);
	m_fAppearances[a] = 1;
}

void
PlayerOptions::SetOneScroll(Scroll s)
{
	ZERO(m_fScrolls);
	m_fScrolls[s] = 1;
}

void
PlayerOptions::ToggleOneTurn(Turn t)
{
	const auto bWasOn = m_bTurns[t];
	ZERO(m_bTurns);
	m_bTurns[t] = !bWasOn;
}

float
PlayerOptions::GetReversePercentForColumn(int iCol) const
{
	float f = 0;
	ASSERT(m_pn == PLAYER_1);
	ASSERT(GAMESTATE->GetCurrentStyle(m_pn) != NULL);

	const auto iNumCols = GAMESTATE->GetNumCols(m_pn);

	f += m_fScrolls[SCROLL_REVERSE];

	if (iCol >= iNumCols / 2)
		f += m_fScrolls[SCROLL_SPLIT];

	if ((iCol % 2) == 1)
		f += m_fScrolls[SCROLL_ALTERNATE];

	const auto iFirstCrossCol = iNumCols / 4;
	const auto iLastCrossCol = iNumCols - 1 - iFirstCrossCol;
	if (iCol >= iFirstCrossCol && iCol <= iLastCrossCol)
		f += m_fScrolls[SCROLL_CROSS];

	if (f > 2)
		f = fmodf(f, 2);
	if (f > 1)
		f = SCALE(f, 1.f, 2.f, 1.f, 0.f);
	return f;
}

bool
PlayerOptions::operator==(const PlayerOptions& other) const
{
#define COMPARE(x)                                                             \
	{                                                                          \
		if ((x) != other.x)                                                    \
			return false;                                                      \
	}
	COMPARE(m_LifeType);
	COMPARE(m_DrainType);
	COMPARE(m_BMSGauge);
	COMPARE(m_BMSJudgeRank);
	COMPARE(m_BMSArrange);
	COMPARE(m_BMSPlayMode);
	COMPARE(m_BMSLNMod);
	COMPARE(m_iBMSFLNGap);
	COMPARE(m_iBMSSLNLength);
	COMPARE(m_sBMSLanes);
	COMPARE(m_bBMSArrange2P);
	COMPARE(m_BMSArrange2P);
	COMPARE(m_sBMSLanes2P);
	COMPARE(m_bBMSFlip);
	COMPARE(m_bBMSSharedSeed);
	COMPARE(m_bBMSAutoShift);
	COMPARE(m_BMSMinGauge);
	COMPARE(m_bBMSJudgeAuto);
	COMPARE(m_BatteryLives);
	COMPARE(m_fTimeSpacing);
	COMPARE(m_fScrollSpeed);
	COMPARE(m_fScrollBPM);
	COMPARE(m_fMaxScrollBPM);
	COMPARE(m_fRandomSpeed);
	COMPARE(m_FailType);
	COMPARE(m_MinTNSToHideNotes);
	COMPARE(m_bMuteOnError);
	COMPARE(m_fDark);
	COMPARE(m_fBlind);
	COMPARE(m_fCover);
	COMPARE(m_fRandAttack);
	COMPARE(m_fNoAttack);
	COMPARE(m_fPlayerAutoPlay);
	COMPARE(m_fPerspectiveTilt);
	COMPARE(m_fSkew);
	COMPARE(m_bForceHoldReleases);
	// The noteskin name needs to be compared case-insensitively because the
	// manager forces lowercase, but some obscure part of PlayerOptions
	// uppercases the first letter.  The previous code that used != probably
	// relied on std::string::operator!= misbehaving. -Kyz
	if (strcasecmp(m_sNoteSkin.c_str(), other.m_sNoteSkin.c_str()) != 0) {
		return false;
	}
	for (auto i = 0; i < PlayerOptions::NUM_ACCELS; ++i)
		COMPARE(m_fAccels[i]);
	for (auto i = 0; i < PlayerOptions::NUM_EFFECTS; ++i)
		COMPARE(m_fEffects[i]);
	for (auto i = 0; i < PlayerOptions::NUM_APPEARANCES; ++i)
		COMPARE(m_fAppearances[i]);
	for (auto i = 0; i < PlayerOptions::NUM_SCROLLS; ++i)
		COMPARE(m_fScrolls[i]);
	for (auto i = 0; i < PlayerOptions::NUM_TURNS; ++i)
		COMPARE(m_bTurns[i]);
	for (auto i = 0; i < PlayerOptions::NUM_TRANSFORMS; ++i)
		COMPARE(m_bTransforms[i]);
#undef COMPARE
	return true;
}

PlayerOptions&
PlayerOptions::operator=(PlayerOptions const& other)
{
// Do not copy m_pn from the other, it must be preserved as what PlayerState set
// it to.
#define CPY(x) x = other.x;
#define CPY_SPEED(x)                                                           \
	m_##x = other.m_##x;                                                       \
	m_Speed##x = other.m_Speed##x;
	CPY(m_LifeType);
	CPY(m_DrainType);
	CPY(m_BMSGauge);
	CPY(m_BMSJudgeRank);
	CPY(m_BMSArrange);
	CPY(m_BMSPlayMode);
	CPY(m_BMSLNMod);
	CPY(m_iBMSFLNGap);
	CPY(m_iBMSSLNLength);
	CPY(m_sBMSLanes);
	CPY(m_bBMSArrange2P);
	CPY(m_BMSArrange2P);
	CPY(m_sBMSLanes2P);
	CPY(m_bBMSFlip);
	CPY(m_bBMSSharedSeed);
	CPY(m_bBMSAutoShift);
	CPY(m_BMSMinGauge);
	CPY(m_bBMSJudgeAuto);
	CPY(m_BatteryLives);
	CPY_SPEED(fTimeSpacing);
	CPY_SPEED(fScrollSpeed);
	CPY_SPEED(fScrollBPM);
	CPY_SPEED(fMaxScrollBPM);
	CPY_SPEED(fRandomSpeed);
	CPY(m_FailType);
	CPY(m_MinTNSToHideNotes);
	CPY(m_bMuteOnError);
	CPY_SPEED(fDark);
	CPY_SPEED(fBlind);
	CPY_SPEED(fCover);
	CPY_SPEED(fRandAttack);
	CPY_SPEED(fNoAttack);
	CPY_SPEED(fPlayerAutoPlay);
	CPY_SPEED(fPerspectiveTilt);
	CPY_SPEED(fSkew);
	CPY(m_bForceHoldReleases);
	if (!other.m_sNoteSkin.empty() &&
		NOTESKIN->DoesNoteSkinExist(other.m_sNoteSkin)) {
		CPY(m_sNoteSkin);
	}
	for (auto i = 0; i < PlayerOptions::NUM_ACCELS; ++i) {
		CPY_SPEED(fAccels[i]);
	}
	for (auto i = 0; i < PlayerOptions::NUM_EFFECTS; ++i) {
		CPY_SPEED(fEffects[i]);
	}
	for (auto i = 0; i < PlayerOptions::NUM_APPEARANCES; ++i) {
		CPY_SPEED(fAppearances[i]);
	}
	for (auto i = 0; i < PlayerOptions::NUM_SCROLLS; ++i) {
		CPY_SPEED(fScrolls[i]);
	}
	for (auto i = 0; i < PlayerOptions::NUM_TURNS; ++i) {
		CPY(m_bTurns[i]);
	}
	for (auto i = 0; i < PlayerOptions::NUM_TRANSFORMS; ++i) {
		CPY(m_bTransforms[i]);
	}
#undef CPY
#undef CPY_SPEED
	return *this;
}

bool
PlayerOptions::IsEasierForSongAndSteps(Song* pSong,
									   Steps* pSteps,
									   PlayerNumber pn) const
{
	if (m_fTimeSpacing && pSteps->HasSignificantTimingChanges())
		return true;
	const auto& rv = pSteps->GetRadarValues();
	if (m_bTransforms[TRANSFORM_NOHOLDS] && rv[RadarCategory_Holds] > 0)
		return true;
	if (m_bTransforms[TRANSFORM_NOROLLS] && rv[RadarCategory_Rolls] > 0)
		return true;
	if (m_bTransforms[TRANSFORM_NOMINES] && rv[RadarCategory_Mines] > 0)
		return true;
	if (m_bTransforms[TRANSFORM_NOHANDS] && rv[RadarCategory_Hands] > 0)
		return true;
	if (m_bTransforms[TRANSFORM_NOQUADS] && rv[RadarCategory_Hands] > 0)
		return true;
	if (m_bTransforms[TRANSFORM_NOJUMPS] && rv[RadarCategory_Jumps] > 0)
		return true;
	if (m_bTransforms[TRANSFORM_NOLIFTS] && rv[RadarCategory_Lifts] > 0)
		return true;
	if (m_bTransforms[TRANSFORM_NOFAKES] && rv[RadarCategory_Fakes] > 0)
		return true;
	if (m_bTransforms[TRANSFORM_NOSTRETCH])
		return true;

	// Inserted holds can be really easy on some songs, and scores will be
	// highly hold-weighted, and very little tap score weighted.
	if (m_bTransforms[TRANSFORM_LITTLE])
		return true;
	if (m_bTransforms[TRANSFORM_PLANTED])
		return true;
	if (m_bTransforms[TRANSFORM_FLOORED])
		return true;
	if (m_bTransforms[TRANSFORM_TWISTER])
		return true;

	// This makes songs with sparse notes easier.
	if (m_bTransforms[TRANSFORM_ECHO])
		return true;

	if (m_fCover)
		return true;

	// M-mods make songs with indefinite BPMs easier because
	// they ensure that the song has a scrollable speed.
	if (m_fMaxScrollBPM != 0) {
		// BPM display is obfuscated
		//		if( pSong->m_DisplayBPMType == DISPLAY_BPM_RANDOM )
		//			return true;

		DisplayBpms bpms;
		GAMESTATE->m_pCurSong->GetDisplayBpms(bpms);
		pSong->GetDisplayBpms(bpms);

		// maximum BPM is obfuscated, so M-mods will set a playable speed.
		if (bpms.GetMax() <= 0)
			return true;
	}
	if (m_fPlayerAutoPlay)
		return true;
	return false;
}

void
PlayerOptions::GetLocalizedMods(std::vector<std::string>& AddTo) const
{
	std::vector<std::string> vMods;
	GetMods(vMods);
	for (auto& s : vMods) {
		const auto& sOneMod = s;

		ASSERT(!sOneMod.empty());

		std::vector<std::string> asTokens;
		split(sOneMod, " ", asTokens);

		if (asTokens.empty())
			continue;

		// Strip the approach speed token, if any
		if (asTokens[0][0] == '*')
			asTokens.erase(asTokens.begin());

		// capitalize NoteSkin names
		asTokens.back() = Capitalize(asTokens.back());

		/* Theme the mod name (the last string).  Allow this to not exist, since
		 * characters might use modifiers that don't exist in the theme. */
		asTokens.back() =
		  CommonMetrics::LocalizeOptionItem(asTokens.back(), true);

		auto sLocalizedMod = join(" ", asTokens);
		AddTo.push_back(sLocalizedMod);
	}
}

bool
PlayerOptions::ContainsTransformOrTurn() const
{
	for (auto i = 0; i < NUM_TRANSFORMS; i++) {
		switch (i) {
			case TRANSFORM_NOHOLDS:
			case TRANSFORM_NOROLLS:
			case TRANSFORM_NOMINES:
			case TRANSFORM_ATTACKMINES:
				continue;
		}
		if (m_bTransforms[i])
			return true;
	}
	for (auto i = 0; i < NUM_TURNS; i++) {
		if (m_bTurns[i] && i != TURN_MIRROR)
			return true;
	}
	if (m_fEffects[EFFECT_INVERT] != 0.0F)
		return true;
	return false;
}

static auto
IsSeededBMSArrange(BMSArrange a) -> bool
{
	return a == BMSArrange_Random || a == BMSArrange_RRandom ||
		   a == BMSArrange_CRandom || a == BMSArrange_SRandom ||
		   a == BMSArrange_HRandom;
}

bool
PlayerOptions::UsesSeededBMSArrange() const
{
	return IsSeededBMSArrange(m_BMSArrange) ||
		   (m_bBMSArrange2P && IsSeededBMSArrange(m_BMSArrange2P));
}

bool
PlayerOptions::UsesTapShuffleBMSArrange() const
{
	const auto taps = [](BMSArrange a) {
		return a == BMSArrange_SRandom || a == BMSArrange_HRandom;
	};
	return taps(m_BMSArrange) || (m_bBMSArrange2P && taps(m_BMSArrange2P));
}

void
PlayerOptions::DropSeededBMSArrange()
{
	if (IsSeededBMSArrange(m_BMSArrange))
		m_BMSArrange = BMSArrange_Off;
	if (IsSeededBMSArrange(m_BMSArrange2P))
		m_BMSArrange2P = BMSArrange_Off;
}

std::vector<std::string>
PlayerOptions::GetInvalidatingModifiers() const
{
	std::vector<std::string> AddTo;

	if (m_bTurns[TURN_BACKWARDS])
		AddTo.push_back("Backwards");
	if (m_bTurns[TURN_LEFT])
		AddTo.push_back("Left");
	if (m_bTurns[TURN_RIGHT])
		AddTo.push_back("Right");
	if (m_bTurns[TURN_SHUFFLE])
		AddTo.push_back("Shuffle");
	if (m_bTurns[TURN_SOFT_SHUFFLE])
		AddTo.push_back("SoftShuffle");
	if (m_bTurns[TURN_SUPER_SHUFFLE])
		AddTo.push_back("SuperShuffle");
	if (m_bTurns[TURN_HRAN_SHUFFLE])
		AddTo.push_back("HRanShuffle");

	if (m_bTransforms[TRANSFORM_NOHOLDS])
		AddTo.push_back("NoHolds");
	if (m_bTransforms[TRANSFORM_NOROLLS])
		AddTo.push_back("NoRolls");
	if (m_bTransforms[TRANSFORM_NOMINES])
		AddTo.push_back("NoMines");
	if (m_bTransforms[TRANSFORM_LITTLE])
		AddTo.push_back("Little");
	if (m_bTransforms[TRANSFORM_WIDE])
		AddTo.push_back("Wide");
	if (m_bTransforms[TRANSFORM_BIG])
		AddTo.push_back("Big");
	if (m_bTransforms[TRANSFORM_QUICK])
		AddTo.push_back("Quick");
	if (m_bTransforms[TRANSFORM_BMRIZE])
		AddTo.push_back("BMRize");
	if (m_bTransforms[TRANSFORM_SKIPPY])
		AddTo.push_back("Skippy");
	if (m_bTransforms[TRANSFORM_MINES])
		AddTo.push_back("Mines");
	if (m_bTransforms[TRANSFORM_ATTACKMINES])
		AddTo.push_back("AttackMines");
	if (m_bTransforms[TRANSFORM_ECHO])
		AddTo.push_back("Echo");
	if (m_bTransforms[TRANSFORM_STOMP])
		AddTo.push_back("Stomp");
	if (m_bTransforms[TRANSFORM_JACKJS])
		AddTo.push_back("JackJS");
	if (m_bTransforms[TRANSFORM_ANCHORJS])
		AddTo.push_back("AnchorJS");
	if (m_bTransforms[TRANSFORM_ICYWORLD])
		AddTo.push_back("IcyWorld");
	if (m_bTransforms[TRANSFORM_PLANTED])
		AddTo.push_back("Planted");
	if (m_bTransforms[TRANSFORM_FLOORED])
		AddTo.push_back("Floored");
	if (m_bTransforms[TRANSFORM_TWISTER])
		AddTo.push_back("Twister");
	if (m_bTransforms[TRANSFORM_HOLDROLLS])
		AddTo.push_back("HoldsToRolls");
	if (m_bTransforms[TRANSFORM_NOJUMPS])
		AddTo.push_back("NoJumps");
	if (m_bTransforms[TRANSFORM_NOHANDS])
		AddTo.push_back("NoHands");
	if (m_bTransforms[TRANSFORM_NOLIFTS])
		AddTo.push_back("NoLifts");
	if (m_bTransforms[TRANSFORM_NOFAKES])
		AddTo.push_back("NoFakes");
	if (m_bTransforms[TRANSFORM_NOQUADS])
		AddTo.push_back("NoQuads");
	if (m_bTransforms[TRANSFORM_NOSTRETCH])
		AddTo.push_back("NoStretch");

	if (m_fEffects[EFFECT_INVERT] != 0.0F)
		AddTo.push_back("Invert");

	return AddTo;
}

std::string
PlayerOptions::GetSavedPrefsString() const
{
	PlayerOptions po_prefs;
#define SAVE(x) po_prefs.x = this->x;
	SAVE(m_fTimeSpacing);
	SAVE(m_fScrollSpeed);
	SAVE(m_fScrollBPM);
	SAVE(m_fMaxScrollBPM);
	SAVE(m_fScrolls[SCROLL_REVERSE]);
	SAVE(m_fPerspectiveTilt);
	SAVE(m_bTransforms[TRANSFORM_NOHOLDS]);
	SAVE(m_bTransforms[TRANSFORM_NOROLLS]);
	SAVE(m_bTransforms[TRANSFORM_NOMINES]);
	SAVE(m_bTransforms[TRANSFORM_NOJUMPS]);
	SAVE(m_bTransforms[TRANSFORM_NOHANDS]);
	SAVE(m_bTransforms[TRANSFORM_NOQUADS]);
	SAVE(m_bTransforms[TRANSFORM_NOSTRETCH]);
	SAVE(m_bTransforms[TRANSFORM_NOLIFTS]);
	SAVE(m_bTransforms[TRANSFORM_NOFAKES]);
	SAVE(m_bMuteOnError);
	SAVE(m_sNoteSkin);
	SAVE(m_fAppearances[APPEARANCE_HIDDEN]);
	SAVE(m_fAppearances[APPEARANCE_HIDDEN_OFFSET]);
	SAVE(m_fAppearances[APPEARANCE_SUDDEN]);
	SAVE(m_fAppearances[APPEARANCE_SUDDEN_OFFSET]);
	SAVE(m_fAppearances[APPEARANCE_STEALTH]);
	SAVE(m_fAppearances[APPEARANCE_BLINK]);
	SAVE(m_fAppearances[APPEARANCE_RANDOMVANISH]);
	SAVE(m_fDark);
	SAVE(m_fBlind);
	SAVE(m_fCover);
	SAVE(m_LifeType);
	SAVE(m_DrainType);
	SAVE(m_BMSGauge);
	SAVE(m_BMSJudgeRank);
	SAVE(m_BMSArrange);
	SAVE(m_BMSPlayMode);
	SAVE(m_BMSLNMod);
	SAVE(m_iBMSFLNGap);
	SAVE(m_iBMSSLNLength);
	SAVE(m_sBMSLanes);
	SAVE(m_bBMSArrange2P);
	SAVE(m_BMSArrange2P);
	SAVE(m_sBMSLanes2P);
	SAVE(m_bBMSFlip);
	SAVE(m_bBMSAutoShift);
	SAVE(m_BMSMinGauge);
	SAVE(m_bBMSJudgeAuto);
	SAVE(m_BatteryLives);
	SAVE(m_FailType);
	SAVE(m_bForceHoldReleases);
#undef SAVE
	return po_prefs.GetString();
}

void
PlayerOptions::ResetPrefs(ResetPrefsType type)
{
	PlayerOptions defaults;
#define CPY(x) this->x = defaults.x;
	switch (type) {
		DEFAULT_FAIL(type);
		case saved_prefs:
			CPY(m_fTimeSpacing);
			CPY(m_fScrollSpeed);
			CPY(m_fScrollBPM);
			CPY(m_fMaxScrollBPM);
			// res extensa: Reverse is saved only when on, so with downscroll as
			// the theme's default (ResExtensaDefaultModifiers) a profile saved
			// without it must get upscroll back, not the default
			CPY(m_fScrolls[SCROLL_REVERSE]);
			CPY(m_SpeedfScrolls[SCROLL_REVERSE]);
			break;
	}
	CPY(m_LifeType);
	CPY(m_DrainType);
	CPY(m_BMSGauge);
	CPY(m_BMSJudgeRank);
	CPY(m_BMSArrange);
	CPY(m_BMSPlayMode);
	CPY(m_BMSLNMod);
	CPY(m_iBMSFLNGap);
	CPY(m_iBMSSLNLength);
	CPY(m_sBMSLanes);
	CPY(m_bBMSArrange2P);
	CPY(m_BMSArrange2P);
	CPY(m_sBMSLanes2P);
	CPY(m_bBMSFlip);
	CPY(m_bBMSSharedSeed);
	CPY(m_bBMSAutoShift);
	CPY(m_BMSMinGauge);
	CPY(m_bBMSJudgeAuto);
	CPY(m_BatteryLives);
	CPY(m_FailType);
	CPY(m_MinTNSToHideNotes);

	CPY(m_fPerspectiveTilt);
	CPY(m_bTransforms[TRANSFORM_NOHOLDS]);
	CPY(m_bTransforms[TRANSFORM_NOROLLS]);
	CPY(m_bTransforms[TRANSFORM_NOMINES]);
	CPY(m_bTransforms[TRANSFORM_NOJUMPS]);
	CPY(m_bTransforms[TRANSFORM_NOHANDS]);
	CPY(m_bTransforms[TRANSFORM_NOQUADS]);
	CPY(m_bTransforms[TRANSFORM_NOSTRETCH]);
	CPY(m_bTransforms[TRANSFORM_NOLIFTS]);
	CPY(m_bTransforms[TRANSFORM_NOFAKES]);

	CPY(m_fAppearances[APPEARANCE_HIDDEN]);
	CPY(m_fAppearances[APPEARANCE_HIDDEN_OFFSET]);
	CPY(m_fAppearances[APPEARANCE_SUDDEN]);
	CPY(m_fAppearances[APPEARANCE_SUDDEN_OFFSET]);
	CPY(m_fAppearances[APPEARANCE_STEALTH]);
	CPY(m_fAppearances[APPEARANCE_BLINK]);
	CPY(m_fAppearances[APPEARANCE_RANDOMVANISH]);
	CPY(m_fDark);
	CPY(m_fBlind);
	CPY(m_fCover);
	CPY(m_bForceHoldReleases);
	// Don't clear this.
	// CPY( m_sNoteSkin );
#undef CPY
}

// lua start
#include "Etterna/Models/Lua/LuaBinding.h"
#include "Etterna/Globals/OptionsBinding.h"

/** @brief Allow Lua to have access to PlayerOptions. */
class LunaPlayerOptions : public Luna<PlayerOptions>
{
  public:
	static int IsEasierForSongAndSteps(T* p, lua_State* L)
	{
		auto pSong = Luna<Song>::check(L, 1);
		auto pSteps = Luna<Steps>::check(L, 2);
		const auto pn = Enum::Check<PlayerNumber>(L, 3);
		lua_pushboolean(L, p->IsEasierForSongAndSteps(pSong, pSteps, pn));
		return 1;
	}
	// Direct control functions, for themes that can handle it.

	SECENUM_INTERFACE(LifeSetting, LifeType, LifeType);
	SECENUM_INTERFACE(DrainSetting, DrainType, DrainType);
	SECENUM_INTERFACE(GaugeSetting, BMSGauge, BMSGauge);
	SECENUM_INTERFACE(MinGaugeSetting, BMSMinGauge, BMSGauge);
	SECENUM_INTERFACE(JudgeRankSetting, BMSJudgeRank, BMSJudgeRank);
	SECENUM_INTERFACE(ArrangeSetting, BMSArrange, BMSArrange);
	SECENUM_INTERFACE(Arrange2PSetting, BMSArrange2P, BMSArrange);
	static int BMSLanes2P(T* p, lua_State* L)
	{
		const auto original = p->m_sBMSLanes2P;
		if (lua_isstring(L, 1) && !DLMAN->InGameplay())
			p->m_sBMSLanes2P = SArg(1);
		lua_pushstring(L, original.c_str());
		return 1;
	}
	// DP / 10K: true = the 2P side uses Arrange2PSetting/BMSLanes2P
	static int BMSArrange2P(T* p, lua_State* L)
	{
		const auto original = p->m_bBMSArrange2P;
		if (lua_isboolean(L, 1) && !DLMAN->InGameplay())
			p->m_bBMSArrange2P = BArg(1);
		lua_pushboolean(L, original);
		return 1;
	}
	static int BMSFlip(T* p, lua_State* L)
	{
		const auto original = p->m_bBMSFlip;
		if (lua_isboolean(L, 1) && !DLMAN->InGameplay())
			p->m_bBMSFlip = BArg(1);
		lua_pushboolean(L, original);
		return 1;
	}
	SECENUM_INTERFACE(PlayModeSetting, BMSPlayMode, BMSPlayMode);
	SECENUM_INTERFACE(LNModSetting, BMSLNMod, BMSLNMod);
	static int BMSLanes(T* p, lua_State* L)
	{
		const auto original = p->m_sBMSLanes;
		if (lua_isstring(L, 1) && !DLMAN->InGameplay()) {
			p->m_sBMSLanes = SArg(1);
		}
		lua_pushstring(L, original.c_str());
		return 1;
	}
	// FLN gap and SLN length in rows (48 a beat), 1 to 192
	static int FLNGap(T* p, lua_State* L)
	{
		const auto original = p->m_iBMSFLNGap;
		if (lua_isnumber(L, 1) && !DLMAN->InGameplay())
			p->m_iBMSFLNGap = std::clamp(IArg(1), 1, 192);
		lua_pushinteger(L, original);
		return 1;
	}
	static int SLNLength(T* p, lua_State* L)
	{
		const auto original = p->m_iBMSSLNLength;
		if (lua_isnumber(L, 1) && !DLMAN->InGameplay())
			p->m_iBMSSLNLength = std::clamp(IArg(1), 1, 192);
		lua_pushinteger(L, original);
		return 1;
	}
	static int BMSJudgeAuto(T* p, lua_State* L)
	{
		const auto original = p->m_bBMSJudgeAuto;
		if (lua_isboolean(L, 1) && !DLMAN->InGameplay()) {
			p->m_bBMSJudgeAuto = BArg(1);
		}
		lua_pushboolean(L, original);
		return 1;
	}
	static int BMSAutoShift(T* p, lua_State* L)
	{
		const auto original = p->m_bBMSAutoShift;
		if (lua_isboolean(L, 1) && !DLMAN->InGameplay()) {
			p->m_bBMSAutoShift = BArg(1);
		}
		lua_pushboolean(L, original);
		return 1;
	}
	INT_INTERFACE(BatteryLives, BatteryLives);
	FLOAT_INTERFACE(TimeSpacing, TimeSpacing, true);
	FLOAT_INTERFACE(MaxScrollBPM, MaxScrollBPM, true);
	FLOAT_INTERFACE(ScrollSpeed, ScrollSpeed, true);
	FLOAT_INTERFACE(ScrollBPM, ScrollBPM, true);
	FLOAT_INTERFACE(Boost, Accels[PlayerOptions::ACCEL_BOOST], true);
	FLOAT_INTERFACE(Brake, Accels[PlayerOptions::ACCEL_BRAKE], true);
	FLOAT_INTERFACE(Wave, Accels[PlayerOptions::ACCEL_WAVE], true);
	FLOAT_INTERFACE(Expand, Accels[PlayerOptions::ACCEL_EXPAND], true);
	FLOAT_INTERFACE(Boomerang, Accels[PlayerOptions::ACCEL_BOOMERANG], true);
	FLOAT_INTERFACE(Drunk, Effects[PlayerOptions::EFFECT_DRUNK], true);
	FLOAT_INTERFACE(Dizzy, Effects[PlayerOptions::EFFECT_DIZZY], true);
	FLOAT_INTERFACE(Confusion, Effects[PlayerOptions::EFFECT_CONFUSION], true);
	FLOAT_INTERFACE(Mini, Effects[PlayerOptions::EFFECT_MINI], true);
	FLOAT_INTERFACE(Tiny, Effects[PlayerOptions::EFFECT_TINY], true);
	FLOAT_INTERFACE(Flip, Effects[PlayerOptions::EFFECT_FLIP], true);
	SECFLOAT_INTERFACE(Invert, Effects[PlayerOptions::EFFECT_INVERT], true);
	FLOAT_INTERFACE(Tornado, Effects[PlayerOptions::EFFECT_TORNADO], true);
	FLOAT_INTERFACE(Tipsy, Effects[PlayerOptions::EFFECT_TIPSY], true);
	FLOAT_INTERFACE(Bumpy, Effects[PlayerOptions::EFFECT_BUMPY], true);
	FLOAT_INTERFACE(Beat, Effects[PlayerOptions::EFFECT_BEAT], true);
	FLOAT_INTERFACE(Xmode, Effects[PlayerOptions::EFFECT_XMODE], true);
	FLOAT_INTERFACE(Twirl, Effects[PlayerOptions::EFFECT_TWIRL], true);
	FLOAT_INTERFACE(Roll, Effects[PlayerOptions::EFFECT_ROLL], true);
	FLOAT_INTERFACE(Hidden,
					Appearances[PlayerOptions::APPEARANCE_HIDDEN],
					true);
	FLOAT_INTERFACE(HiddenOffset,
					Appearances[PlayerOptions::APPEARANCE_HIDDEN_OFFSET],
					true);
	FLOAT_INTERFACE(Sudden,
					Appearances[PlayerOptions::APPEARANCE_SUDDEN],
					true);
	FLOAT_INTERFACE(SuddenOffset,
					Appearances[PlayerOptions::APPEARANCE_SUDDEN_OFFSET],
					true);
	FLOAT_INTERFACE(Stealth,
					Appearances[PlayerOptions::APPEARANCE_STEALTH],
					true);
	FLOAT_INTERFACE(Blink, Appearances[PlayerOptions::APPEARANCE_BLINK], true);
	FLOAT_INTERFACE(RandomVanish,
					Appearances[PlayerOptions::APPEARANCE_RANDOMVANISH],
					true);
	FLOAT_INTERFACE(Reverse, Scrolls[PlayerOptions::SCROLL_REVERSE], true);
	FLOAT_INTERFACE(Split, Scrolls[PlayerOptions::SCROLL_SPLIT], true);
	FLOAT_INTERFACE(Alternate, Scrolls[PlayerOptions::SCROLL_ALTERNATE], true);
	FLOAT_INTERFACE(Cross, Scrolls[PlayerOptions::SCROLL_CROSS], true);
	FLOAT_INTERFACE(Centered, Scrolls[PlayerOptions::SCROLL_CENTERED], true);
	FLOAT_INTERFACE(Dark, Dark, true);
	FLOAT_INTERFACE(Blind, Blind, true);
	FLOAT_INTERFACE(Cover, Cover, true);
	FLOAT_INTERFACE(RandAttack, RandAttack, true);
	FLOAT_INTERFACE(NoAttack, NoAttack, true);
	FLOAT_INTERFACE(PlayerAutoPlay, PlayerAutoPlay, true);
	FLOAT_INTERFACE(Skew, Skew, true);
	FLOAT_INTERFACE(Tilt, PerspectiveTilt, true);
	SECFLOAT_INTERFACE(Passmark, Passmark, true); // Passmark is not sanity checked
											   // to the [0, 1] range because
											   // LifeMeterBar::IsFailing is the
											   // only thing that uses it, and
											   // it's used in a <= test.  Any
											   // theme passing a value outside
											   // the [0, 1] range probably
											   // expects the result they get.
											   // -Kyz
	FLOAT_INTERFACE(RandomSpeed, RandomSpeed, true);
	SECBOOL_INTERFACE(TurnNone, Turns[PlayerOptions::TURN_NONE]);
	SECBOOL_INTERFACE(Mirror, Turns[PlayerOptions::TURN_MIRROR]);
	SECBOOL_INTERFACE(Backwards, Turns[PlayerOptions::TURN_BACKWARDS]);
	SECBOOL_INTERFACE(Left, Turns[PlayerOptions::TURN_LEFT]);
	SECBOOL_INTERFACE(Right, Turns[PlayerOptions::TURN_RIGHT]);
	SECBOOL_INTERFACE(Shuffle, Turns[PlayerOptions::TURN_SHUFFLE]);
	SECBOOL_INTERFACE(SoftShuffle, Turns[PlayerOptions::TURN_SOFT_SHUFFLE]);
	SECBOOL_INTERFACE(SuperShuffle, Turns[PlayerOptions::TURN_SUPER_SHUFFLE]);
	SECBOOL_INTERFACE(HRanShuffle, Turns[PlayerOptions::TURN_HRAN_SHUFFLE]);
	SECBOOL_INTERFACE(NoHolds, Transforms[PlayerOptions::TRANSFORM_NOHOLDS]);
	SECBOOL_INTERFACE(NoRolls, Transforms[PlayerOptions::TRANSFORM_NOROLLS]);
	SECBOOL_INTERFACE(NoMines, Transforms[PlayerOptions::TRANSFORM_NOMINES]);
	SECBOOL_INTERFACE(Little, Transforms[PlayerOptions::TRANSFORM_LITTLE]);
	SECBOOL_INTERFACE(Wide, Transforms[PlayerOptions::TRANSFORM_WIDE]);
	SECBOOL_INTERFACE(Big, Transforms[PlayerOptions::TRANSFORM_BIG]);
	SECBOOL_INTERFACE(Quick, Transforms[PlayerOptions::TRANSFORM_QUICK]);
	SECBOOL_INTERFACE(BMRize, Transforms[PlayerOptions::TRANSFORM_BMRIZE]);
	SECBOOL_INTERFACE(Skippy, Transforms[PlayerOptions::TRANSFORM_SKIPPY]);
	SECBOOL_INTERFACE(Mines, Transforms[PlayerOptions::TRANSFORM_MINES]);
	BOOL_INTERFACE(AttackMines,
				   Transforms[PlayerOptions::TRANSFORM_ATTACKMINES]);
	SECBOOL_INTERFACE(Echo, Transforms[PlayerOptions::TRANSFORM_ECHO]);
	SECBOOL_INTERFACE(Stomp, Transforms[PlayerOptions::TRANSFORM_STOMP]);
	SECBOOL_INTERFACE(JackJS, Transforms[PlayerOptions::TRANSFORM_JACKJS]);
	SECBOOL_INTERFACE(AnchorJS, Transforms[PlayerOptions::TRANSFORM_ANCHORJS]);
	SECBOOL_INTERFACE(IcyWorld, Transforms[PlayerOptions::TRANSFORM_ICYWORLD]);
	SECBOOL_INTERFACE(Planted, Transforms[PlayerOptions::TRANSFORM_PLANTED]);
	SECBOOL_INTERFACE(Floored, Transforms[PlayerOptions::TRANSFORM_FLOORED]);
	SECBOOL_INTERFACE(Twister, Transforms[PlayerOptions::TRANSFORM_TWISTER]);
	SECBOOL_INTERFACE(HoldRolls,
					  Transforms[PlayerOptions::TRANSFORM_HOLDROLLS]);
	SECBOOL_INTERFACE(NoJumps, Transforms[PlayerOptions::TRANSFORM_NOJUMPS]);
	SECBOOL_INTERFACE(NoHands, Transforms[PlayerOptions::TRANSFORM_NOHANDS]);
	SECBOOL_INTERFACE(NoLifts, Transforms[PlayerOptions::TRANSFORM_NOLIFTS]);
	SECBOOL_INTERFACE(NoFakes, Transforms[PlayerOptions::TRANSFORM_NOFAKES]);
	SECBOOL_INTERFACE(NoQuads, Transforms[PlayerOptions::TRANSFORM_NOQUADS]);
	SECBOOL_INTERFACE(NoStretch,
					  Transforms[PlayerOptions::TRANSFORM_NOSTRETCH]);
	BOOL_INTERFACE(MuteOnError, MuteOnError);
	SECBOOL_INTERFACE(HoldReleases, ForceHoldReleases);
	SECENUM_INTERFACE(FailSetting, FailType, FailType);
	ENUM_INTERFACE(MinTNSToHideNotes, MinTNSToHideNotes, TapNoteScore);

	// NoteSkins
	static int NoteSkin(T* p, lua_State* L)
	{
		const auto original_top = lua_gettop(L);
		if (p->m_sNoteSkin.empty()) {
			lua_pushstring(
			  L, CommonMetrics::DEFAULT_NOTESKIN_NAME.GetValue().c_str());
		} else {
			lua_pushstring(L, p->m_sNoteSkin.c_str());
		}
		if (original_top >= 1 && (lua_isstring(L, 1) != 0)) {
			const std::string skin = SArg(1);
			if (NOTESKIN->DoesNoteSkinExist(skin)) {
				p->m_sNoteSkin = skin;
				lua_pushboolean(L, 1);
			} else {
				lua_pushnil(L);
			}
		} else {
			lua_pushnil(L);
		}
		OPTIONAL_RETURN_SELF(original_top);
		return 2;
	}

	static void SetSpeedModApproaches(T* p, float speed)
	{
		p->m_SpeedfScrollBPM = speed;
		p->m_SpeedfScrollSpeed = speed;
		p->m_SpeedfMaxScrollBPM = speed;
		p->m_SpeedfTimeSpacing = speed;
	}

	// Speed Mods
	// Sanity checked functions for speed mods, for themes that want to use the
	// engine's enforcement of sane separation between speed mod types.
	static int CMod(T* p, lua_State* L)
	{
		const auto original_top = lua_gettop(L);
		if (p->m_fTimeSpacing) {
			lua_pushnumber(L, p->m_fScrollBPM);
			lua_pushnumber(L, p->m_SpeedfScrollBPM);
		} else {
			lua_pushnil(L);
			lua_pushnil(L);
		}
		if (original_top >= 1 && (lua_isnumber(L, 1) != 0)) {
			const auto speed = FArg(1);
			if (!std::isfinite(speed) || speed <= 0.0f) {
				luaL_error(L, "CMod speed must be finite and greater than 0.");
			}
			p->m_fScrollBPM = speed;
			p->m_fTimeSpacing = 1;
			p->m_fScrollSpeed = 1;
			p->m_fMaxScrollBPM = 0;
		}
		if (original_top >= 2 && (lua_isnumber(L, 2) != 0)) {
			SetSpeedModApproaches(p, FArgGTEZero(L, 2));
		}
		OPTIONAL_RETURN_SELF(original_top);
		return 2;
	}

	static int XMod(T* p, lua_State* L)
	{
		const auto original_top = lua_gettop(L);
		if (!p->m_fTimeSpacing) {
			lua_pushnumber(L, p->m_fScrollSpeed);
			lua_pushnumber(L, p->m_SpeedfScrollSpeed);
		} else {
			lua_pushnil(L);
			lua_pushnil(L);
		}
		if ((lua_isnumber(L, 1) != 0) && original_top >= 1) {
			p->m_fScrollSpeed = FArg(1);
			p->m_fTimeSpacing = 0;
			p->m_fScrollBPM = CMOD_DEFAULT;
			p->m_fMaxScrollBPM = 0;
		}
		if ((lua_isnumber(L, 2) != 0) && original_top >= 2) {
			SetSpeedModApproaches(p, FArgGTEZero(L, 2));
		}
		OPTIONAL_RETURN_SELF(original_top);
		return 2;
	}

	static int MMod(T* p, lua_State* L)
	{
		const auto original_top = lua_gettop(L);
		if (!p->m_fTimeSpacing && p->m_fMaxScrollBPM) {
			lua_pushnumber(L, p->m_fMaxScrollBPM);
			lua_pushnumber(L, p->m_SpeedfMaxScrollBPM);
		} else {
			lua_pushnil(L);
			lua_pushnil(L);
		}
		if ((lua_isnumber(L, 1) != 0) && original_top >= 1) {
			const auto speed = FArg(1);
			if (!std::isfinite(speed) || speed <= 0.0f) {
				luaL_error(L, "MMod speed must be finite and greater than 0.");
			}
			p->m_fScrollBPM = CMOD_DEFAULT;
			p->m_fTimeSpacing = 0;
			p->m_fScrollSpeed = 1;
			p->m_fMaxScrollBPM = speed;
		}
		if ((lua_isnumber(L, 2) != 0) && original_top >= 2) {
			SetSpeedModApproaches(p, FArgGTEZero(L, 2));
		}
		OPTIONAL_RETURN_SELF(original_top);
		return 2;
	}

	static void SetPerspectiveApproach(T* p, lua_State* L, float speed)
	{
		p->m_SpeedfPerspectiveTilt = speed;
		p->m_SpeedfSkew = speed;
	}

	static int Overhead(T* p, lua_State* L)
	{
		const auto original_top = lua_gettop(L);
		lua_pushboolean(L,
						(p->m_fPerspectiveTilt == 0.0f && p->m_fSkew == 0.0f));
		if (lua_toboolean(L, 1) != 0) {
			p->m_fPerspectiveTilt = 0;
			p->m_fSkew = 0;
		}
		if ((lua_isnumber(L, 2) != 0) && original_top >= 2) {
			SetPerspectiveApproach(p, L, FArgGTEZero(L, 2));
		}
		OPTIONAL_RETURN_SELF(original_top);
		return 1;
	}

	static int Incoming(T* p, lua_State* L)
	{
		const auto original_top = lua_gettop(L);
		if ((p->m_fSkew > 0.0f && p->m_fPerspectiveTilt < 0.0f) ||
			(p->m_fSkew < 0.0f && p->m_fPerspectiveTilt > 0.0f)) {
			lua_pushnumber(L, p->m_fSkew);
			lua_pushnumber(L, p->m_SpeedfSkew);
		} else {
			lua_pushnil(L);
			lua_pushnil(L);
		}
		if ((lua_isnumber(L, 1) != 0) && original_top >= 1) {
			const auto value = FArg(1);
			p->m_fPerspectiveTilt = -value;
			p->m_fSkew = value;
		}
		if ((lua_isnumber(L, 2) != 0) && original_top >= 2) {
			SetPerspectiveApproach(p, L, FArgGTEZero(L, 2));
		}
		OPTIONAL_RETURN_SELF(original_top);
		return 2;
	}

	static int Space(T* p, lua_State* L)
	{
		const auto original_top = lua_gettop(L);
		if ((p->m_fSkew > 0.0f && p->m_fPerspectiveTilt > 0.0f) ||
			(p->m_fSkew < 0.0f && p->m_fPerspectiveTilt < 0.0f)) {
			lua_pushnumber(L, p->m_fSkew);
			lua_pushnumber(L, p->m_SpeedfSkew);
		} else {
			lua_pushnil(L);
			lua_pushnil(L);
		}
		if ((lua_isnumber(L, 1) != 0) && original_top >= 1) {
			const auto value = FArg(1);
			p->m_fPerspectiveTilt = value;
			p->m_fSkew = value;
		}
		if ((lua_isnumber(L, 2) != 0) && original_top >= 2) {
			SetPerspectiveApproach(p, L, FArgGTEZero(L, 2));
		}
		OPTIONAL_RETURN_SELF(original_top);
		return 2;
	}

	static int Hallway(T* p, lua_State* L)
	{
		const auto original_top = lua_gettop(L);
		if (p->m_fSkew == 0.0f && p->m_fPerspectiveTilt < 0.0f) {
			lua_pushnumber(L, -p->m_fPerspectiveTilt);
			lua_pushnumber(L, p->m_SpeedfPerspectiveTilt);
		} else {
			lua_pushnil(L);
			lua_pushnil(L);
		}
		if ((lua_isnumber(L, 1) != 0) && original_top >= 1) {
			p->m_fPerspectiveTilt = -FArg(1);
			p->m_fSkew = 0;
		}
		if ((lua_isnumber(L, 2) != 0) && original_top >= 2) {
			SetPerspectiveApproach(p, L, FArgGTEZero(L, 2));
		}
		OPTIONAL_RETURN_SELF(original_top);
		return 2;
	}

	static int Distant(T* p, lua_State* L)
	{
		const auto original_top = lua_gettop(L);
		if (p->m_fSkew == 0.0f && p->m_fPerspectiveTilt > 0.0f) {
			lua_pushnumber(L, p->m_fPerspectiveTilt);
			lua_pushnumber(L, p->m_SpeedfPerspectiveTilt);
		} else {
			lua_pushnil(L);
			lua_pushnil(L);
		}
		if ((lua_isnumber(L, 1) != 0) && original_top >= 1) {
			p->m_fPerspectiveTilt = FArg(1);
			p->m_fSkew = 0;
		}
		if ((lua_isnumber(L, 2) != 0) && original_top >= 2) {
			SetPerspectiveApproach(p, L, FArgGTEZero(L, 2));
		}
		OPTIONAL_RETURN_SELF(original_top);
		return 2;
	}

	DEFINE_METHOD(UsingReverse,
				  m_fScrolls[PlayerOptions::SCROLL_REVERSE] == 1.0f);
	DEFINE_METHOD(UsingPractice, m_bPractice == true);

	static int GetReversePercentForColumn(T* p, lua_State* L)
	{
		const auto colNum = IArg(1);
		const auto numColumns =
		  GAMESTATE->GetCurrentStyle(p->m_pn)->m_iColsPerPlayer;

		// We don't want to go outside the bounds.
		if (colNum < 0 || colNum > numColumns)
			lua_pushnil(L);
		else
			lua_pushnumber(L, p->GetReversePercentForColumn(colNum));

		return 1;
	}

	static int GetStepAttacks(T* p, lua_State* L)
	{
		lua_pushnumber(
		  L, (p->m_fNoAttack > 0 || p->m_fRandAttack > 0 ? false : true));
		return 1;
	}

	static int ContainsTransformOrTurn(T* p, lua_State* L)
	{
		lua_pushboolean(L, p->ContainsTransformOrTurn());
		return 1;
	}

	static int GetInvalidatingMods(T* p, lua_State* L)
	{
		const auto mods = p->GetInvalidatingModifiers();
		LuaHelpers::CreateTableFromArray(mods, L);
		return 1;
	}

	static int FromString(T* p, lua_State* L)
	{
		if (DLMAN->InGameplay()) {
			Locator::getLogger()->warn(
			  "Attempted to use PlayerOptions::FromString illegally - {}",
			  SArg(1));
			COMMON_RETURN_SELF;
		} else {
			p->FromString(SArg(1));
			COMMON_RETURN_SELF;
		}
	}

	LunaPlayerOptions()
	{
		ADD_METHOD(IsEasierForSongAndSteps);

		ADD_METHOD(LifeSetting);
		ADD_METHOD(DrainSetting);
		ADD_METHOD(GaugeSetting);
		ADD_METHOD(MinGaugeSetting);
		ADD_METHOD(JudgeRankSetting);
		ADD_METHOD(ArrangeSetting);
		ADD_METHOD(PlayModeSetting);
		ADD_METHOD(LNModSetting);
		ADD_METHOD(FLNGap);
		ADD_METHOD(SLNLength);
		ADD_METHOD(BMSLanes);
		ADD_METHOD(Arrange2PSetting);
		ADD_METHOD(BMSLanes2P);
		ADD_METHOD(BMSArrange2P);
		ADD_METHOD(BMSFlip);
		ADD_METHOD(BMSAutoShift);
		ADD_METHOD(BMSJudgeAuto);
		ADD_METHOD(BatteryLives);
		ADD_METHOD(TimeSpacing);
		ADD_METHOD(MaxScrollBPM);
		ADD_METHOD(ScrollSpeed);
		ADD_METHOD(ScrollBPM);
		ADD_METHOD(Boost);
		ADD_METHOD(Brake);
		ADD_METHOD(Wave);
		ADD_METHOD(Expand);
		ADD_METHOD(Boomerang);
		ADD_METHOD(Drunk);
		ADD_METHOD(Dizzy);
		ADD_METHOD(Confusion);
		ADD_METHOD(Mini);
		ADD_METHOD(Tiny);
		ADD_METHOD(Flip);
		ADD_METHOD(Invert);
		ADD_METHOD(Tornado);
		ADD_METHOD(Tipsy);
		ADD_METHOD(Bumpy);
		ADD_METHOD(Beat);
		ADD_METHOD(Xmode);
		ADD_METHOD(Twirl);
		ADD_METHOD(Roll);
		ADD_METHOD(Hidden);
		ADD_METHOD(HiddenOffset);
		ADD_METHOD(Sudden);
		ADD_METHOD(SuddenOffset);
		ADD_METHOD(Stealth);
		ADD_METHOD(Blink);
		ADD_METHOD(RandomVanish);
		ADD_METHOD(Reverse);
		ADD_METHOD(Split);
		ADD_METHOD(Alternate);
		ADD_METHOD(Cross);
		ADD_METHOD(Centered);
		ADD_METHOD(Dark);
		ADD_METHOD(Blind);
		ADD_METHOD(Cover);
		ADD_METHOD(RandAttack);
		ADD_METHOD(NoAttack);
		ADD_METHOD(PlayerAutoPlay);
		ADD_METHOD(Tilt);
		ADD_METHOD(Skew);
		ADD_METHOD(Passmark);
		ADD_METHOD(RandomSpeed);
		ADD_METHOD(TurnNone);
		ADD_METHOD(Mirror);
		ADD_METHOD(Backwards);
		ADD_METHOD(Left);
		ADD_METHOD(Right);
		ADD_METHOD(Shuffle);
		ADD_METHOD(SoftShuffle);
		ADD_METHOD(SuperShuffle);
		ADD_METHOD(HRanShuffle);
		ADD_METHOD(NoHolds);
		ADD_METHOD(NoRolls);
		ADD_METHOD(NoMines);
		ADD_METHOD(Little);
		ADD_METHOD(Wide);
		ADD_METHOD(Big);
		ADD_METHOD(Quick);
		ADD_METHOD(BMRize);
		ADD_METHOD(Skippy);
		ADD_METHOD(Mines);
		ADD_METHOD(AttackMines);
		ADD_METHOD(Echo);
		ADD_METHOD(Stomp);
		ADD_METHOD(JackJS);
		ADD_METHOD(AnchorJS);
		ADD_METHOD(IcyWorld);
		ADD_METHOD(Planted);
		ADD_METHOD(Floored);
		ADD_METHOD(Twister);
		ADD_METHOD(HoldRolls);
		ADD_METHOD(NoJumps);
		ADD_METHOD(NoHands);
		ADD_METHOD(NoLifts);
		ADD_METHOD(NoFakes);
		ADD_METHOD(NoQuads);
		ADD_METHOD(NoStretch);
		ADD_METHOD(MuteOnError);
		ADD_METHOD(HoldReleases);
		// ADD_METHOD(PracticeMode); -- To Restrict theme access to practice
		// mode
		ADD_METHOD(UsingPractice);

		ADD_METHOD(NoteSkin);
		ADD_METHOD(FailSetting);
		ADD_METHOD(MinTNSToHideNotes);

		// Speed
		ADD_METHOD(CMod);
		ADD_METHOD(XMod);
		ADD_METHOD(MMod);

		ADD_METHOD(Overhead);
		ADD_METHOD(Incoming);
		ADD_METHOD(Space);
		ADD_METHOD(Hallway);
		ADD_METHOD(Distant);

		ADD_METHOD(UsingReverse);
		ADD_METHOD(GetReversePercentForColumn);
		ADD_METHOD(GetStepAttacks);
		ADD_METHOD(ContainsTransformOrTurn);
		ADD_METHOD(GetInvalidatingMods);

		ADD_METHOD(FromString);
	}
};

LUA_REGISTER_CLASS(PlayerOptions)
// lua end

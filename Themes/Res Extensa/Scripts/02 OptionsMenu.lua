function getPlayerOptionsList(itemSet)
	-- 7k plays by LR2 rules: judge rank and gauge replace judge and life
	local rules = "Judge,Life,Fail"
	if hideMSD() then
		-- the judge rank can be picked on charts with their own #RANK too:
		-- the gauge still plays on the chart's (see ScreenGameplay.cpp)
		rules = "JudgeRank,Gauge,Fail"
	end
	-- multiplayer no fail is a room setting now (the owner's /nofail), not a
	-- player option (user asked 2026-12-15)
	local Items = {
		["Main"] = "Speed,RateList,NoteSk,RS,PRAC,CG,ScrollDir,Center,Persp,BG,SF,Background," .. rules .. ",Assist,Score",
		["Theme"] = "LC,CBHL,JT,CT,DP,DM,TT,TG,TTM,JC,EB,EBC,PI,PBS,FBP,FB,MB,LEADB,NPS",
		["Effect"] = "Persp,App,GHO,SHO,Acc,Hide,Effect1,Effect2,Scroll,Turn,Insert,R1,R2,Holds,Mines,HoldReleases"
	}
	-- 7k: one pacemaker for the goal tracker and the ECFN score graph
	-- (Scripts/BMSPacemaker.lua) instead of Tracker Goal / Tracker Mode
	if hideMSD() then
		Items["Theme"] = Items["Theme"]:gsub("TT,TG,TTM,", "TT,PMG,PMT,PMR,PMP,")
		-- judgment pictures from JudgmentSkins/, picked like a noteskin
		Items["Main"] = Items["Main"]:gsub("NoteSk,", "NoteSk,JS,CSK,")
	end
	-- 7k (all BMS key modes): the combo as Etterna or BMS style
	if hideMSD() then
		Items["Theme"] = Items["Theme"]:gsub("CT,", "CT,CS,")
	end
	-- DP / 10K: judgment and combo per side
	if isBMSDoubleStyle ~= nil and isBMSDoubleStyle(GAMESTATE:GetCurrentStyle()) then
		Items["Theme"] = Items["Theme"]:gsub("CT,", "CT,SJ,")
	end
	return Items[itemSet] .. ",NextScr"
end

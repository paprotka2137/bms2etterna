-- 7k: the decide screen between the song select and gameplay. It is one part
-- of the way from song select into the song: BGAnimations/_rxsongstart.lua.
if not hideMSD() or not RXFlow or not RXFlow.run then
	return Def.ActorFrame {}
end
-- the screen sets up its decorations frame itself, the scaling sits inside it
return Def.ActorFrame {LoadActor("../_rxsongstart", "decide")}

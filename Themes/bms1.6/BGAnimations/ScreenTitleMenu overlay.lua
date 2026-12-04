local t = Def.ActorFrame {}

t[#t+1] = LoadActor(THEME:GetPathG("", "_crashUploadOptIn"))

-- new res extensa release on GitHub: offer it (once per game start)
t[#t + 1] = LoadActor("_bmsUpdate")

-- an installed theme or noteskin has an update on the site: a note that opens Updates & Addons
t[#t + 1] = LoadActor("_bmsAddonsNote")

t[#t + 1] = LoadActor("_cursor")
return t

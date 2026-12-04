-- Updates & Addons (BGAnimations/ScreenBMSAddons overlay.lua): themes and
-- noteskins from the site's addons.json (written by tools/addons/addons.py),
-- installed or updated in game with the updater's download and unzip
-- (DLMAN:BMSUpdateDownload / BMSUpdateInstallFiles, which only write into
-- Themes, NoteSkins, Data, Assets and Scripts).
--
-- Every addon zip carries <folder>/addon.json {"id", "version", "updated"}:
-- that's how the game knows which version is installed. A folder without it
-- came from an older zip or with the game itself: "version unknown".
-- "builtin" addons (the Res Extensa theme and noteskin) come with the game
-- and are only offered when this program is at least their "build".

BMSAddons = BMSAddons or {}
local A = BMSAddons

A.STAMP = "addon.json"
A.DIR = "/Cache/Update/addons/"
A.REPO_API = "https://api.github.com/repos/paprotka2137/bms2etterna/releases/latest"

-- the site: the ranking's address when it's one the program allows for addons
-- (BMSUpdateURLAllowed in DownloadManager.cpp), res-extensa.party otherwise
function A.site()
	local url = (PREFSMAN:GetPreference("BMSRankingURL") or ""):gsub("/+$", "")
	if url == "https://bms7k-ranking.bms2etterna.workers.dev" or url == "https://www.res-extensa.party" then
		return url
	end
	return "https://res-extensa.party"
end

local function readFile(path)
	local str
	local f = RageFileUtil.CreateRageFile()
	if f:Open(path, 1) then
		str = f:Read()
		f:Close()
	end
	f:destroy()
	return str
end
A.readFile = readFile

-- "v0.1.2" -> {0, 1, 2}
local function parts(v)
	local t = {}
	for n in tostring(v or ""):gmatch("%d+") do
		t[#t + 1] = tonumber(n)
	end
	return t
end
function A.newer(a, b)
	local x, y = parts(a), parts(b)
	for i = 1, math.max(#x, #y) do
		local p, q = x[i] or 0, y[i] or 0
		if p ~= q then
			return p > q
		end
	end
	return false
end

local function json(str)
	local ok, v = pcall(BMSRanking.json, str or "")
	return ok and type(v) == "table" and v or nil
end

-- what is in the game folder for an addon: nil (not there), {} (there, no
-- version) or the addon.json table
function A.installed(a)
	local dir = "/" .. a.folder .. "/"
	local st = readFile(dir .. A.STAMP)
	if st then
		return json(st) or {}
	end
	-- a theme has ThemeInfo.ini or metrics.ini, a noteskin NoteSkin.lua
	for _, f in ipairs({ "NoteSkin.lua", "metrics.ini", "ThemeInfo.ini" }) do
		if FILEMAN:DoesFileExist(dir .. f) then
			return {}
		end
	end
	return nil
end

-- state: "new" (not installed), "ok" (up to date), "update", "unknown"
-- (installed without a version), "local" (newer than the site's),
-- "needsgame" (builtin, this program is too old)
function A.status(a)
	local have = A.installed(a)
	a.have = have
	if a.builtin and a.build and A.newer(a.build, ProductVersion()) then
		return "needsgame"
	end
	if have == nil then
		return "new"
	elseif have.version == nil then
		return "unknown"
	elseif have.version == a.version then
		return "ok"
	elseif (have.updated or "") > (a.updated or "") then
		return "local"
	end
	return "update"
end

-- cb(list or nil, error text)
function A.fetch(cb)
	if not DLMAN.BMSUpdateGet or not DLMAN.BMSAddonsFromSite then
		cb(nil, "This game program can't download addons yet: update the game first.", "needsgame")
		return
	end
	DLMAN:BMSUpdateGet(A.site() .. "/addons.json", function(status, body)
		if status ~= 200 or not body then
			cb(nil, "The site didn't answer (" .. tostring(status) .. ").")
			return
		end
		local m = json(body)
		if not m or type(m.addons) ~= "table" then
			cb(nil, "The site's addon list couldn't be read.")
			return
		end
		local list = {}
		for _, a in ipairs(m.addons) do
			if type(a) == "table" and a.id and a.file and a.folder then
				a.status = A.status(a)
				list[#list + 1] = a
			end
		end
		cb(list)
	end)
end

-- addons with an update waiting (for the title menu's note)
function A.updates(list)
	local n = 0
	for _, a in ipairs(list or {}) do
		if a.status == "update" then
			n = n + 1
		end
	end
	return n
end

local function hex(s)
	s = s or ""
	if #s == 64 and s:match("^%x+$") then
		return s:lower()
	end
	return (s:gsub(".", function(c)
		return string.format("%02x", c:byte())
	end))
end

-- downloads and unpacks one addon: done(ok, message)
function A.install(a, done)
	local path = A.DIR .. a.file
	local url = A.site() .. "/addons/" .. a.file
	A.log("downloading " .. url)
	DLMAN:BMSUpdateDownload(url, path, function(status)
		if status ~= 200 then
			A.log(a.id .. ": download failed " .. tostring(status))
			done(false, "download failed (" .. tostring(status) .. ")")
			return
		end
		if a.sha256 and CRYPTMAN and CRYPTMAN.SHA256File then
			local got = hex(CRYPTMAN:SHA256File(path))
			if got ~= a.sha256 then
				A.log(a.id .. ": checksum " .. got .. " is not " .. a.sha256)
				done(false, "the download is damaged, try again")
				return
			end
		end
		local written, bad = DLMAN:BMSUpdateInstallFiles(path)
		A.log(a.id .. ": " .. tostring(written) .. " files written, " .. tostring(bad) .. " failed")
		if written == nil then
			done(false, "the zip couldn't be opened")
		elseif bad > 0 then
			done(false, bad .. " of " .. (written + bad) .. " files couldn't be written")
		else
			done(true)
		end
	end)
end

-- the same log as the game updater, so one file tells what happened
function A.log(msg)
	local LOG = "/Logs/update.log"
	local old = readFile(LOG) or ""
	if #old > 200000 then
		old = old:sub(-100000)
	end
	local f = RageFileUtil.CreateRageFile()
	if f:Open(LOG, 2) then
		f:Write(old .. "[addons " .. os.date("%Y-%m-%d %H:%M:%S") .. "] " .. msg .. "\n")
		f:Close()
	end
	f:destroy()
end

-- the updater script restarts the game when it gets no package
function A.restart()
	local dir = THEME:GetCurrentThemeDirectory()
	if dir:sub(1, 1) ~= "/" then
		dir = "/" .. dir
	end
	if dir:sub(-1) ~= "/" then
		dir = dir .. "/"
	end
	local name = DLMAN:BMSUpdatePlatform() == "windows" and "update.bat" or "update.sh"
	-- a theme without its own Updater uses Res Extensa's
	local script = dir .. "Updater/" .. name
	if not FILEMAN:DoesFileExist(script) then
		script = "/Themes/Res Extensa/Updater/" .. name
	end
	A.log("restarting with " .. script)
	return DLMAN:BMSUpdateLaunch(script, nil)
end

-- the game update: the title menu's updater dialog checks again
function A.openGameUpdate()
	BMSUpdateChecked = false
	local f = RageFileUtil.CreateRageFile()
	if f:Open("/Save/BMSUpdate_skip.txt", 2) then
		f:Write("")
		f:Close()
	end
	f:destroy()
	SCREENMAN:SetNewScreen("ScreenTitleMenu")
end

-- cb(newest release version or nil)
function A.latestGame(cb)
	if not DLMAN.BMSUpdateGet then
		cb(nil)
		return
	end
	DLMAN:BMSUpdateGet(A.REPO_API, function(status, body)
		local v = status == 200 and body and body:match('"tag_name"%s*:%s*"([^"]*)"')
		cb(v and (v:gsub("^[vV]", "")) or nil)
	end)
end

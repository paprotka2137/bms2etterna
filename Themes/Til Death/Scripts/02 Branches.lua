function SMOnlineScreen() -- used for various SMOnline-enabled screens:
	if not IsNetSMOnline() then
		return "ScreenSelectMusic"
	end
	if not IsSMOnlineLoggedIn() then
		return "ScreenSMOnlineLogin"
	end
	return "ScreenNetRoom"
end
Branch.StartGame = function()
	multiplayer = false
	-- no songs yet (a fresh install): our pack downloader, not Etterna's bundles
	if SONGMAN:GetNumSongs() == 0 and SONGMAN:GetNumAdditionalSongs() == 0 and #DLMAN:GetDownloads() == 0 then
		return "ScreenPackDownloader"
	end
	if PROFILEMAN:GetNumLocalProfiles() >= 2 then
		return "ScreenSelectProfile"
	else
		return "ScreenProfileLoad"
	end
end
Branch.MultiScreen = function()
	-- not connected yet: try the last server (by default this build's own one)
	-- once per session, the address prompt only shows when that fails.
	-- metrics.ini reads this while building the title menu, so no retry loop
	if not IsNetSMOnline() and not BMSMultiConnectTried then
		BMSMultiConnectTried = true
		ConnectToServer("")
	end
	if IsNetSMOnline() then
		if not IsSMOnlineLoggedIn() then
			return "ScreenNetSelectProfile"
		else
			return "ScreenNetSelectProfile" --return "ScreenNetRoom" 	-- cant do this, we need to select a local profile even
		end																-- if logged into smo -mina
	else
		return "ScreenNetworkOptions"
	end
end
Branch.OptionsEdit = function()
	-- Similar to above, don't let anyone in here with 0 songs.
	if SONGMAN:GetNumSongs() == 0 and SONGMAN:GetNumAdditionalSongs() == 0 then
		return "ScreenPackDownloader"
	end
	return "ScreenOptionsEdit"
end
Branch.AfterSelectStyle = function()
	if IsNetConnected() then
		GAMESTATE:ApplyGameCommand("playmode,regular")
	end
	return "ScreenProfileLoad"
end
Branch.AfterSelectProfile = function()
	return "ScreenSelectMusic"
end

Branch.LeavePackDownloader = function()
	-- still no songs (first run, nothing downloaded or still downloading):
	-- back to the title menu, Start comes here again until there are songs
	if SONGMAN:GetNumSongs() == 0 and SONGMAN:GetNumAdditionalSongs() == 0 then
		return "ScreenTitleMenu"
	end
	if PROFILEMAN:GetProfile(1):GetDisplayName() == "" then	-- this is suuuuper hacky and will mess with people using "" as display names, but they're idiots anyway -mina
		return "ScreenTitleMenu"
	end
	if IsSMOnlineLoggedIn(PLAYER_1) then
		return "ScreenNetSelectMusic"
	end
	return "ScreenSelectMusic"
end

Branch.LeaveAssets = function()
	if IsSMOnlineLoggedIn(PLAYER_1) then
		if NSMAN:GetCurrentRoomName() then
			return "ScreenNetSelectMusic"
		else
			return "ScreenNetRoom"
		end
	end
	return "ScreenSelectMusic"
end

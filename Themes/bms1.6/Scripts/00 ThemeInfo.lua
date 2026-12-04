-- theme identification file

themeInfo = {
	Name = "bms1.6",
	-- follows the game files version (Themes/_fallback/Scripts/00 ResExtensaVersion.lua),
	-- so a release never leaves it behind
	Version = ResExtensaVersion or "0.2.4",
	Date = "20261203"
}

function getThemeName()
	return themeInfo["Name"]
end

function getThemeVersion()
	return themeInfo["Version"]
end

function getThemeDate()
	return themeInfo["Date"]
end

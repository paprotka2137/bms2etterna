local keymode
local allowedCustomization
local usingReverse

MovableValues = {}

local function loadValuesTable()
	allowedCustomization = playerConfig:get_data(pn_to_profile_slot(PLAYER_1)).CustomizeGameplay
	usingReverse = GAMESTATE:GetPlayerState():GetCurrentPlayerOptions():UsingReverse()
	MovableValues.JudgeX = playerConfig:get_data(pn_to_profile_slot(PLAYER_1)).GameplayXYCoordinates[keymode].JudgeX
	MovableValues.JudgeY = playerConfig:get_data(pn_to_profile_slot(PLAYER_1)).GameplayXYCoordinates[keymode].JudgeY
	MovableValues.JudgeZoom = playerConfig:get_data(pn_to_profile_slot(PLAYER_1)).GameplaySizes[keymode].JudgeZoom
	MovableValues.ComboX = playerConfig:get_data(pn_to_profile_slot(PLAYER_1)).GameplayXYCoordinates[keymode].ComboX
	MovableValues.ComboY = playerConfig:get_data(pn_to_profile_slot(PLAYER_1)).GameplayXYCoordinates[keymode].ComboY
	MovableValues.ComboZoom = playerConfig:get_data(pn_to_profile_slot(PLAYER_1)).GameplaySizes[keymode].ComboZoom
	MovableValues.ErrorBarX = playerConfig:get_data(pn_to_profile_slot(PLAYER_1)).GameplayXYCoordinates[keymode].ErrorBarX
	MovableValues.ErrorBarY = playerConfig:get_data(pn_to_profile_slot(PLAYER_1)).GameplayXYCoordinates[keymode].ErrorBarY
	MovableValues.ErrorBarWidth = playerConfig:get_data(pn_to_profile_slot(PLAYER_1)).GameplaySizes[keymode].ErrorBarWidth
	MovableValues.ErrorBarHeight = playerConfig:get_data(pn_to_profile_slot(PLAYER_1)).GameplaySizes[keymode].ErrorBarHeight
	MovableValues.TargetTrackerX = playerConfig:get_data(pn_to_profile_slot(PLAYER_1)).GameplayXYCoordinates[keymode].TargetTrackerX
	MovableValues.TargetTrackerY = playerConfig:get_data(pn_to_profile_slot(PLAYER_1)).GameplayXYCoordinates[keymode].TargetTrackerY
	MovableValues.TargetTrackerZoom = playerConfig:get_data(pn_to_profile_slot(PLAYER_1)).GameplaySizes[keymode].TargetTrackerZoom
	MovableValues.FullProgressBarX = playerConfig:get_data(pn_to_profile_slot(PLAYER_1)).GameplayXYCoordinates[keymode].FullProgressBarX
	MovableValues.FullProgressBarY = playerConfig:get_data(pn_to_profile_slot(PLAYER_1)).GameplayXYCoordinates[keymode].FullProgressBarY
	MovableValues.FullProgressBarWidth = playerConfig:get_data(pn_to_profile_slot(PLAYER_1)).GameplaySizes[keymode].FullProgressBarWidth
	MovableValues.FullProgressBarHeight = playerConfig:get_data(pn_to_profile_slot(PLAYER_1)).GameplaySizes[keymode].FullProgressBarHeight
	MovableValues.MiniProgressBarX = playerConfig:get_data(pn_to_profile_slot(PLAYER_1)).GameplayXYCoordinates[keymode].MiniProgressBarX
	MovableValues.MiniProgressBarY = playerConfig:get_data(pn_to_profile_slot(PLAYER_1)).GameplayXYCoordinates[keymode].MiniProgressBarY
	MovableValues.DisplayPercentX = playerConfig:get_data(pn_to_profile_slot(PLAYER_1)).GameplayXYCoordinates[keymode].DisplayPercentX
	MovableValues.DisplayPercentY = playerConfig:get_data(pn_to_profile_slot(PLAYER_1)).GameplayXYCoordinates[keymode].DisplayPercentY
	MovableValues.DisplayPercentZoom = playerConfig:get_data(pn_to_profile_slot(PLAYER_1)).GameplaySizes[keymode].DisplayPercentZoom
	MovableValues.DisplayMeanX = playerConfig:get_data(pn_to_profile_slot(PLAYER_1)).GameplayXYCoordinates[keymode].DisplayMeanX
	MovableValues.DisplayMeanY = playerConfig:get_data(pn_to_profile_slot(PLAYER_1)).GameplayXYCoordinates[keymode].DisplayMeanY
	MovableValues.DisplayMeanZoom = playerConfig:get_data(pn_to_profile_slot(PLAYER_1)).GameplaySizes[keymode].DisplayMeanZoom
	MovableValues.NotefieldX = playerConfig:get_data(pn_to_profile_slot(PLAYER_1)).GameplayXYCoordinates[keymode].NotefieldX
	MovableValues.NotefieldY = playerConfig:get_data(pn_to_profile_slot(PLAYER_1)).GameplayXYCoordinates[keymode].NotefieldY
	MovableValues.NotefieldWidth = playerConfig:get_data(pn_to_profile_slot(PLAYER_1)).GameplaySizes[keymode].NotefieldWidth
	MovableValues.NotefieldHeight = playerConfig:get_data(pn_to_profile_slot(PLAYER_1)).GameplaySizes[keymode].NotefieldHeight
	MovableValues.NotefieldSpacing = playerConfig:get_data(pn_to_profile_slot(PLAYER_1)).GameplaySizes[keymode].NotefieldSpacing
	-- DP / 10K: gap between the 1P and 2P halves, pixels (see NotefieldLayout)
	MovableValues.NotefieldGap = playerConfig:get_data(pn_to_profile_slot(PLAYER_1)).GameplaySizes[keymode].NotefieldGap or 0
	-- the notes' own size, on top of the notefield's (see NotefieldApplyNoteSize)
	MovableValues.NotefieldNoteWidth = playerConfig:get_data(pn_to_profile_slot(PLAYER_1)).GameplaySizes[keymode].NotefieldNoteWidth or 1
	MovableValues.NotefieldNoteHeight = playerConfig:get_data(pn_to_profile_slot(PLAYER_1)).GameplaySizes[keymode].NotefieldNoteHeight or 1
	MovableValues.JudgeCounterX = playerConfig:get_data(pn_to_profile_slot(PLAYER_1)).GameplayXYCoordinates[keymode].JudgeCounterX
	MovableValues.JudgeCounterY = playerConfig:get_data(pn_to_profile_slot(PLAYER_1)).GameplayXYCoordinates[keymode].JudgeCounterY
	MovableValues.ReplayButtonsX = playerConfig:get_data(pn_to_profile_slot(PLAYER_1)).GameplayXYCoordinates[keymode].ReplayButtonsX
	MovableValues.ReplayButtonsY = playerConfig:get_data(pn_to_profile_slot(PLAYER_1)).GameplayXYCoordinates[keymode].ReplayButtonsY
	MovableValues.ReplayButtonsSpacing = playerConfig:get_data(pn_to_profile_slot(PLAYER_1)).GameplaySizes[keymode].ReplayButtonsSpacing
	MovableValues.ReplayButtonsZoom = playerConfig:get_data(pn_to_profile_slot(PLAYER_1)).GameplaySizes[keymode].ReplayButtonsZoom
	MovableValues.NPSGraphX = playerConfig:get_data(pn_to_profile_slot(PLAYER_1)).GameplayXYCoordinates[keymode].NPSGraphX
	MovableValues.NPSGraphY = playerConfig:get_data(pn_to_profile_slot(PLAYER_1)).GameplayXYCoordinates[keymode].NPSGraphY
	MovableValues.NPSGraphWidth = playerConfig:get_data(pn_to_profile_slot(PLAYER_1)).GameplaySizes[keymode].NPSGraphWidth
	MovableValues.NPSGraphHeight = playerConfig:get_data(pn_to_profile_slot(PLAYER_1)).GameplaySizes[keymode].NPSGraphHeight
	MovableValues.NPSDisplayX = playerConfig:get_data(pn_to_profile_slot(PLAYER_1)).GameplayXYCoordinates[keymode].NPSDisplayX
	MovableValues.NPSDisplayY = playerConfig:get_data(pn_to_profile_slot(PLAYER_1)).GameplayXYCoordinates[keymode].NPSDisplayY
	MovableValues.NPSDisplayZoom = playerConfig:get_data(pn_to_profile_slot(PLAYER_1)).GameplaySizes[keymode].NPSDisplayZoom
	MovableValues.LeaderboardX = playerConfig:get_data(pn_to_profile_slot(PLAYER_1)).GameplayXYCoordinates[keymode].LeaderboardX
	MovableValues.LeaderboardY = playerConfig:get_data(pn_to_profile_slot(PLAYER_1)).GameplayXYCoordinates[keymode].LeaderboardY
	MovableValues.LeaderboardSpacing = playerConfig:get_data(pn_to_profile_slot(PLAYER_1)).GameplaySizes[keymode].LeaderboardSpacing
	MovableValues.LeaderboardWidth = playerConfig:get_data(pn_to_profile_slot(PLAYER_1)).GameplaySizes[keymode].LeaderboardWidth
	MovableValues.LeaderboardHeight = playerConfig:get_data(pn_to_profile_slot(PLAYER_1)).GameplaySizes[keymode].LeaderboardHeight
	MovableValues.LifeP1X = playerConfig:get_data(pn_to_profile_slot(PLAYER_1)).GameplayXYCoordinates[keymode].LifeP1X
	MovableValues.LifeP1Y = playerConfig:get_data(pn_to_profile_slot(PLAYER_1)).GameplayXYCoordinates[keymode].LifeP1Y
	MovableValues.LifeP1Rotation = playerConfig:get_data(pn_to_profile_slot(PLAYER_1)).GameplayXYCoordinates[keymode].LifeP1Rotation
	MovableValues.LifeP1Width = playerConfig:get_data(pn_to_profile_slot(PLAYER_1)).GameplaySizes[keymode].LifeP1Width
	MovableValues.LifeP1Height = playerConfig:get_data(pn_to_profile_slot(PLAYER_1)).GameplaySizes[keymode].LifeP1Height
	MovableValues.PracticeCDGraphX = playerConfig:get_data(pn_to_profile_slot(PLAYER_1)).GameplayXYCoordinates[keymode].PracticeCDGraphX
	MovableValues.PracticeCDGraphY = playerConfig:get_data(pn_to_profile_slot(PLAYER_1)).GameplayXYCoordinates[keymode].PracticeCDGraphY
	MovableValues.PracticeCDGraphHeight = playerConfig:get_data(pn_to_profile_slot(PLAYER_1)).GameplaySizes[keymode].PracticeCDGraphHeight
	MovableValues.PracticeCDGraphWidth = playerConfig:get_data(pn_to_profile_slot(PLAYER_1)).GameplaySizes[keymode].PracticeCDGraphWidth
	MovableValues.BPMTextX = playerConfig:get_data(pn_to_profile_slot(PLAYER_1)).GameplayXYCoordinates[keymode].BPMTextX
	MovableValues.BPMTextY = playerConfig:get_data(pn_to_profile_slot(PLAYER_1)).GameplayXYCoordinates[keymode].BPMTextY
	MovableValues.BPMTextZoom = playerConfig:get_data(pn_to_profile_slot(PLAYER_1)).GameplaySizes[keymode].BPMTextZoom
	MovableValues.MusicRateX = playerConfig:get_data(pn_to_profile_slot(PLAYER_1)).GameplayXYCoordinates[keymode].MusicRateX
	MovableValues.MusicRateY = playerConfig:get_data(pn_to_profile_slot(PLAYER_1)).GameplayXYCoordinates[keymode].MusicRateY
	MovableValues.MusicRateZoom = playerConfig:get_data(pn_to_profile_slot(PLAYER_1)).GameplaySizes[keymode].MusicRateZoom
	MovableValues.LaneOrderX = playerConfig:get_data(pn_to_profile_slot(PLAYER_1)).GameplayXYCoordinates[keymode].LaneOrderX
	MovableValues.LaneOrderY = playerConfig:get_data(pn_to_profile_slot(PLAYER_1)).GameplayXYCoordinates[keymode].LaneOrderY
	MovableValues.PacemakerX = playerConfig:get_data(pn_to_profile_slot(PLAYER_1)).GameplayXYCoordinates[keymode].PacemakerX
	MovableValues.PacemakerY = playerConfig:get_data(pn_to_profile_slot(PLAYER_1)).GameplayXYCoordinates[keymode].PacemakerY
	MovableValues.LaneOrderZoom = playerConfig:get_data(pn_to_profile_slot(PLAYER_1)).GameplaySizes[keymode].LaneOrderZoom
	MovableValues.PacemakerZoom = playerConfig:get_data(pn_to_profile_slot(PLAYER_1)).GameplaySizes[keymode].PacemakerZoom
	MovableValues.O2JamPillsX = playerConfig:get_data(pn_to_profile_slot(PLAYER_1)).GameplayXYCoordinates[keymode].O2JamPillsX
	MovableValues.O2JamPillsY = playerConfig:get_data(pn_to_profile_slot(PLAYER_1)).GameplayXYCoordinates[keymode].O2JamPillsY
	MovableValues.O2JamPillsZoom = playerConfig:get_data(pn_to_profile_slot(PLAYER_1)).GameplaySizes[keymode].O2JamPillsZoom
end

function unsetMovableKeymode()
	MovableValues = {}
end

function setMovableKeymode(key)
	keymode = key
	loadValuesTable()
end

local Round = notShit.round
local Floor = notShit.floor
local queuecommand = Actor.queuecommand
local playcommand = Actor.queuecommand
local settext = BitmapText.settext

local propsFunctions = {
	X = Actor.x,
	Y = Actor.y,
	Zoom = Actor.zoom,
	Height = Actor.zoomtoheight,
	Width = Actor.zoomtowidth,
	AddX = Actor.addx,
	AddY = Actor.addy,
	Rotation = Actor.rotationz,
}

Movable = {
	message = {},
	current = "None",
	pressed = false,
	-- 7k: O2Jam pills (only in O2Jam play): position on g, size on \
	DeviceButton_g = {
		name = "O2JamPills",
		textHeader = "O2Jam Pills Position:",
		element = {},
		properties = {"X", "Y"},
		elementTree = "GameplayXYCoordinates",
		DeviceButton_up = {
			property = "Y",
			inc = -3
		},
		DeviceButton_down = {
			property = "Y",
			inc = 3
		},
		DeviceButton_left = {
			property = "X",
			inc = -3
		},
		DeviceButton_right = {
			property = "X",
			inc = 3
		}
	},
	DeviceButton_backslash = {
		name = "O2JamPills",
		textHeader = "O2Jam Pills Size:",
		element = {},
		properties = {"Zoom"},
		elementTree = "GameplaySizes",
		DeviceButton_up = {
			property = "Zoom",
			inc = 0.05
		},
		DeviceButton_down = {
			property = "Zoom",
			inc = -0.05
		}
	},
	DeviceButton_1 = {
		name = "Judge",
		textHeader = "Judgment Label Position:",
		element = {},
		children = {"Judgment", "Border"},
		properties = {"X", "Y"},
		propertyOffsets = nil,	-- manual offsets for stuff hardcoded to be relative to center and maybe other things (init in wifejudgmentspotting)
		elementTree = "GameplayXYCoordinates",
		DeviceButton_up = {
			property = "Y",
			inc = -5
		},
		DeviceButton_down = {
			property = "Y",
			inc = 5
		},
		DeviceButton_left = {
			property = "X",
			inc = -5
		},
		DeviceButton_right = {
			property = "X",
			inc = 5
		}
	},
	DeviceButton_2 = {	-- note: there's almost certainly an update function associated with this that is doing things we aren't aware of
		name = "Judge",
		textHeader = "Judgment Label Size:",
		element = {},
		children = {"Judgment"},
		properties = {"Zoom"},
		elementTree = "GameplaySizes",
		noBorder = true,
		DeviceButton_up = {
			property = "Zoom",
			inc = 0.01
		},
		DeviceButton_down = {
			property = "Zoom",
			inc = -0.01
		}
	},
	DeviceButton_3 = {
		name = "Combo",
		textHeader = "Combo Position:",
		element = {},
		children = {"Label", "Number", "Border"},
		properties = {"X", "Y"},
		propertyOffsets = nil,
		elementTree = "GameplayXYCoordinates",
		DeviceButton_up = {
			property = "Y",
			inc = -5
		},
		DeviceButton_down = {
			property = "Y",
			inc = 5
		},
		DeviceButton_left = {
			property = "X",
			inc = -5
		},
		DeviceButton_right = {
			property = "X",
			inc = 5
		}
	},
	DeviceButton_4 = {	-- combo and label are 2 text objects, 1 right aligned and 1 left, this makes border resizing desync from the text sometimes
		name = "Combo",	-- i really dont want to deal with this right now -mina
		textHeader = "Combo Size:",
		element = {},
		children = {"Label", "Number"},
		properties = {"Zoom"},
		elementTree = "GameplaySizes",
		noBorder = true,
		DeviceButton_up = {
			property = "Zoom",
			inc = 0.01
		},
		DeviceButton_down = {
			property = "Zoom",
			inc = -0.01
		}
	},
	DeviceButton_5 = {
		name = "ErrorBar",
		textHeader = "Error Bar Position:",
		element = {}, -- initialized later
		properties = {"X", "Y"},
		children = {"Center", "WeightedBar", "Border"},
		elementTree = "GameplayXYCoordinates",
		DeviceButton_up = {
			property = "Y",
			inc = -5
		},
		DeviceButton_down = {
			property = "Y",
			inc = 5
		},
		DeviceButton_left = {
			property = "X",
			inc = -5
		},
		DeviceButton_right = {
			property = "X",
			inc = 5
		}
	},
	DeviceButton_6 = {
		name = "ErrorBar",
		textHeader = "Error Bar Size:",
		element = {},
		properties = {"Width", "Height"},
		children = {"Center", "WeightedBar"},
		elementTree = "GameplaySizes",
		DeviceButton_up = {
			property = "Height",
			inc = 1
		},
		DeviceButton_down = {
			property = "Height",
			inc = -1
		},
		DeviceButton_left = {
			property = "Width",
			inc = -10
		},
		DeviceButton_right = {
			property = "Width",
			inc = 10
		}
	},
	DeviceButton_7 = {
		name = "TargetTracker",
		textHeader = "Goal Tracker Position:",
		element = {},
		properties = {"X", "Y"},
		-- no children so the changes are applied to the element itself
		elementTree = "GameplayXYCoordinates",
		DeviceButton_up = {
			property = "Y",
			inc = -5
		},
		DeviceButton_down = {
			property = "Y",
			inc = 5
		},
		DeviceButton_left = {
			property = "X",
			inc = -5
		},
		DeviceButton_right = {
			property = "X",
			inc = 5
		}
	},
	DeviceButton_8 = {
		name = "TargetTracker",
		textHeader = "Goal Tracker Size:",
		element = {},
		properties = {"Zoom"},
		elementTree = "GameplaySizes",
		DeviceButton_up = {
			property = "Zoom",
			inc = 0.01
		},
		DeviceButton_down = {
			property = "Zoom",
			inc = -0.01
		}
	},
	DeviceButton_9 = {
		name = "FullProgressBar",
		textHeader = "Full Progress Bar Position:",
		element = {},
		properties = {"X", "Y"},
		elementTree = "GameplayXYCoordinates",
		DeviceButton_up = {
			property = "Y",
			inc = -3
		},
		DeviceButton_down = {
			property = "Y",
			inc = 3
		},
		DeviceButton_left = {
			property = "X",
			inc = -5
		},
		DeviceButton_right = {
			property = "X",
			inc = 5
		}
	},
	DeviceButton_0 = {
		name = "FullProgressBar",
		textHeader = "Full Progress Bar Size:",
		element = {},
		properties = {"Width", "Height"},
		elementTree = "GameplaySizes",
		noBorder = true,
		DeviceButton_up = {
			property = "Height",
			inc = 0.1
		},
		DeviceButton_down = {
			property = "Height",
			inc = -0.1
		},
		DeviceButton_left = {
			property = "Width",
			inc = -0.01
		},
		DeviceButton_right = {
			property = "Width",
			inc = 0.01
		}
	},
	DeviceButton_q = {
		name = "MiniProgressBar",
		textHeader = "Mini Progress Bar Position:",
		element = {},
		properties = {"X", "Y"},
		elementTree = "GameplayXYCoordinates",
		DeviceButton_up = {
			property = "Y",
			inc = -5
		},
		DeviceButton_down = {
			property = "Y",
			inc = 5
		},
		DeviceButton_left = {
			property = "X",
			inc = -5
		},
		DeviceButton_right = {
			property = "X",
			inc = 5
		}
	},
	DeviceButton_w = {
		name = "DisplayPercent",
		textHeader = "Current Percent Position:",
		element = {},
		properties = {"X", "Y"},
		elementTree = "GameplayXYCoordinates",
		DeviceButton_up = {
			property = "Y",
			inc = -5
		},
		DeviceButton_down = {
			property = "Y",
			inc = 5
		},
		DeviceButton_left = {
			property = "X",
			inc = -5
		},
		DeviceButton_right = {
			property = "X",
			inc = 5
		}
	},
	DeviceButton_e = {
		name = "DisplayPercent",
		textHeader = "Current Percent Size:",
		element = {},
		properties = {"Zoom"},
		elementTree = "GameplaySizes",
		DeviceButton_up = {
			property = "Zoom",
			inc = 0.01
		},
		DeviceButton_down = {
			property = "Zoom",
			inc = -0.01
		}
	},
	DeviceButton_r = {
		name = "Notefield",
		textHeader = "Notefield Position:",
		element = {},
		properties = {"X", "Y"},
		elementTree = "GameplayXYCoordinates",
		noBorder = true,
		DeviceButton_up = {
			notefieldY = true,
			property = "AddY",
			inc = -3
		},
		DeviceButton_down = {
			notefieldY = true,
			property = "AddY",
			inc = 3
		},
		DeviceButton_left = {
			property = "AddX",
			inc = -3
		},
		DeviceButton_right = {
			property = "AddX",
			inc = 3
		}
	},
	DeviceButton_t = {
		name = "Notefield",
		textHeader = "Notefield Size:",
		element = {},
		elementList = true, -- god bless the notefield
		properties = {"Width", "Height"},
		elementTree = "GameplaySizes",
		noBorder = true,
		DeviceButton_up = {
			property = "Height",
			inc = 0.01
		},
		DeviceButton_down = {
			property = "Height",
			inc = -0.01
		},
		DeviceButton_left = {
			property = "Width",
			inc = -0.01
		},
		DeviceButton_right = {
			property = "Width",
			inc = 0.01
		}
	},
	DeviceButton_y = {
		name = "NPSDisplay",
		textHeader = "NPS Display Position:",
		element = {},
		properties = {"X", "Y"},
		elementTree = "GameplayXYCoordinates",
		DeviceButton_up = {
			property = "Y",
			inc = -5
		},
		DeviceButton_down = {
			property = "Y",
			inc = 5
		},
		DeviceButton_left = {
			property = "X",
			inc = -5
		},
		DeviceButton_right = {
			property = "X",
			inc = 5
		}
	},
	DeviceButton_u = {
		name = "NPSDisplay",
		textHeader = "NPS Display Size:",
		element = {},
		properties = {"Zoom"},
		elementTree = "GameplaySizes",
		DeviceButton_up = {
			property = "Zoom",
			inc = 0.01
		},
		DeviceButton_down = {
			property = "Zoom",
			inc = -0.01
		}
	},
	DeviceButton_i = {
		name = "NPSGraph",
		textHeader = "NPS Graph Position:",
		element = {},
		properties = {"X", "Y"},
		elementTree = "GameplayXYCoordinates",
		DeviceButton_up = {
			property = "Y",
			inc = -5
		},
		DeviceButton_down = {
			property = "Y",
			inc = 5
		},
		DeviceButton_left = {
			property = "X",
			inc = -5
		},
		DeviceButton_right = {
			property = "X",
			inc = 5
		}
	},
	DeviceButton_o = {
		name = "NPSGraph",
		textHeader = "NPS Graph Size:",
		element = {},
		properties = {"Width", "Height"},
		noBorder = true,
		elementTree = "GameplaySizes",
		DeviceButton_up = {
			property = "Height",
			inc = 0.01
		},
		DeviceButton_down = {
			property = "Height",
			inc = -0.01
		},
		DeviceButton_left = {
			property = "Width",
			inc = -0.01
		},
		DeviceButton_right = {
			property = "Width",
			inc = 0.01
		}
	},
	DeviceButton_p = {
		name = "JudgeCounter",
		textHeader = "Judge Counter Position:",
		element = {},
		properties = {"X", "Y"},
		elementTree = "GameplayXYCoordinates",
		DeviceButton_up = {
			property = "Y",
			inc = -3
		},
		DeviceButton_down = {
			property = "Y",
			inc = 3
		},
		DeviceButton_left = {
			property = "X",
			inc = -3
		},
		DeviceButton_right = {
			property = "X",
			inc = 3
		}
	},
	DeviceButton_a = {
		name = "Leaderboard",
		textHeader = "Leaderboard Position:",
		properties = {"X", "Y"},
		element = {},
		elementTree = "GameplayXYCoordinates",
		DeviceButton_up = {
			property = "Y",
			inc = -3
		},
		DeviceButton_down = {
			property = "Y",
			inc = 3
		},
		DeviceButton_left = {
			property = "X",
			inc = -3
		},
		DeviceButton_right = {
			property = "X",
			inc = 3
		}
	},
	DeviceButton_s = {
		name = "Leaderboard",
		textHeader = "Leaderboard Size:",
		properties = {"Width", "Height"},
		element = {},
		elementTree = "GameplaySizes",
		noBorder = true,
		DeviceButton_up = {
			property = "Height",
			inc = 0.01
		},
		DeviceButton_down = {
			property = "Height",
			inc = -0.01
		},
		DeviceButton_left = {
			property = "Width",
			inc = -0.01
		},
		DeviceButton_right = {
			property = "Width",
			inc = 0.01
		}
	},
	DeviceButton_d = {
		name = "Leaderboard",
		textHeader = "Leaderboard Spacing:",
		properties = {"Spacing"},
		elementTree = "GameplaySizes",
		DeviceButton_up = {
			arbitraryInc = true,
			property = "Spacing",
			inc = -0.3
		},
		DeviceButton_down = {
			arbitraryInc = true,
			property = "Spacing",
			inc = 0.3
		},
	},
	DeviceButton_f = {
		name = "ReplayButtons",
		textHeader = "Replay Buttons Position:",
		element = {},
		properties = {"X", "Y"},
		elementTree = "GameplayXYCoordinates",
		condition = false,
		DeviceButton_up = {
			property = "Y",
			inc = -3
		},
		DeviceButton_down = {
			property = "Y",
			inc = 3
		},
		DeviceButton_left = {
			property = "X",
			inc = -3
		},
		DeviceButton_right = {
			property = "X",
			inc = 3
		}
	},--[[
	DeviceButton_g = {
		name = "ReplayButtons",
		textHeader = "Replay Buttons Size:",
		element = {},
		noBorder = true,
		properties = {"Zoom"},
		elementTree = "GameplaySizes",
		condition = false,
		DeviceButton_up = {
			property = "Zoom",
			inc = 0.01
		},
		DeviceButton_down = {
			property = "Zoom",
			inc = -0.01
		}
	},]]
	DeviceButton_h = {
		name = "ReplayButtons",
		textHeader = "Replay Buttons Spacing:",
		properties = {"Spacing"},
		elementTree = "GameplaySizes",
		condition = false,
		DeviceButton_up = {
			arbitraryInc = true,
			property = "Spacing",
			inc = -0.5
		},
		DeviceButton_down = {
			arbitraryInc = true,
			property = "Spacing",
			inc = 0.5
		},
	},
	DeviceButton_j = {
		name = "LifeP1",
		textHeader = "Lifebar Position:",
		element = {},
		properties = {"X", "Y"},
		-- propertyOffsets = {"178", "10"},
		elementTree = "GameplayXYCoordinates",
		DeviceButton_up = {
			property = "Y",
			inc = -3
		},
		DeviceButton_down = {
			property = "Y",
			inc = 3
		},
		DeviceButton_left = {
			property = "X",
			inc = -3
		},
		DeviceButton_right = {
			property = "X",
			inc = 3
		}
	},
	DeviceButton_k = {
		name = "LifeP1",
		textHeader = "Lifebar Size:",
		properties = {"Width", "Height"},
		element = {},
		elementTree = "GameplaySizes",
		noBorder = true,
		DeviceButton_up = {
			property = "Height",
			inc = 0.1
		},
		DeviceButton_down = {
			property = "Height",
			inc = -0.1
		},
		DeviceButton_left = {
			property = "Width",
			inc = -0.01
		},
		DeviceButton_right = {
			property = "Width",
			inc = 0.01
		}
	},
	DeviceButton_l = {
		name = "LifeP1",
		textHeader = "Lifebar Rotation:",
		properties = {"Rotation"},
		element = {},
		elementTree = "GameplayXYCoordinates",
		DeviceButton_up = {
			property = "Rotation",
			inc = -1
		},
		DeviceButton_down = {
			property = "Rotation",
			inc = 1
		},
	},
	DeviceButton_z = {
		name = "PracticeCDGraph",
		textHeader = "Chord Density Graph Position:",
		properties = {"X","Y"},
		element = {},
		elementTree = "GameplayXYCoordinates",
		propertyOffsets = nil,
		DeviceButton_up = {
			property = "Y",
			inc = -3
		},
		DeviceButton_down = {
			property = "Y",
			inc = 3
		},
		DeviceButton_left = {
			property = "X",
			inc = -3
		},
		DeviceButton_right = {
			property = "X",
			inc = 3
		}
	},
	--[[DeviceButton_x = {
		name = "PracticeCDGraph",
		textHeader = "Chord Density Graph Size:",
		properties = {"Width", "Height"},
		element = {},
		elementTree = "GameplaySizes",
		propertyOffsets = nil,
		DeviceButton_up = {
			property = "Height",
			inc = 0.1
		},
		DeviceButton_down = {
			property = "Height",
			inc = -0.1
		},
		DeviceButton_left = {
			property = "Width",
			inc = -0.01
		},
		DeviceButton_right = {
			property = "Width",
			inc = 0.01
		}
	},]]
	DeviceButton_x = {
		name = "BPMText",
		textHeader = "BPM Text Position:",
		element = {},
		properties = {"X", "Y"},
		elementTree = "GameplayXYCoordinates",
		DeviceButton_up = {
			property = "Y",
			inc = -5
		},
		DeviceButton_down = {
			property = "Y",
			inc = 5
		},
		DeviceButton_left = {
			property = "X",
			inc = -5
		},
		DeviceButton_right = {
			property = "X",
			inc = 5
		}
	},
	DeviceButton_c = {
		name = "BPMText",
		textHeader = "BPM Text Size:",
		element = {},
		properties = {"Zoom"},
		elementTree = "GameplaySizes",
		DeviceButton_up = {
			property = "Zoom",
			inc = 0.01
		},
		DeviceButton_down = {
			property = "Zoom",
			inc = -0.01
		}
	},
	DeviceButton_v = {
		name = "MusicRate",
		textHeader = "Music Rate Position:",
		element = {},
		properties = {"X", "Y"},
		elementTree = "GameplayXYCoordinates",
		DeviceButton_up = {
			property = "Y",
			inc = -5
		},
		DeviceButton_down = {
			property = "Y",
			inc = 5
		},
		DeviceButton_left = {
			property = "X",
			inc = -5
		},
		DeviceButton_right = {
			property = "X",
			inc = 5
		}
	},
	DeviceButton_b = {
		name = "MusicRate",
		textHeader = "Music Rate Size:",
		element = {},
		properties = {"Zoom"},
		elementTree = "GameplaySizes",
		DeviceButton_up = {
			property = "Zoom",
			inc = 0.01
		},
		DeviceButton_down = {
			property = "Zoom",
			inc = -0.01
		}
	},
	DeviceButton_n = {
		name = "Notefield",
		textHeader = "Notefield Columns:",
		properties = {"Spacing"},
		elementTree = "GameplaySizes",
		noBorder = true,
		DeviceButton_up = {
			arbitraryInc = true,
			property = "Spacing",
			inc = 1
		},
		DeviceButton_down = {
			arbitraryInc = true,
			property = "Spacing",
			inc = -1
		},
	},
	-- DP / 10K: gap between the 1P and the 2P half (key -); NotefieldApplyLayout
	-- moves the columns and turns it on
	["DeviceButton_-"] = {
		name = "Notefield",
		textHeader = "Notefield Gap:",
		properties = {"Gap"},
		elementTree = "GameplaySizes",
		noBorder = true,
		DeviceButton_up = {property = "Gap", inc = 4, min = 0},
		DeviceButton_down = {property = "Gap", inc = -4, min = 0},
	},
	-- the size of the notes, receptors and hit effects: the lanes follow the
	-- width, the scroll speed stays (key =); NotefieldApplyNoteSize draws it
	["DeviceButton_="] = {
		name = "Notefield",
		textHeader = "Note Size:",
		properties = {"NoteWidth", "NoteHeight"},
		elementTree = "GameplaySizes",
		noBorder = true,
		condition = false,
		DeviceButton_up = {property = "NoteHeight", inc = 0.01, min = 0.1},
		DeviceButton_down = {property = "NoteHeight", inc = -0.01, min = 0.1},
		DeviceButton_left = {property = "NoteWidth", inc = -0.01, min = 0.1},
		DeviceButton_right = {property = "NoteWidth", inc = 0.01, min = 0.1}
	},
	DeviceButton_m = {
		name = "DisplayMean",
		textHeader = "Current Mean Position:",
		element = {},
		properties = {"X", "Y"},
		elementTree = "GameplayXYCoordinates",
		DeviceButton_up = {
			property = "Y",
			inc = -5
		},
		DeviceButton_down = {
			property = "Y",
			inc = 5
		},
		DeviceButton_left = {
			property = "X",
			inc = -5
		},
		DeviceButton_right = {
			property = "X",
			inc = 5
		}
	},
	DeviceButton_comma = {
		name = "DisplayMean",
		textHeader = "Current Mean Size:",
		element = {},
		properties = {"Zoom"},
		elementTree = "GameplaySizes",
		DeviceButton_up = {
			property = "Zoom",
			inc = 0.01
		},
		DeviceButton_down = {
			property = "Zoom",
			inc = -0.01
		}
	},
	-- 7k: the lane order keys (RANDOM, CUSTOM...)
	DeviceButton_period = {
		name = "LaneOrder",
		textHeader = "Lane Order Position:",
		element = {},
		properties = {"X", "Y"},
		elementTree = "GameplayXYCoordinates",
		DeviceButton_up = {
			property = "Y",
			inc = -3
		},
		DeviceButton_down = {
			property = "Y",
			inc = 3
		},
		DeviceButton_left = {
			property = "X",
			inc = -3
		},
		DeviceButton_right = {
			property = "X",
			inc = 3
		}
	},
	-- 7k: lane order size (key ;)
	["DeviceButton_;"] = {
		name = "LaneOrder",
		textHeader = "Lane Order Size:",
		element = {},
		properties = {"Zoom"},
		elementTree = "GameplaySizes",
		DeviceButton_up = {
			property = "Zoom",
			inc = 0.02
		},
		DeviceButton_down = {
			property = "Zoom",
			inc = -0.02
		}
	},
	-- 7k: the ECFN score graph (pacemaker): position (key /, the engine
	-- names it "/", not "slash") and size (key ')
	["DeviceButton_'"] = {
		name = "Pacemaker",
		textHeader = "Score Graph Size:",
		element = {},
		properties = {"Zoom"},
		elementTree = "GameplaySizes",
		DeviceButton_up = {
			property = "Zoom",
			inc = 0.02
		},
		DeviceButton_down = {
			property = "Zoom",
			inc = -0.02
		}
	},
	["DeviceButton_/"] = {
		name = "Pacemaker",
		textHeader = "Score Graph Position:",
		element = {},
		properties = {"X", "Y"},
		elementTree = "GameplayXYCoordinates",
		DeviceButton_up = {
			property = "Y",
			inc = -3
		},
		DeviceButton_down = {
			property = "Y",
			inc = 3
		},
		DeviceButton_left = {
			property = "X",
			inc = -3
		},
		DeviceButton_right = {
			property = "X",
			inc = 3
		}
	}
}

-- Notefield layout (res extensa). The engine puts the columns 64 px apart
-- and the Spacing moves them further apart; on top of that:
--  * DP / 10K get a gap between the 1P and the 2P half (Customize Gameplay,
--    Notefield > Gap, saved as GameplaySizes NotefieldGap, pixels)
--  * a scratch column takes the noteskin's scratch width (noteskin metric
--    NoteDisplay::ScratchWidth, 64 in common), the columns past it move out
-- The board, lane cover, lane highlight and the things placed next to the
-- notefield take their sizes from NotefieldLayout().
local nfLayoutColumns = nil	-- the notefield's column actors
local nfLayoutApplied = {}	-- how far each column was moved so far

local function noteskinScratchWidth()
	local ok, w = pcall(function()
		local skin = GAMESTATE:GetPlayerState():GetCurrentPlayerOptions():NoteSkin()
		return NOTESKIN:GetMetricFForNoteSkin("NoteDisplay", "ScratchWidth", skin)
	end)
	if ok and type(w) == "number" and w > 0 then
		return w
	end
	return 64
end
-- the chart preview (BGAnimations/_chartpreview.lua) moves its columns too
NotefieldScratchWidth = noteskinScratchWidth

-- {cols, gap, shift[i], x[i], width[i], left, right, center, total, halves}
-- in notefield pixels (before the notefield's own zoom), x relative to its
-- middle; halves = {{left, right}, {left, right}} on double styles
function NotefieldLayout()
	local style = GAMESTATE:GetCurrentStyle()
	local cols = style:ColumnsPerPlayer()
	local mv = MovableValues or {}
	-- the lanes are as wide as the notes (Note Size), so no gaps or overlaps
	local w = (mv.NotefieldWidth or 1) * (mv.NotefieldNoteWidth or 1)
	local sp = mv.NotefieldSpacing or 0
	local double = isBMSDoubleStyle ~= nil and isBMSDoubleStyle(style)
	local gap = double and math.max(0, mv.NotefieldGap or 0) or 0
	local sw = noteskinScratchWidth()
	local hCols = math.floor(cols / 2)
	local L = {cols = cols, gap = gap, double = double, scratchWidth = sw, shift = {}, x = {}, width = {}}
	local info = {}
	for i = 1, cols do
		info[i] = style:GetColumnInfo(PLAYER_1, i) or {}
		L.shift[i] = 0
		L.width[i] = 64 * w
	end
	for i = 1, cols do
		if info[i].Name == "scratch" and sw ~= 64 then
			local d = (sw - 64) * w
			L.width[i] = sw * w
			if i <= hCols then
				for j = 1, i - 1 do
					L.shift[j] = L.shift[j] - d
				end
				L.shift[i] = L.shift[i] - d / 2
			else
				for j = i + 1, cols do
					L.shift[j] = L.shift[j] + d
				end
				L.shift[i] = L.shift[i] + d / 2
			end
		end
	end
	if gap ~= 0 then
		for i = 1, cols do
			L.shift[i] = L.shift[i] + (i <= hCols and -gap / 2 or gap / 2)
		end
	end
	for i = 1, cols do
		local xo = info[i].XOffset or (i - (cols + 1) / 2) * 64
		L.x[i] = xo * w + (i - hCols - 1) * sp + L.shift[i]
	end
	L.left = L.x[1] - L.width[1] / 2
	L.right = L.x[cols] + L.width[cols] / 2
	L.center = (L.left + L.right) / 2
	L.total = L.right - L.left
	if double then
		L.halves = {
			{left = L.left, right = L.x[hCols] + L.width[hCols] / 2},
			{left = L.x[hCols + 1] - L.width[hCols + 1] / 2, right = L.right}
		}
	end
	return L
end

-- move the column actors to the layout; with columns (gameplay start) it
-- remembers them, without (a Width / Gap change) it moves them again
function NotefieldApplyLayout(columns)
	if columns ~= nil then
		nfLayoutColumns = columns
		nfLayoutApplied = {}
		local gapEntry = Movable["DeviceButton_-"]
		if gapEntry then
			local style = GAMESTATE:GetCurrentStyle()
			gapEntry.condition = isBMSDoubleStyle ~= nil and isBMSDoubleStyle(style) or false
		end
	end
	if nfLayoutColumns == nil then
		return
	end
	local L = NotefieldLayout()
	for i, col in ipairs(nfLayoutColumns) do
		local s = L.shift[i] or 0
		local d = s - (nfLayoutApplied[i] or 0)
		if d ~= 0 then
			col:addx(d)
		end
		nfLayoutApplied[i] = s
	end
end

-- the notes' own size (Customize Gameplay, Notefield > Note Size, saved as
-- GameplaySizes NotefieldNoteWidth / NotefieldNoteHeight, 1 = the skin's).
-- The width goes to the columns' zoom, so the lanes get narrower or wider with
-- the notes (NotefieldLayout counts it in). The columns' zoom would stretch the
-- scroll with the height, so that goes through each column's zoom spline: the
-- engine adds it to the zoom of the notes, receptors and hit effects only.
function NotefieldApplyNoteSize(columns)
	columns = columns or nfLayoutColumns
	if columns == nil then
		return
	end
	local mv = MovableValues or {}
	local w = (mv.NotefieldWidth or 1) * (mv.NotefieldNoteWidth or 1)
	local h = mv.NotefieldNoteHeight or 1
	for _, col in ipairs(columns) do
		col:zoomtowidth(w)
		local handler = col:get_zoom_handler()
		if h == 1 then
			handler:set_spline_mode("NoteColumnSplineMode_Disabled")
		else
			local spline = handler:get_spline()
			spline:set_size(1)
			spline:set_point(1, {0, h - 1, 0})
			spline:solve()
			handler:set_spline_mode("NoteColumnSplineMode_Offset")
		end
	end
end

-- after a change: the columns follow the layout, and the board, lane cover
-- and the rest placed by the notefield are told
local function notefieldChanged(current, keyProperty)
	local prop = string.gsub(keyProperty, "Add", "")
	if current.name == "Notefield" then
		if prop == "Width" or prop == "NoteWidth" or prop == "NoteHeight" then
			NotefieldApplyNoteSize()
		end
		if prop == "Width" or prop == "NoteWidth" or prop == "Gap" then
			NotefieldApplyLayout()
		end
		if prop == "NoteWidth" then
			prop = "Width" -- the lanes' width: the board and lane cover follow it
		end
	end
	MESSAGEMAN:Broadcast("MovableChanged", {name = current.name, prop = prop})
end

-- Turning elements on and off (res extensa): the player option that shows
-- each element, the same ones Player Options changes where it has them. The
-- elements that are not here (the notefield) are always on. In Customize
-- Gameplay an element that is off is loaded too, only hidden, so it can be
-- turned on without leaving the screen.
MovableSwitches = {
	Judge = "JudgmentText",
	Combo = "ComboText",
	ErrorBar = "ErrorBar",
	JudgeCounter = "JudgeCounter",
	LifeP1 = "ShowLifeBar",
	FullProgressBar = "FullProgressBar",
	MiniProgressBar = "MiniProgressBar",
	BMSProgress = "ShowBMSProgress",
	BMSSongInfo = "ShowBMSSongInfo",
	DisplayPercent = "DisplayPercent",
	DisplayMean = "DisplayMean",
	TargetTracker = "TargetTracker",
	NPSDisplay = "NPSDisplay",
	NPSGraph = "NPSGraph",
	BPMText = "ShowBPM",
	MusicRate = "ShowMusicRate",
	Leaderboard = "leaderboardEnabled",
	PlayerInfo = "PlayerInfo",
	LaneOrder = "ShowLaneOrder",
	Pacemaker = "PacemakerGraph",
	O2JamPills = "ShowO2JamPills",
}

-- actors of elements that can only be turned on and off, not moved
MovableSwitchActors = {}

function MovableIsOn(name)
	local option = MovableSwitches[name]
	if option == nil then
		return true
	end
	local v = playerConfig:get_data(pn_to_profile_slot(PLAYER_1))[option]
	return v ~= false and v ~= 0
end

-- the actor that holds all of an element, nil when it is not on this screen
local function switchActor(name)
	if MovableSwitchActors[name] then
		return MovableSwitchActors[name]
	end
	for _, v in pairs(Movable) do
		if type(v) == "table" and v.name == name and v.condition and v.element then
			if v.element.GetName then
				return v.element
			elseif v.element.Border then
				-- the element is a list of children: they are all in one frame
				return v.element.Border:GetParent()
			end
		end
	end
	return nil
end

local function applySwitch(name)
	local actor = switchActor(name)
	if actor then
		actor:visible(MovableIsOn(name))
	end
end

-- hide what is off, once every element is there (messagebox.lua)
function MovableApplySwitches()
	for name in pairs(MovableSwitches) do
		applySwitch(name)
	end
end

-- the error bar's option is its style (0 = off): turned on again it gets the
-- style it had
local errorBarStyle = 1

function MovableSetOn(name, on)
	local option = MovableSwitches[name]
	if option == nil then
		return
	end
	local config = playerConfig:get_data(pn_to_profile_slot(PLAYER_1))
	if option == "ErrorBar" then
		if on then
			config.ErrorBar = errorBarStyle
		elseif config.ErrorBar ~= 0 then
			errorBarStyle = config.ErrorBar
			config.ErrorBar = 0
		end
	else
		config[option] = on
	end
	playerConfig:set_dirty(pn_to_profile_slot(PLAYER_1))
	applySwitch(name)
end

-- a new screen: the overlay's elements say again that they are there, the
-- last screen's actors are gone (the judgment and combo load with the player)
function MovableForget()
	MovableSwitchActors = {}
	for _, v in pairs(Movable) do
		if type(v) == "table" and v.name ~= nil and v.name ~= "Judge" and v.name ~= "Combo" then
			v.condition = false
		end
	end
end

local function updatetext(button)
	local text = {Movable[button].textHeader}
	for _, prop in ipairs(Movable[button].properties) do
		local fullProp = Movable[button].name .. prop
		text[#text + 1] = prop .. ": " .. MovableValues[fullProp]
	end
	if not MovableIsOn(Movable[button].name) then
		text[#text + 1] = THEME:GetString("CustomizeGameplay", "SwitchedOff")
	end
	Movable.message:settext(table.concat(text, "\n"))
	Movable.message:visible(Movable.pressed)
end

-- Easier customizing (res extensa): Space / Shift+Space picks the next element
-- without remembering its key, the mouse wheel over an element (or on the
-- picked one) resizes it (Shift+wheel: the left/right size, e.g. width), and
-- dragging keeps the grab point under the mouse. It goes through the same
-- keys as before, so saved positions and sizes stay as they are.

-- the position key of every element shown now, in key order
local function movableElementKeys()
	local keys = {}
	for k, v in pairs(Movable) do
		if type(v) == "table" and v.name and v.properties and (v.properties[1] == "X" or v.properties[1] == "AddX") and v.condition then
			keys[#keys + 1] = k
		end
	end
	table.sort(keys, function(a, b)
		return Movable[a].name < Movable[b].name
	end)
	return keys
end

-- the size key of an element (Zoom first, then Width / Height)
local function sizeKeyOf(name)
	local best
	for k, v in pairs(Movable) do
		if type(v) == "table" and v.name == name and v.properties and v.condition then
			for _, p in ipairs(v.properties) do
				if p == "Zoom" then
					return k
				elseif (p == "Width" or p == "Height") and best == nil then
					best = k
				end
			end
		end
	end
	return best
end

local function shiftHeld()
	return INPUTFILTER:IsBeingPressed("left shift") or INPUTFILTER:IsBeingPressed("right shift")
end

-- Tab held: the steps are this many times bigger (moving, rotating, resizing)
local fastSteps = 5
local function fastHeld()
	return INPUTFILTER:IsBeingPressed("tab")
end

local function selectMovable(key)
	Movable.current = key
	Movable.pressed = true
	updatetext(key)
end

-- Space: next element, Shift+Space: previous one
local function cycleMovable()
	local keys = movableElementKeys()
	if #keys == 0 then
		return
	end
	local curName = Movable[Movable.current] and Movable[Movable.current].name
	local idx = 0
	for i, k in ipairs(keys) do
		if Movable[k].name == curName then
			idx = i
		end
	end
	idx = idx + (shiftHeld() and -1 or 1)
	if idx < 1 then
		idx = #keys
	elseif idx > #keys then
		idx = 1
	end
	selectMovable(keys[idx])
end

-- wheel: grow / shrink the element under the mouse, or the picked one
local function wheelResize(up)
	local name = Movable.hovered
	if name == nil and Movable.pressed and Movable[Movable.current] then
		name = Movable[Movable.current].name
	end
	if name == nil then
		return
	end
	local key = sizeKeyOf(name)
	if key == nil then
		return
	end
	selectMovable(key)
	local dir
	if shiftHeld() then
		dir = up and "DeviceButton_right" or "DeviceButton_left"
	else
		dir = up and "DeviceButton_up" or "DeviceButton_down"
	end
	if Movable[key][dir] then
		MovableInput({DeviceInput = {button = dir}, type = "InputEventType_FirstPress"})
	end
end

function MovableInput(event)
	if SCREENMAN:GetTopScreen():GetName() == "ScreenGameplaySyncMachine" then return end
	if getAutoplay() ~= 0 then
		-- this will eat any other mouse input than a right click (toggle)
		-- so we don't have to worry about anything weird happening with the ersatz inputs -mina
		if event.DeviceInput.is_mouse then	
			if event.type ~= "InputEventType_Release" then
				if event.DeviceInput.button == "DeviceButton_mousewheel up" then
					wheelResize(true)
				elseif event.DeviceInput.button == "DeviceButton_mousewheel down" then
					wheelResize(false)
				end
			end
			if event.DeviceInput.button == "DeviceButton_right mouse button" then
				Movable.current = "None"
				Movable.pressed = false
				Movable.message:visible(Movable.pressed)
			end
			return 
		end

		local button = event.DeviceInput.button	
		if button == "DeviceButton_space" and not event.hellothisismouse then
			if event.type == "InputEventType_FirstPress" then
				cycleMovable()
			end
			return false
		end
		-- Delete: show or hide the picked element
		if button == "DeviceButton_delete" then
			local picked = Movable.pressed and Movable[Movable.current]
			if event.type == "InputEventType_FirstPress" and picked and MovableSwitches[picked.name] then
				MovableSetOn(picked.name, not MovableIsOn(picked.name))
				updatetext(Movable.current)
			end
			return false
		end
		event.hellothisismouse = event.hellothisismouse and true or false -- so that's why bools kept getting set to nil -mina
		local notReleased = not (event.type == "InputEventType_Release")
		-- changed to toggle rather than hold down -mina
		if (Movable[button] and Movable[button].condition and notReleased) or event.hellothisismouse then
			Movable.pressed = not Movable.pressed or event.hellothisismouse	-- this stuff is getting pretty hacky now -mina
			if Movable.current ~= event.DeviceInput.button and not event.hellothisismouse then
				Movable.pressed = true	-- allow toggling using the kb to directly move to a different key rather than forcing an untoggle first -mina
			end
			Movable.current = button
			if not Movable.pressed then 
				Movable.current = "None"
			end
			updatetext(button)	-- this will only update the text when the toggles occur
		end
		
		local current = Movable[Movable.current]

		-- left/right move along the x axis and up/down along the y; set them directly here -mina
		if event.hellothisismouse then
			if event.axis == "x" then
				button = "DeviceButton_left"
			else
				button = "DeviceButton_up"
			end
			Movable.pressed = true	-- we need to do this or the mouse input facsimile will toggle on when moving x, and off when moving y
		end

		if button == "DeviceButton_backspace" then
			event.defaultreset = true
		else
			event.defaultreset = false
		end

		-- reset to default
		if event.defaultreset then
			Movable.pressed = true
			if current ~= nil and current.condition and notReleased and current.external == nil then
				local sizevals = {
					Height = true,
					Width = true,
					Zoom = true,
					Spacing = true,
					Gap = true,
					NoteWidth = true,
					NoteHeight = true,
				}
				local posvals = {
					X = true,
					Y = true,
				}
				local keys = {
					"DeviceButton_left", -- right redundant
					"DeviceButton_up", -- down redundant
				}
				-- run update functions for "all keys"
				for _, b in ipairs(keys) do
					local curKey = current[b]
					if curKey ~= nil then
						local keyProperty = curKey.property
						local prop = current.name .. string.gsub(keyProperty, "Add", "")
						local newVal = 0
						if posvals[keyProperty] then
							newVal = getDefaultGameplayCoordinate(prop)
						elseif sizevals[keyProperty] then
							newVal = getDefaultGameplaySize(prop)
						end
						local diff = newVal - MovableValues[prop]
						MovableValues[prop] = newVal
						if curKey.arbitraryFunction then
							if curKey.arbitraryInc then
								-- this definitely breaks for something probably maybe
								-- this is just for visuals anyways
								-- pressing the default button and restarting gameplay fixes it
								curKey.arbitraryFunction(diff)
							else
								curKey.arbitraryFunction(newVal)
							end
						elseif current.children then
							for _, attribute in ipairs(current.children) do
								propsFunctions[keyProperty](current.element[attribute], newVal)
							end
						elseif current.elementList then
							for _, elem in ipairs(current.element) do
								propsFunctions[keyProperty](elem, newVal)
							end
						elseif keyProperty == "Gap" or keyProperty == "NoteWidth" or keyProperty == "NoteHeight" then
							-- notefieldChanged moves the columns / resizes the notes
						elseif keyProperty == "AddX" or keyProperty == "AddY" then
							if keyProperty == "AddY" then
								diff = -diff -- sigh
							end
							propsFunctions[keyProperty](current.element, diff)
						else
							propsFunctions[keyProperty](current.element, newVal)
						end
			
						if not current.noBorder then
							local border = Movable[Movable.current]["Border"]
							if keyProperty == "Height" or keyProperty == "Width" or keyProperty == "Zoom" then
								border:playcommand("Change" .. keyProperty, {val = newVal} )
							end
						end
						updatetext(Movable.current)
						playerConfig:get_data(pn_to_profile_slot(PLAYER_1))[current.elementTree][keymode][prop] = MovableValues[prop]
						playerConfig:set_dirty(pn_to_profile_slot(PLAYER_1))
						-- 7k: an element whose default is "next to the notefield" (-1)
						-- goes back there now instead of to the screen's corner
						if current.autoPlace and posvals[keyProperty] and newVal < 0 then
							current.autoPlace(current.element)
						end
						notefieldChanged(current, keyProperty)
					end
				end
				return false
			end
		end
		
		if Movable.pressed and current[button] and current.condition and notReleased and current.external == nil then
			local curKey = current[button]
			local keyProperty = curKey.property
			local prop = current.name .. string.gsub(keyProperty, "Add", "")
			local newVal
			local inc = curKey.inc * (fastHeld() and fastSteps or 1)

			-- directly set newval if we're using the mouse -mina
			if event.hellothisismouse then
				newVal = event.val
			else
				newVal = MovableValues[prop] + (inc * ((curKey.notefieldY and not usingReverse) and -1 or 1))
			end
			if curKey.min then
				newVal = math.max(curKey.min, newVal)
			end
			
			MovableValues[prop] = newVal
			if curKey.arbitraryFunction then
				if curKey.arbitraryInc then
					curKey.arbitraryFunction(inc)
				else
					curKey.arbitraryFunction(newVal)
				end
			elseif current.children then
				for _, attribute in ipairs(current.children) do
					propsFunctions[curKey.property](current.element[attribute], newVal)
				end
			elseif current.elementList then
				for _, elem in ipairs(current.element) do
					propsFunctions[keyProperty](elem, newVal)
				end
			elseif keyProperty == "Gap" or keyProperty == "NoteWidth" or keyProperty == "NoteHeight" then
				-- notefieldChanged moves the columns / resizes the notes
			elseif keyProperty == "AddX" or keyProperty == "AddY" then
				propsFunctions[keyProperty](current.element, inc)
			else
				propsFunctions[keyProperty](current.element, newVal)
			end

			if not current.noBorder then
				local border = Movable[Movable.current]["Border"]
				if keyProperty == "Height" or keyProperty == "Width" or keyProperty == "Zoom" then
					border:playcommand("Change" .. keyProperty, {val = newVal} )
				end
			end

			if not event.hellothisismouse then
				updatetext(Movable.current)	-- updates text when keyboard movements are made (mouse already updated)
			end
			playerConfig:get_data(pn_to_profile_slot(PLAYER_1))[current.elementTree][keymode][prop] = newVal
			playerConfig:set_dirty(pn_to_profile_slot(PLAYER_1))
			notefieldChanged(current, keyProperty)
			-- commented this to save I/O time and reduce lag
			-- just make sure to call this somewhere else to make sure stuff saves.
			-- (like when the screen changes....)
			--playerConfig:save(pn_to_profile_slot(PLAYER_1))
		end
	end
	return false
end

function setBorderAlignment(self, h, v)
	self:RunCommandsOnChildren(
		function(self)
			self:halign(h):valign(v)
		end
	)
	self:GetChild("hideybox"):addx(-2 * (h - 0.5))
	self:GetChild("hideybox"):addy(-2 * (v - 0.5))
end

function setBorderToText(b, t)
	b:playcommand("ChangeWidth", {val = t:GetZoomedWidth()})
	b:playcommand("ChangeHeight", {val = t:GetZoomedHeight()})
	b:playcommand("ChangeZoom", {val = t:GetParent():GetZoom()})
end

-- this is supreme lazy -mina
local function elementtobutton(name)
	name = name == "Judgment" and "Judge" or name
	for k,v in pairs(Movable) do
		if type(v) == 'table' and v.name == name and v.properties[1] == "X" then
			return k
		end
	end
end

local function bordermousereact(self)
	self:queuecommand("mousereact")
end

local function movewhendragged(self)
	if not INPUTFILTER:IsBeingPressed("Mouse 0", "Mouse") then
		Movable.dragKey = nil
	end
	-- this is a somewhat dangerous hierarchical assumption but it should help us get organied in the short term -mina
	local b = elementtobutton(self:GetParent():GetParent():GetName())
	-- turned off: nothing to see, nothing to grab
	if not MovableIsOn(b and Movable[b].name) then
		if Movable.hoverBorder == self then
			Movable.hovered = nil
			Movable.hoverBorder = nil
		end
		if Movable.dragKey == b then
			Movable.dragKey = nil
		end
		return
	end
	-- the element under the mouse, for the wheel
	if isOver(self) and b then
		Movable.hovered = Movable[b].name
		Movable.hoverBorder = self
	elseif Movable.hoverBorder == self then
		Movable.hovered = nil
		Movable.hoverBorder = nil
	end
	if isOver(self) or (Movable.pressed and Movable.current == b) then
		if Movable.pressed and Movable.current == b then
			self:GetParent():diffusealpha(0.75)	-- this is active
		else
			self:GetParent():diffusealpha(0.35)	-- this has been moused over
		end
		
		-- second half of the expr stops elements from being activated if you mouse over them while moving something else
		if INPUTFILTER:IsBeingPressed("Mouse 0", "Mouse") and (Movable.current == b or Movable.current == "None") then
			local nx = Round(INPUTFILTER:GetMouseX())
			local ny = Round(INPUTFILTER:GetMouseY())
			-- keep the point it was grabbed at under the mouse instead of
			-- jumping the element's anchor to it
			local name = Movable[b].name
			local px = MovableValues[name .. "X"]
			local py = MovableValues[name .. "Y"]
			if Movable.dragKey ~= b and px and py then
				Movable.dragKey = b
				Movable.dragOffset = {nx - px, ny - py}
			end
			if Movable.dragKey == b and Movable.dragOffset then
				nx = nx - Movable.dragOffset[1]
				ny = ny - Movable.dragOffset[2]
			elseif Movable[b].propertyOffsets ~= nil then
				nx = nx - Movable[b].propertyOffsets[1]
				ny = ny - Movable[b].propertyOffsets[2]
			end
			MovableInput({DeviceInput = {button = b}, hellothisismouse = true, axis = "x", val = nx})
			MovableInput({DeviceInput = {button = b}, hellothisismouse = true, axis = "y", val = ny})
		end
	elseif Movable.pressed then 
		self:GetParent():diffusealpha(0.35)		-- something is active, but not this
	else
		self:GetParent():diffusealpha(0.1)		-- nothing is active and this is not moused over
	end
end

-- border function in use -mina
function MovableBorder(width, height, bw, x, y)
	if not allowedCustomization then return end	-- we don't want to be loading all this garbage if we aren't in customization
	return Def.ActorFrame {
		Name = "Border",
		InitCommand=function(self)
			self:xy(x,y):diffusealpha(0)
			self:SetUpdateFunction(bordermousereact)
		end,
		OnCommand=function(self)
			if SCREENMAN:GetTopScreen():GetName() == "ScreenGameplaySyncMachine" then
				self:visible(false)
				self:SetUpdateFunction(nil)
			end
		end,
		ChangeWidthCommand=function(self, params)
			self:GetChild("xbar"):zoomx(params.val)
			self:GetChild("showybox"):zoomx(params.val)
			self:GetChild("hideybox"):zoomx(params.val-2*bw)
		end,
		ChangeHeightCommand=function(self, params)
			self:GetChild("ybar"):zoomy(params.val)
			self:GetChild("showybox"):zoomy(params.val)
			self:GetChild("hideybox"):zoomy(params.val-2*bw)
		end,
		ChangeZoomCommand=function(self,params)
			local wot = self:GetZoom()/(1/params.val)
			self:zoom(1/params.val)
			self:playcommand("ChangeWidth", {val = self:GetChild("showybox"):GetZoomX() * wot})
			self:playcommand("ChangeHeight", {val = self:GetChild("showybox"):GetZoomY() * wot})
		end,
		Def.Quad {
			Name = "xbar",
			InitCommand=function(self)
				self:zoomto(width,bw):diffusealpha(0.5)	-- did not realize this was multiplicative with parent's value -mina
			end
		},
		Def.Quad {
			Name = "ybar",
			InitCommand=function(self)
				self:zoomto(bw,height):diffusealpha(0.5)
			end
		},
		Def.Quad {
			Name = "hideybox",
			InitCommand=function(self)
				self:zoomto(width-2*bw, height-2*bw):MaskSource(true)
			end
		},
		Def.Quad {
			Name = "showybox",
			InitCommand=function(self)
				self:zoomto(width,height):MaskDest()
			end,
			mousereactCommand=function(self)
				movewhendragged(self)	-- this quad owns the mouse movement function -mina
			end
		},
	}
end

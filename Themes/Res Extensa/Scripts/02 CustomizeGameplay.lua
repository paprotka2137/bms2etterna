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
	MovableValues.BMSSongInfoX = playerConfig:get_data(pn_to_profile_slot(PLAYER_1)).GameplayXYCoordinates[keymode].BMSSongInfoX
	MovableValues.BMSSongInfoY = playerConfig:get_data(pn_to_profile_slot(PLAYER_1)).GameplayXYCoordinates[keymode].BMSSongInfoY
	MovableValues.BMSSongInfoZoom = playerConfig:get_data(pn_to_profile_slot(PLAYER_1)).GameplaySizes[keymode].BMSSongInfoZoom
	MovableValues.BMSProgressX = playerConfig:get_data(pn_to_profile_slot(PLAYER_1)).GameplayXYCoordinates[keymode].BMSProgressX
	MovableValues.BMSProgressY = playerConfig:get_data(pn_to_profile_slot(PLAYER_1)).GameplayXYCoordinates[keymode].BMSProgressY
	MovableValues.BMSProgressWidth = playerConfig:get_data(pn_to_profile_slot(PLAYER_1)).GameplaySizes[keymode].BMSProgressWidth
	MovableValues.BMSProgressHeight = playerConfig:get_data(pn_to_profile_slot(PLAYER_1)).GameplaySizes[keymode].BMSProgressHeight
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

-- the DeviceButton_* names are only ids now (other files use them), the
-- keys themselves don't pick elements any more: see the panel below
Movable = {
	message = {},
	current = "None",
	pressed = false,
	-- 7k: O2Jam pills (only in O2Jam play)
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
	-- DP / 10K: gap between the 1P and the 2P half (only an id, no key);
	-- NotefieldApplyLayout moves the columns and turns it on
	DeviceButton_NotefieldGap = {
		name = "Notefield",
		textHeader = "Notefield Gap:",
		properties = {"Gap"},
		elementTree = "GameplaySizes",
		noBorder = true,
		DeviceButton_up = {property = "Gap", inc = 4, fineInc = 1, min = 0},
		DeviceButton_down = {property = "Gap", inc = -4, fineInc = 1, min = 0},
		DeviceButton_left = {property = "Gap", inc = -4, fineInc = 1, min = 0},
		DeviceButton_right = {property = "Gap", inc = 4, fineInc = 1, min = 0}
	},
	-- the size of the notes, receptors and hit effects: the lanes follow the
	-- width, the scroll speed stays (only an id, no key); NotefieldApplyNoteSize draws it
	DeviceButton_NotefieldNoteSize = {
		name = "Notefield",
		textHeader = "Note Size:",
		properties = {"NoteWidth", "NoteHeight"},
		elementTree = "GameplaySizes",
		noBorder = true,
		condition = false,
		DeviceButton_up = {property = "NoteHeight", inc = 0.05, fineInc = 0.01, min = 0.1},
		DeviceButton_down = {property = "NoteHeight", inc = -0.05, fineInc = 0.01, min = 0.1},
		DeviceButton_left = {property = "NoteWidth", inc = -0.05, fineInc = 0.01, min = 0.1},
		DeviceButton_right = {property = "NoteWidth", inc = 0.05, fineInc = 0.01, min = 0.1}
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
	},
	-- 7k: BMS style progress (Player Options: Progress Style = BMS,
	-- BGAnimations/ScreenGameplay overlay/bmsprogress.lua): song info on
	-- [ and ], the vertical bar on - and =
	["DeviceButton_["] = {
		name = "BMSSongInfo",
		textHeader = "Song Info Position:",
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
	["DeviceButton_]"] = {
		name = "BMSSongInfo",
		textHeader = "Song Info Size:",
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
	["DeviceButton_-"] = {
		name = "BMSProgress",
		textHeader = "Progress Bar Position:",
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
	-- the bar's size in pixels (up/down: length, left/right: width); the
	-- bar sets the functions that redraw it
	["DeviceButton_="] = {
		name = "BMSProgress",
		textHeader = "Progress Bar Size:",
		element = {},
		properties = {"Width", "Height"},
		elementTree = "GameplaySizes",
		DeviceButton_up = {
			property = "Height",
			inc = 10
		},
		DeviceButton_down = {
			property = "Height",
			inc = -10
		},
		DeviceButton_left = {
			property = "Width",
			inc = -1
		},
		DeviceButton_right = {
			property = "Width",
			inc = 1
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
		local gapEntry = Movable.DeviceButton_NotefieldGap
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

-- Customize Gameplay (res extensa): elements are picked from the panel
-- (BGAnimations/ScreenGameplay overlay/messagebox.lua), with Space or by
-- clicking them, instead of one key per element. The Movable entries above
-- keep their old DeviceButton_* names only as ids (other files fill in their
-- .element/.condition/.Border), and the values go to the same
-- GameplayXYCoordinates / GameplaySizes fields as before, so saved positions
-- and sizes stay as they are.

-- the panel's groups and the elements in them, in display order; an element
-- that is in no group goes into the last one
MovableGroups = {
	{id = "GroupJudgment", names = {"Judge", "Combo", "ErrorBar", "JudgeCounter"}},
	{id = "GroupLife", names = {"LifeP1", "FullProgressBar", "MiniProgressBar", "BMSProgress", "BMSSongInfo"}},
	{id = "GroupStats", names = {"DisplayPercent", "DisplayMean", "TargetTracker", "NPSDisplay", "NPSGraph", "BPMText", "MusicRate", "Leaderboard", "PlayerInfo"}},
	{id = "Group7k", names = {"LaneOrder", "Pacemaker", "O2JamPills"}},
	{id = "GroupNotefield", names = {"Notefield"}},
	{id = "GroupOther", names = {"PracticeCDGraph", "ReplayButtons"}},
}

Movable.selName = nil	-- the picked element (its name), nil = none
Movable.selMode = 1	-- which of its modes (position, size...) the arrows change
Movable.panelHidden = false

local function isEntry(v)
	return type(v) == "table" and v.name ~= nil and v.properties ~= nil
end

local positionProps = {X = true, Y = true, AddX = true, AddY = true}
local sizeProps = {Zoom = true, Width = true, Height = true}
local noteSizeProps = {NoteWidth = true, NoteHeight = true}

-- 1 position, 2 size, 2.5 note size, 3 spacing, 4 rotation
local function entryKind(v)
	local p = v.properties[1]
	if positionProps[p] then
		return 1, "Position"
	elseif sizeProps[p] then
		return 2, "Size"
	elseif noteSizeProps[p] then
		return 2.5, "NoteSize"
	elseif p == "Spacing" then
		return 3, "Spacing"
	elseif p == "Rotation" then
		return 4, "Rotation"
	end
	return 5, p
end

local function panelRefresh(full)
	MESSAGEMAN:Broadcast("MovablePanelUpdate", {full = full})
end

-- the modes of an element shown now: {{key, kind, label}, ...} by kind
function MovableModes(name)
	local modes = {}
	for k, v in pairs(Movable) do
		if isEntry(v) and v.name == name and v.condition then
			local kind, label = entryKind(v)
			modes[#modes + 1] = {key = k, kind = kind, label = label}
		end
	end
	table.sort(modes, function(a, b)
		if a.kind ~= b.kind then
			return a.kind < b.kind
		end
		return a.key < b.key
	end)
	return modes
end

-- the groups with the elements shown now: {{id = , names = {...}}, ...}
function MovableShownGroups()
	local shown = {}
	for _, v in pairs(Movable) do
		if isEntry(v) and v.condition then
			shown[v.name] = true
		end
	end
	for n in pairs(MovableSwitchActors) do
		shown[n] = true
	end
	local listed = {}
	local groups = {}
	for _, g in ipairs(MovableGroups) do
		local names = {}
		for _, n in ipairs(g.names) do
			listed[n] = true
			if shown[n] then
				names[#names + 1] = n
			end
		end
		groups[#groups + 1] = {id = g.id, names = names}
	end
	local extra = {}
	for n in pairs(shown) do
		if not listed[n] then
			extra[#extra + 1] = n
		end
	end
	table.sort(extra)
	for _, n in ipairs(extra) do
		table.insert(groups[#groups].names, n)
	end
	local out = {}
	for _, g in ipairs(groups) do
		if #g.names > 0 then
			out[#out + 1] = g
		end
	end
	return out
end

-- every shown element in panel order
local function shownNames()
	local names = {}
	for _, g in ipairs(MovableShownGroups()) do
		for _, n in ipairs(g.names) do
			names[#names + 1] = n
		end
	end
	return names
end

-- pick an element (nil drops the pick) and one of its modes
function MovableSelect(name, modeIndex)
	local modes = name and MovableModes(name) or {}
	if #modes == 0 then
		-- (one that can only be turned on and off has no modes)
		Movable.selName = name and MovableSwitchActors[name] and name or nil
		Movable.selMode = 1
		Movable.current = "None"
		Movable.pressed = false
	else
		modeIndex = modeIndex or 1
		if modeIndex < 1 then
			modeIndex = #modes
		elseif modeIndex > #modes then
			modeIndex = 1
		end
		Movable.selName = name
		Movable.selMode = modeIndex
		Movable.current = modes[modeIndex].key
		Movable.pressed = true
	end
	panelRefresh(true)
end

-- the mode index of the first mode of that kind, or nil
local function modeOfKind(name, kind)
	for i, m in ipairs(MovableModes(name)) do
		if m.kind == kind then
			return i
		end
	end
	return nil
end

local function shiftHeld()
	return INPUTFILTER:IsBeingPressed("left shift") or INPUTFILTER:IsBeingPressed("right shift")
end

local function ctrlHeld()
	return INPUTFILTER:IsBeingPressed("left ctrl") or INPUTFILTER:IsBeingPressed("right ctrl")
end

-- Tab held: the steps are this many times bigger (moving, rotating, resizing)
local fastSteps = 5
local function fastHeld()
	return INPUTFILTER:IsBeingPressed("tab")
end

-- the arrow entries of an element entry (the property each arrow changes),
-- one per property: left/right first, then up/down
local function propertyKeys(entry)
	local out = {}
	for _, dir in ipairs({"DeviceButton_left", "DeviceButton_up"}) do
		if entry[dir] then
			out[#out + 1] = entry[dir]
		end
	end
	return out
end

local function round4(x)
	return math.floor(x * 10000 + 0.5) / 10000
end

-- undo: a stack of groups of {key, curKey, prop, old}; changes to the same
-- value close together (a held arrow, wheel ticks) share one step
local undoStack = {}
local lastUndo = {}

local function pushUndo(items, mergeId)
	local now = GetTimeSinceStart()
	if mergeId and lastUndo.id == mergeId and now - lastUndo.time < 1 and #undoStack > 0 then
		lastUndo.time = now
		return
	end
	undoStack[#undoStack + 1] = items
	if #undoStack > 200 then
		table.remove(undoStack, 1)
	end
	lastUndo = {id = mergeId, time = now}
end

-- set one property of an element to newVal, move/resize its actors and save it
local function applyProperty(key, curKey, newVal)
	local current = Movable[key]
	local keyProperty = curKey.property
	local prop = current.name .. string.gsub(keyProperty, "Add", "")
	local oldVal = MovableValues[prop]
	if oldVal == nil or newVal == nil or newVal == oldVal then
		return
	end
	local diff = newVal - oldVal
	MovableValues[prop] = newVal
	if curKey.arbitraryFunction then
		if curKey.arbitraryInc then
			curKey.arbitraryFunction(diff)
		else
			curKey.arbitraryFunction(newVal)
		end
	elseif current.children then
		for _, attribute in ipairs(current.children) do
			if current.element[attribute] then
				propsFunctions[keyProperty](current.element[attribute], newVal)
			end
		end
	elseif current.elementList then
		for _, elem in ipairs(current.element) do
			propsFunctions[keyProperty](elem, newVal)
		end
	elseif keyProperty == "AddX" then
		current.element:addx(diff)
	elseif keyProperty == "AddY" then
		-- the notefield's saved Y counts up unless reverse
		current.element:addy(diff * ((curKey.notefieldY and not usingReverse) and -1 or 1))
	elseif current.element and current.element.GetName then
		propsFunctions[keyProperty](current.element, newVal)
	end

	if not current.noBorder and current.Border and sizeProps[keyProperty] then
		current.Border:playcommand("Change" .. keyProperty, {val = newVal})
	end

	playerConfig:get_data(pn_to_profile_slot(PLAYER_1))[current.elementTree][keymode][prop] = newVal
	playerConfig:set_dirty(pn_to_profile_slot(PLAYER_1))
	-- saved when the screen is left (messagebox.lua), not on every change
	-- the scratch's extra width follows the notefield width, the gap moves the halves
	local changed = string.gsub(keyProperty, "Add", "")
	if current.name == "Notefield" then
		if changed == "Width" or noteSizeProps[changed] then
			NotefieldApplyNoteSize()
		end
		if changed == "Width" or changed == "NoteWidth" or changed == "Gap" then
			NotefieldApplyLayout()
		end
		if changed == "NoteWidth" then
			changed = "Width" -- the lanes' width: the board and lane cover follow it
		end
	end
	MESSAGEMAN:Broadcast("MovableChanged", {name = current.name, prop = changed})
end

-- 7k: an element whose default is "next to the notefield" (-1) goes back
-- there instead of to the screen's corner
local function autoPlaceIfNeeded(key)
	local current = Movable[key]
	if current.autoPlace and current.properties[1] == "X" then
		local x = MovableValues[current.name .. "X"]
		local y = MovableValues[current.name .. "Y"]
		if (x and x < 0) or (y and y < 0) then
			current.autoPlace(current.element)
		end
	end
end

local function valueOf(key, curKey)
	return MovableValues[Movable[key].name .. string.gsub(curKey.property, "Add", "")]
end

-- one arrow press on the picked mode (dir = DeviceButton_up/down/left/right)
local function stepMode(key, dir, fine, repeated)
	local current = Movable[key]
	local curKey = current and current[dir]
	if curKey == nil or not current.condition or current.external ~= nil then
		return
	end
	local old = valueOf(key, curKey)
	if old == nil then
		return
	end
	local inc = curKey.inc
	if fine then
		if curKey.fineInc then
			inc = inc > 0 and curKey.fineInc or -curKey.fineInc
		elseif positionProps[curKey.property] then
			inc = inc > 0 and 1 or -1
		else
			inc = inc / 5
		end
	elseif fastHeld() then
		inc = inc * fastSteps
	end
	local newVal = old + inc * ((curKey.notefieldY and not usingReverse) and -1 or 1)
	if not positionProps[curKey.property] then
		newVal = round4(newVal)
	end
	if curKey.min and newVal < curKey.min then
		newVal = curKey.min
	end
	if newVal == old then
		return
	end
	pushUndo({{key = key, curKey = curKey, old = old}}, key .. curKey.property)
	applyProperty(key, curKey, newVal)
	panelRefresh(false)
end

-- Backspace: the picked mode back to default; Shift+Backspace: the whole element
local function resetEntry(key, items)
	local current = Movable[key]
	if current == nil or not current.condition or current.external ~= nil then
		return
	end
	for _, curKey in ipairs(propertyKeys(current)) do
		local prop = current.name .. string.gsub(curKey.property, "Add", "")
		local def
		if positionProps[curKey.property] then
			def = getDefaultGameplayCoordinate(prop)
		else
			def = getDefaultGameplaySize(prop)
		end
		local old = MovableValues[prop]
		if def ~= nil and old ~= nil and def ~= old then
			items[#items + 1] = {key = key, curKey = curKey, old = old}
			applyProperty(key, curKey, def)
		end
	end
	autoPlaceIfNeeded(key)
end

local function resetPicked(whole)
	if Movable.selName == nil then
		return
	end
	local items = {}
	if whole then
		for _, m in ipairs(MovableModes(Movable.selName)) do
			resetEntry(m.key, items)
		end
	else
		resetEntry(Movable.current, items)
	end
	if #items > 0 then
		pushUndo(items)
	end
	panelRefresh(false)
end

-- Delete, or a click on the panel's ON / OFF: show or hide an element
function MovableToggle(name)
	if name == nil or MovableSwitches[name] == nil then
		return
	end
	local on = MovableIsOn(name)
	pushUndo({{switch = name, on = on}})
	MovableSetOn(name, not on)
	panelRefresh(true)
end

-- Ctrl+Z
local function undo()
	local items = table.remove(undoStack)
	lastUndo = {}
	if items == nil then
		return
	end
	if items[1].switch then
		MovableSetOn(items[1].switch, items[1].on)
		MovableSelect(items[1].switch)
		return
	end
	for i = #items, 1, -1 do
		local it = items[i]
		applyProperty(it.key, it.curKey, it.old)
		autoPlaceIfNeeded(it.key)
	end
	local name = Movable[items[1].key].name
	if Movable.selName ~= name then
		MovableSelect(name)
	else
		panelRefresh(false)
	end
end

-- Space: next element, with Shift the previous one
local function cycleElement(back)
	local names = shownNames()
	if #names == 0 then
		return
	end
	local idx = 0
	for i, n in ipairs(names) do
		if n == Movable.selName then
			idx = i
		end
	end
	if idx == 0 and back then
		idx = 1
	end
	idx = idx + (back and -1 or 1)
	if idx < 1 then
		idx = #names
	elseif idx > #names then
		idx = 1
	end
	MovableSelect(names[idx])
end

-- wheel / Ctrl+arrows: the size of the element under the mouse or the picked one
local function resizeElement(name, dir, fine, repeated)
	if name == nil then
		return
	end
	local idx = modeOfKind(name, 2)
	if idx == nil then
		return
	end
	if Movable.selName ~= name or Movable.selMode ~= idx then
		MovableSelect(name, idx)
	end
	stepMode(Movable.current, dir, fine, repeated)
end

-- the panel (messagebox.lua) handles clicks on itself with this
Movable.panelClick = nil
Movable.panelOver = nil

local arrows = {
	DeviceButton_up = true,
	DeviceButton_down = true,
	DeviceButton_left = true,
	DeviceButton_right = true,
}

function MovableInput(event)
	if SCREENMAN:GetTopScreen():GetName() == "ScreenGameplaySyncMachine" then
		return false
	end
	if getAutoplay() == 0 then
		return false
	end
	local button = event.DeviceInput.button
	local press = event.type ~= "InputEventType_Release"
	local first = event.type == "InputEventType_FirstPress"

	if event.DeviceInput.is_mouse then
		if button == "DeviceButton_left mouse button" then
			if first then
				if Movable.panelClick and Movable.panelClick() then
					return false
				end
				local name = Movable.hovered
				if name then
					local idx = modeOfKind(name, 1)
					if Movable.selName ~= name then
						MovableSelect(name, idx)
					end
					-- start dragging, keeping the grab point under the mouse
					local px = MovableValues[name .. "X"]
					local py = MovableValues[name .. "Y"]
					local key = idx and MovableModes(name)[idx].key
					if key and px and py then
						local mx, my = INPUTFILTER:GetMouseX(), INPUTFILTER:GetMouseY()
						Movable.dragKey = key
						Movable.dragOffset = {mx - px, my - py}
						local items = {}
						for _, curKey in ipairs(propertyKeys(Movable[key])) do
							items[#items + 1] = {key = key, curKey = curKey, old = valueOf(key, curKey)}
						end
						pushUndo(items)
					end
				end
			elseif not press then
				Movable.dragKey = nil
			end
		elseif button == "DeviceButton_right mouse button" and first then
			Movable.dragKey = nil
			MovableSelect(nil)
		elseif press and (button == "DeviceButton_mousewheel up" or button == "DeviceButton_mousewheel down") then
			if Movable.panelOver and Movable.panelOver() then
				return false
			end
			local up = button == "DeviceButton_mousewheel up"
			local dir
			if shiftHeld() then
				dir = up and "DeviceButton_right" or "DeviceButton_left"
			else
				dir = up and "DeviceButton_up" or "DeviceButton_down"
			end
			resizeElement(Movable.hovered or Movable.selName, dir, ctrlHeld(), false)
		end
		return false
	end

	if not press then
		return false
	end
	local repeated = not first

	if button == "DeviceButton_space" then
		if first then
			cycleElement(shiftHeld())
		end
	elseif button == "DeviceButton_pgup" or button == "DeviceButton_pgdn" then
		if first and Movable.selName then
			MovableSelect(Movable.selName, Movable.selMode + (button == "DeviceButton_pgup" and -1 or 1))
		end
	elseif button == "DeviceButton_h" then
		if first then
			Movable.panelHidden = not Movable.panelHidden
			panelRefresh(true)
		end
	elseif button == "DeviceButton_z" and ctrlHeld() then
		undo()
	elseif button == "DeviceButton_backspace" then
		if first then
			resetPicked(shiftHeld())
		end
	elseif button == "DeviceButton_delete" then
		if first then
			MovableToggle(Movable.selName)
		end
	elseif arrows[button] and Movable.selName then
		if ctrlHeld() then
			resizeElement(Movable.selName, button, shiftHeld(), repeated)
		else
			stepMode(Movable.current, button, shiftHeld(), repeated)
		end
	end
	return false
end

-- the panel's text for an element/mode
function MovableValueText(key)
	local current = Movable[key]
	local parts = {}
	for _, p in ipairs(current.properties) do
		local v = MovableValues[current.name .. p]
		local s
		if v == nil then
			s = "-"
		elseif positionProps[p] or p == "Rotation" or p == "Gap" or math.abs(v) >= 10 then
			s = string.format("%d", Round(v))
		else
			s = string.format("%.2f", v)
		end
		-- one value (spacing, rotation): the mode's name says what it is
		parts[#parts + 1] = #current.properties == 1 and s or ((string.gsub(p, "^Note", "")) .. " " .. s)
	end
	return table.concat(parts, "  ")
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
-- the position entry of an element
local function elementtobutton(name)
	name = name == "Judgment" and "Judge" or name
	for k, v in pairs(Movable) do
		if isEntry(v) and v.name == name and v.properties[1] == "X" then
			return k
		end
	end
end

local function bordermousereact(self)
	self:queuecommand("mousereact")
end

-- every frame for each element's border: hover, dragging and the highlight
local function movewhendragged(self)
	-- this is a somewhat dangerous hierarchical assumption but it should help us get organied in the short term -mina
	local b = elementtobutton(self:GetParent():GetParent():GetName())
	if b == nil then
		return
	end
	local name = Movable[b].name
	-- turned off: nothing to see, nothing to grab
	if not MovableIsOn(name) then
		if Movable.hoverBorder == self then
			Movable.hovered = nil
			Movable.hoverBorder = nil
		end
		if Movable.dragKey == b then
			Movable.dragKey = nil
		end
		return
	end
	local over = isOver(self) and not (Movable.panelOver and Movable.panelOver())
	if over then
		Movable.hovered = name
		Movable.hoverBorder = self
	elseif Movable.hoverBorder == self then
		Movable.hovered = nil
		Movable.hoverBorder = nil
	end

	if Movable.dragKey == b then
		if INPUTFILTER:IsBeingPressed("Mouse 0", "Mouse") and Movable.dragOffset then
			local nx = Round(INPUTFILTER:GetMouseX()) - Movable.dragOffset[1]
			local ny = Round(INPUTFILTER:GetMouseY()) - Movable.dragOffset[2]
			local moved = false
			for _, curKey in ipairs(propertyKeys(Movable[b])) do
				local v = curKey.property == "X" and nx or ny
				if valueOf(b, curKey) ~= v then
					applyProperty(b, curKey, v)
					moved = true
				end
			end
			if moved then
				panelRefresh(false)
			end
		else
			Movable.dragKey = nil
		end
	end

	if Movable.selName == name then
		self:GetParent():diffusealpha(0.75)	-- picked
	elseif over then
		self:GetParent():diffusealpha(0.4)	-- under the mouse
	elseif Movable.selName ~= nil then
		self:GetParent():diffusealpha(0.2)	-- something else is picked
	else
		self:GetParent():diffusealpha(0.1)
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

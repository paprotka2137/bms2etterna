list(APPEND GLOBAL_FILES_SRC
	"SoloCalc.cpp"
	"GameLoop.cpp"
	"HitchProfiler.cpp"
	"global.cpp"
	"rngthing.cpp"
	"SpecialFiles.cpp"
	"StepMania.cpp") # TODO: Refactor into separate main project.

list(APPEND GLOBAL_FILES_HPP
	"SoloCalc.h"
	"GameLoop.h"
	"HitchProfiler.h"
	"IdleWork.h"
	"global.h"
	"OptionsBinding.h"
	"SpecialFiles.h"
	"rngthing.h"
	"ShuffleKinds.h"
	"StepMania.h") # TODO: Refactor into separate main project.

if(NOT APPLE)
	list(APPEND GLOBAL_FILES_SRC "Main.cpp")
endif()

target_sources(Etterna PUBLIC ${GLOBAL_FILES_SRC} ${GLOBAL_FILES_HPP})

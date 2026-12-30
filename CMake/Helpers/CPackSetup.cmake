## CPack Setup
# package files are named res-extensa-<version>-<system>
set(CPACK_PACKAGE_NAME "res-extensa")
set(CPACK_PACKAGE_VERSION "${APP_DISPLAY_VERSION}")
set(CPACK_PACKAGE_VENDOR "Etterna Team")
set(CPACK_PACKAGE_DESCRIPTION_SUMMARY "Etterna with BMS (LR2/beatoraja) and O2Jam rules for 7k")
set(CPACK_RESOURCE_FILE_LICENSE ${PROJECT_SOURCE_DIR}/CMake/CPack/license_install.txt)
set(CPACK_COMPONENT_ETTERNA_REQUIRED TRUE)  # Require Etterna component to be installed

# Custom Variables
set(INSTALL_DIR "Etterna" CACHE STRING "Output directory for built game")
set(ASSET_DIR "${INSTALL_DIR}" CACHE STRING "Output directory for game assets")

if(UNIX AND NOT APPLE)
    set_target_properties(Etterna PROPERTIES
        INSTALL_RPATH "\$ORIGIN:\$ORIGIN/../lib:\$ORIGIN/ffmpeg"
        INSTALL_RPATH_USE_LINK_PATH TRUE
        SKIP_INSTALL_RPATH OFF
    )

    set(CPACK_GENERATOR TGZ)
    set(CPACK_DEBIAN_PACKAGE_DEPENDS "")
    set(CPACK_PACKAGE_CONTACT https://github.com/etternagame/etterna)

    install(TARGETS Etterna COMPONENT Etterna DESTINATION ${INSTALL_DIR})
    if(WITH_CRASHPAD AND TARGET crashpad)
        install(FILES ${PROJECT_BINARY_DIR}/gn_crashpad/crashpad_handler
                COMPONENT Etterna
                DESTINATION ${INSTALL_DIR}
                PERMISSIONS OWNER_READ OWNER_WRITE OWNER_EXECUTE
                            GROUP_READ GROUP_EXECUTE
                            WORLD_READ WORLD_EXECUTE)
    endif()

	install(DIRECTORY "${PROJECT_SOURCE_DIR}/extern/ffmpeg/linux-lib/"
		COMPONENT Etterna
		DESTINATION ${INSTALL_DIR}/ffmpeg)

    install(FILES "${PROJECT_SOURCE_DIR}/extern/discord/lib/release/libdiscord_partner_sdk.so"
        COMPONENT Etterna
        DESTINATION ${INSTALL_DIR})
endif()

# Windows Specific CPack
if(WIN32)
    # NSIS: the installer for new players; ZIP: the same files for the in-game
    # updater, which unpacks it over the game folder (no installer, no admin rights)
    set(CPACK_GENERATOR "NSIS;ZIP")
    set(CPACK_NSIS_INSTALL_ROOT "C:\\\\Games") # Default install directory
    set(CPACK_NSIS_EXECUTABLES_DIRECTORY Program)
    set(CPACK_NSIS_PACKAGE_NAME "${APP_DISPLAY_NAME} ${APP_DISPLAY_VERSION}")
    set(CPACK_NSIS_DISPLAY_NAME "${APP_DISPLAY_NAME} ${APP_DISPLAY_VERSION}")
    set(CPACK_NSIS_MUI_FINISHPAGE_RUN Etterna.exe)
    set(CPACK_NSIS_MUI_ICON ${PROJECT_SOURCE_DIR}/CMake/CPack/Windows/Install.ico)
    set(CPACK_NSIS_MUI_UNIICON ${PROJECT_SOURCE_DIR}/CMake/CPack/Windows/Install.ico)
    set(CPACK_NSIS_MUI_WELCOMEFINISHPAGE_BITMAP ${PROJECT_SOURCE_DIR}/CMake/CPack/Windows/welcome-ett.bmp)
	set(CPACK_NSIS_ENABLE_UNINSTALL_BEFORE_INSTALL ON)
	set(CPACK_NSIS_MODIFY_PATH OFF)
    set(CPACK_PACKAGE_INSTALL_DIRECTORY "${APP_DISPLAY_NAME}")
    set(CPACK_PACKAGE_EXECUTABLES "Etterna;${APP_DISPLAY_NAME}")
	set(CPACK_CREATE_DESKTOP_LINKS Etterna)
    set(CPACK_PACKAGE_ICON ${PROJECT_SOURCE_DIR}\\\\CMake\\\\CPack\\\\Windows\\\\header-ett.bmp)
    set(CPACK_NSIS_EXTRA_INSTALL_COMMANDS "CreateShortCut \\\"$INSTDIR\\\\${APP_DISPLAY_NAME}.lnk\\\" \\\"$INSTDIR\\\\Program\\\\Etterna.exe\\\"")
    set(CPACK_NSIS_EXTRA_UNINSTALL_COMMANDS "Delete \\\"$INSTDIR\\\\${APP_DISPLAY_NAME}.lnk\\\"")

    ## Switch the strings below to use backslashes. NSIS requires it for those variables in particular. Copied from original script.
    string(REGEX REPLACE "/" "\\\\\\\\" CPACK_NSIS_MUI_WELCOMEFINISHPAGE_BITMAP "${CPACK_NSIS_MUI_WELCOMEFINISHPAGE_BITMAP}")

    ## force install everything in the same directory :)
    set(INSTALL_DIR ".")
    set(ASSET_DIR ".")

    # List every DLL etterna needs.
    list(APPEND WIN_DLLS "${PROJECT_SOURCE_DIR}/Program/avcodec-55.dll" "${PROJECT_SOURCE_DIR}/Program/avformat-55.dll"
                         "${PROJECT_SOURCE_DIR}/Program/avutil-52.dll" "${PROJECT_SOURCE_DIR}/Program/swscale-2.dll"
                         "${PROJECT_SOURCE_DIR}/Program/discord_partner_sdk.dll")
    if(WITH_CRASHPAD AND TARGET crashpad)
        list(APPEND WIN_DLLS ${PROJECT_BINARY_DIR}/gn_crashpad/crashpad_handler.exe)
    endif()
    install(FILES ${WIN_DLLS}   COMPONENT Etterna DESTINATION Program)
    install(TARGETS Etterna     COMPONENT Etterna DESTINATION Program)
    install(FILES CMake/CPack/license_install.txt COMPONENT Etterna DESTINATION Docs)

# macOS Specific CPack
elseif(APPLE)
    # CPack Packaging
    set(CPACK_GENERATOR DragNDrop)
    set(CPACK_DMG_VOLUME_NAME "${APP_DISPLAY_NAME}")

    # Workaround XProtect race condition for "hdiutil create" for MacOS 13
    set(CPACK_COMMAND_HDIUTIL "${CMAKE_CURRENT_LIST_DIR}/hdiutil_repeat.sh")

    if(DEFINED ENV{ETT_MAC_SYS_NAME})
        set(CPACK_SYSTEM_NAME "$ENV{ETT_MAC_SYS_NAME}")
    endif()

    # everything the game loads besides macOS's own libraries is in the bundle
    set_target_properties(Etterna PROPERTIES
        INSTALL_RPATH "@executable_path/../Frameworks"
        INSTALL_RPATH_USE_LINK_PATH FALSE)
    install(TARGETS Etterna COMPONENT Etterna DESTINATION Etterna)
    set(ETT_APP "${INSTALL_DIR}/$<TARGET_FILE_NAME:Etterna>.app")
    if(SUPPORT_DISCORD_SDK)
        install(FILES "${PROJECT_SOURCE_DIR}/extern/discord/lib/release/libdiscord_partner_sdk.dylib"
                COMPONENT Etterna DESTINATION "${ETT_APP}/Contents/Frameworks")
    endif()
    # ad-hoc signature, after the last change to the files: installing changes
    # the program's rpath, and Apple Silicon doesn't start a program whose
    # signature doesn't match. The libraries first, then the bundle around them.
    install(CODE "
        set(app \"\$ENV{DESTDIR}\${CMAKE_INSTALL_PREFIX}/${ETT_APP}\")
        file(GLOB libs \"\${app}/Contents/Frameworks/*.dylib\")
        foreach(f IN LISTS libs app)
            execute_process(COMMAND codesign --force --sign - \"\${f}\" RESULT_VARIABLE res)
            if(NOT res EQUAL 0)
                message(FATAL_ERROR \"codesign failed on \${f}: \${res}\")
            endif()
        endforeach()" COMPONENT Etterna)
    if(WITH_CRASHPAD AND TARGET crashpad)
        install(FILES ${PROJECT_BINARY_DIR}/gn_crashpad/crashpad_handler
                COMPONENT Etterna DESTINATION ${INSTALL_DIR}
                PERMISSIONS OWNER_READ OWNER_WRITE OWNER_EXECUTE
                            GROUP_READ GROUP_EXECUTE
                            WORLD_READ WORLD_EXECUTE)
    endif()
endif()

# Universal Install Directories
## Files Only
install(FILES Songs/instructions.txt        COMPONENT Etterna DESTINATION "${ASSET_DIR}/Songs")
install(FILES Announcers/instructions.txt   COMPONENT Etterna DESTINATION "${ASSET_DIR}/Announcers")
install(FILES tools/update_bms_tables.py tools/update_bms_tables.bat COMPONENT Etterna DESTINATION "${ASSET_DIR}/tools")

## Essential Game Files
install(DIRECTORY Assets                    COMPONENT Etterna DESTINATION "${ASSET_DIR}")
install(DIRECTORY BackgroundEffects         COMPONENT Etterna DESTINATION "${ASSET_DIR}")
install(DIRECTORY BackgroundTransitions     COMPONENT Etterna DESTINATION "${ASSET_DIR}")
install(DIRECTORY BGAnimations              COMPONENT Etterna DESTINATION "${ASSET_DIR}")
install(DIRECTORY Data                      COMPONENT Etterna DESTINATION "${ASSET_DIR}")
# noteskins: only the Res Extensa one for 7K (the others are addons on the site), plus
# common (the shared fallback every noteskin ends on) and each other game's base
# "default" skin, so switching the game mode still finds a noteskin.
# kb7/default is required: every kb7 skin (res-extensa too) falls back to it, and
# without it no 7K noteskin loads and the options screen dies ("NoteSkins has no choices")
install(FILES NoteSkins/instructions.txt   COMPONENT Etterna DESTINATION "${ASSET_DIR}/NoteSkins")
foreach(nskin common/common kb7/default kb7/res-extensa dance/default pump/default beat/default popn/default)
    get_filename_component(nskin_game "${nskin}" DIRECTORY)
    install(DIRECTORY "NoteSkins/${nskin}"  COMPONENT Etterna DESTINATION "${ASSET_DIR}/NoteSkins/${nskin_game}"
                                            PATTERN "*.przed-*" EXCLUDE PATTERN "*.bak*" EXCLUDE)
endforeach()
install(DIRECTORY Scripts                   COMPONENT Etterna DESTINATION "${ASSET_DIR}")
# the Res Extensa, ECFN etterna and bms1.6 themes ship (plus _fallback, which they
# build on); other themes are addons on the site
install(DIRECTORY "Themes/_fallback" "Themes/Res Extensa" "Themes/ECFN etterna" "Themes/bms1.6"
                                            COMPONENT Etterna DESTINATION "${ASSET_DIR}/Themes"
                                            PATTERN "*.przed-*" EXCLUDE PATTERN "*.bak*" EXCLUDE)

# macOS frontend: native AppKit (Objective-C) over the shared session core.
# Built only on Apple hosts; verified by the macOS CI job.

if(NOT APPLE)
  return()
endif()

enable_language(OBJC)

# Same rendered art as the other frontends (tools/icons/make-icons.py), just
# packed as .icns instead of hicolor PNGs. Listing it as a source with a
# MACOSX_PACKAGE_LOCATION is what makes CMake copy it into Contents/Resources
# for both the Xcode and Ninja/Makefiles generators.
set(MACOS_ICON "${CMAKE_SOURCE_DIR}/data/icons/fujinet-go-adam.icns")
set_source_files_properties(${MACOS_ICON} PROPERTIES MACOSX_PACKAGE_LOCATION "Resources")

add_executable(fujinet-go-adam-macos MACOSX_BUNDLE
  main.m
  AppDelegate.m
  AccentColor.m
  SettingsWindow.m
  settings/SettingsForm.m
  settings/SettingsPanes.m
  settings/SettingsShell.m
  help/HelpWindow.m
  DisplayView.m
  KeyForward.m
  debugger/DebuggerWindow.m
  debugger/VideoTab.m
  controllers/ControllersWindow.m
  ${MACOS_ICON}
)
set_target_properties(fujinet-go-adam-macos PROPERTIES
  OUTPUT_NAME "FujiNet Go Adam"
  MACOSX_BUNDLE_INFO_PLIST "${CMAKE_CURRENT_SOURCE_DIR}/Info.plist.in"
  MACOSX_BUNDLE_ICON_FILE "fujinet-go-adam.icns"
)
target_link_libraries(fujinet-go-adam-macos PRIVATE
  adamsession
  "-framework Cocoa"
  "-framework CoreVideo"
  "-framework QuartzCore"
  "-framework Metal"        # the picture is a texture on a CAMetalLayer
  "-framework UniformTypeIdentifiers"
  "-framework WebKit"
)
target_compile_options(fujinet-go-adam-macos PRIVATE -Wall -Wextra -fobjc-arc)

# Pack the FujiNet runtime into the bundle: the dylib into
# Contents/Frameworks, the pristine runtime tree into
# Contents/Resources/fujinet (main.m hands both paths to the session). The
# runtime is built by this same build (cmake/FujiNetRuntime.cmake), so wait
# for it; a tree left by an earlier manual run of the script is used as-is.
if(TARGET fujinet-runtime)
  add_dependencies(fujinet-go-adam-macos fujinet-runtime)
endif()
if(TARGET fujinet-runtime OR EXISTS "${FUJINET_OUT}/libfujinet.dylib")
  add_custom_command(TARGET fujinet-go-adam-macos POST_BUILD
    COMMAND ${CMAKE_COMMAND} -E make_directory
            "$<TARGET_BUNDLE_CONTENT_DIR:fujinet-go-adam-macos>/Frameworks"
    COMMAND ${CMAKE_COMMAND} -E copy "${FUJINET_OUT}/libfujinet.dylib"
            "$<TARGET_BUNDLE_CONTENT_DIR:fujinet-go-adam-macos>/Frameworks/"
    COMMAND ${CMAKE_COMMAND} -E copy "${FUJINET_OUT}/fnconfig.ini"
            "$<TARGET_BUNDLE_CONTENT_DIR:fujinet-go-adam-macos>/Resources/fujinet/fnconfig.ini"
    COMMAND ${CMAKE_COMMAND} -E copy_directory "${FUJINET_OUT}/data"
            "$<TARGET_BUNDLE_CONTENT_DIR:fujinet-go-adam-macos>/Resources/fujinet/data"
    COMMAND ${CMAKE_COMMAND} -E copy_directory "${FUJINET_OUT}/SD"
            "$<TARGET_BUNDLE_CONTENT_DIR:fujinet-go-adam-macos>/Resources/fujinet/SD"
    COMMENT "Bundling the FujiNet runtime into the app"
  )
else()
  message(STATUS "macOS frontend: FujiNet runtime disabled; the app will run without FujiNet")
endif()

# The Settings window's panes: nothing cut off or overlapping. It leaves a
# picture of each in settings-pictures, which CI uploads.
add_executable(settings_test
  settings_test.m
  SettingsWindow.m
  settings/SettingsChecks.m
  settings/SettingsForm.m
  settings/SettingsPanes.m
  settings/SettingsShell.m
  help/HelpWindow.m
)
target_link_libraries(settings_test PRIVATE adamsession "-framework Cocoa")
target_include_directories(settings_test PRIVATE ${CMAKE_CURRENT_SOURCE_DIR})
target_compile_options(settings_test PRIVATE -Wall -Wextra -fobjc-arc)
add_test(NAME settings COMMAND settings_test "${CMAKE_BINARY_DIR}/settings-pictures")
set_tests_properties(settings PROPERTIES SKIP_RETURN_CODE 77 TIMEOUT 120)

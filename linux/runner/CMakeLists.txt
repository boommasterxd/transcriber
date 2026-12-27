cmake_minimum_required(VERSION 3.13)
project(runner LANGUAGES C CXX)

# Ubuntu 24.04 predates ext-data-control. Generate bindings from the
# unmodified wayland-protocols 1.44 definition (license in the XML).
pkg_check_modules(WAYLAND REQUIRED IMPORTED_TARGET wayland-client)
find_program(WAYLAND_SCANNER wayland-scanner)
if(NOT WAYLAND_SCANNER)
  message(FATAL_ERROR "wayland-scanner is required to build the Linux runner")
endif()
set(CONTROL_XML "${CMAKE_CURRENT_SOURCE_DIR}/ext-data-control-v1.xml")
set(CONTROL_BINDING "${CMAKE_CURRENT_BINARY_DIR}/ext-data-control-v1")
add_custom_command(
  OUTPUT "${CONTROL_BINDING}.h" "${CONTROL_BINDING}.c"
  COMMAND "${WAYLAND_SCANNER}" client-header "${CONTROL_XML}" "${CONTROL_BINDING}.h"
  COMMAND "${WAYLAND_SCANNER}" private-code "${CONTROL_XML}" "${CONTROL_BINDING}.c"
  DEPENDS "${CONTROL_XML}"
  VERBATIM
)

# Define the application target. To change its name, change BINARY_NAME in the
# top-level CMakeLists.txt, not the value here, or `flutter run` will no longer
# work.
#
# Any new source files that you add to the application should be added here.
add_executable(${BINARY_NAME}
  "main.cc"
  "login_start.cc"
  "my_application.cc"
  "background_notice.cc"
  "desktop_entry.cc"
  "desktop_host.cc"
  "desktop_insertion.cc"
  "editor.cc"
  "editor_decoration.cc"
  "editor_destination.cc"
  "editor_discovery.cc"
  "editor_field.cc"
  "editor_focus.cc"
  "editor_observer.cc"
  "editor_window.cc"
  "editor_x11.cc"
  "file_dialog.cc"
  "gnome_selection.cc"
  "idle_inhibitor.cc"
  "clipboard.cc"
  "overlay.cc"
  "pill_content.cc"
  "pcm_input.cc"
  "portal_clipboard.cc"
  "kde_clipboard.cc"
  "portal_keyboard.cc"
  "portal_pipe.cc"
  "pill_monitor.cc"
  "pill_position.cc"
  "pill_prompt.cc"
  "shortcuts.cc"
  "shortcut_portal.cc"
  "tray_icon.cc"
  "tray_item.cc"
  "tray_menu.cc"
  "wayland_copy.cc"
  "wayland_selection.cc"
  "wayland_paste.cc"
  "window_frame.cc"
  "${CONTROL_BINDING}.h"
  "${CONTROL_BINDING}.c"
  "${FLUTTER_MANAGED_DIR}/generated_plugin_registrant.cc"
)

# Apply the standard set of build settings. This can be removed for applications
# that need different build settings.
apply_standard_settings(${BINARY_NAME})

# Add preprocessor definitions for the application ID.
add_definitions(-DAPPLICATION_ID="${APPLICATION_ID}")

# Add dependency libraries. Add any application-specific dependencies here.
# Load the C++ runtime's unwinder before the engine's bundled LLVM symbols.
# Mixing the two aborts on a caught libsecret exception on Fedora.
target_link_libraries(${BINARY_NAME} PRIVATE
  "-Wl,--push-state,--no-as-needed" gcc_s "-Wl,--pop-state" flutter)
target_link_libraries(${BINARY_NAME} PRIVATE PkgConfig::GTK PkgConfig::ATSPI PkgConfig::X11)
target_link_libraries(${BINARY_NAME} PRIVATE PkgConfig::FONTCONFIG)
target_link_libraries(${BINARY_NAME} PRIVATE PkgConfig::GST_APP_INPUT PkgConfig::EI)
target_link_libraries(${BINARY_NAME} PRIVATE PkgConfig::WAYLAND)
target_include_directories(${BINARY_NAME} PRIVATE "${CMAKE_CURRENT_BINARY_DIR}")
if(LAYER_SHELL_FOUND)
  target_include_directories(${BINARY_NAME} PRIVATE ${LAYER_SHELL_INCLUDE_DIRS})
  target_link_libraries(${BINARY_NAME} PRIVATE ${CMAKE_DL_LIBS})
  target_compile_definitions(${BINARY_NAME} PRIVATE HAS_LAYER_SHELL=1)
endif()

target_include_directories(${BINARY_NAME} PRIVATE "${CMAKE_SOURCE_DIR}"
                                                   "${CMAKE_SOURCE_DIR}/../desktop")

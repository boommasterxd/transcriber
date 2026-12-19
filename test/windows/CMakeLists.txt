cmake_minimum_required(VERSION 3.14)
project(transcriber_windows_editor_test LANGUAGES CXX)

enable_testing()
set(RUNNER "${CMAKE_CURRENT_SOURCE_DIR}/../../windows/runner")
add_executable(editor_test
  editor_test.cpp
  "${RUNNER}/clipboard.cpp"
  "${RUNNER}/editor.cpp"
  "${RUNNER}/editor_destination.cpp"
  "${RUNNER}/editor_target.cpp"
)
target_include_directories(editor_test PRIVATE
  "${RUNNER}"
  "${CMAKE_CURRENT_SOURCE_DIR}/../../desktop"
)
target_compile_features(editor_test PRIVATE cxx_std_17)
target_compile_definitions(editor_test PRIVATE
  UNICODE _UNICODE NOMINMAX WINVER=0x0A00 _WIN32_WINNT=0x0A00
)
if(MSVC)
  target_compile_options(editor_test PRIVATE /W4 /WX /EHsc)
endif()
target_link_libraries(editor_test PRIVATE ole32 oleaut32 uiautomationcore user32)

add_test(NAME windows_editor COMMAND editor_test)
set_tests_properties(windows_editor PROPERTIES TIMEOUT 22)

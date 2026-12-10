if(CMAKE_CURRENT_SOURCE_DIR STREQUAL CMAKE_SOURCE_DIR)
  cmake_minimum_required(VERSION 3.14)
  project(varian_cli LANGUAGES CXX)
endif()

add_executable(varian_cli
  varian_cli.cpp
  varian_cli_arguments.cpp
  varian_cli_protocol.cpp
  ../../windows/runner/agent_cli_pipe.cpp
)
target_compile_features(varian_cli PRIVATE cxx_std_17)
target_compile_definitions(varian_cli PRIVATE UNICODE _UNICODE NOMINMAX)
target_include_directories(varian_cli PRIVATE
  "${CMAKE_CURRENT_SOURCE_DIR}"
  "${CMAKE_CURRENT_SOURCE_DIR}/../../windows/runner"
)
target_link_libraries(varian_cli PRIVATE advapi32)

if(MSVC)
  target_compile_options(varian_cli PRIVATE /W4 /WX /wd4100 /EHsc)
  target_compile_definitions(varian_cli PRIVATE "_HAS_EXCEPTIONS=0")
else()
  target_compile_options(varian_cli PRIVATE -Wall -Wextra -Werror)
endif()

option(VARIAN_BUILD_AGENT_CLI_TESTS "Build the Windows agent CLI tests" OFF)
if(VARIAN_BUILD_AGENT_CLI_TESTS)
  enable_testing()
  add_executable(varian_cli_tests
    tests/varian_cli_test.cpp
    varian_cli_arguments.cpp
    varian_cli_protocol.cpp
  )
  target_compile_features(varian_cli_tests PRIVATE cxx_std_17)
  target_compile_definitions(varian_cli_tests PRIVATE UNICODE _UNICODE NOMINMAX)
  if(MSVC)
    target_compile_options(varian_cli_tests PRIVATE /W4 /WX /wd4100 /EHsc)
    target_compile_definitions(varian_cli_tests PRIVATE "_HAS_EXCEPTIONS=0")
  else()
    target_compile_options(varian_cli_tests PRIVATE -Wall -Wextra -Werror)
  endif()
  add_test(NAME varian_cli_tests COMMAND varian_cli_tests)
endif()

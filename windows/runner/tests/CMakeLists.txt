cmake_minimum_required(VERSION 3.14)
project(agent_cli_pipe_tests LANGUAGES CXX)

add_executable(agent_cli_pipe_test
  agent_cli_pipe_test.cpp
  ../agent_cli_pipe.cpp
)
target_compile_features(agent_cli_pipe_test PRIVATE cxx_std_17)
target_compile_definitions(agent_cli_pipe_test PRIVATE UNICODE _UNICODE NOMINMAX)
target_link_libraries(agent_cli_pipe_test PRIVATE advapi32)

include(CTest)
add_test(NAME agent_cli_pipe_test COMMAND agent_cli_pipe_test)

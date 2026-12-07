# CMake generated Testfile for 
# Source directory: E:/Flutter Proyek/varian/cli/windows
# Build directory: E:/Flutter Proyek/varian/build-agent-cli-validation-20261125
# 
# This file includes the relevant testing commands required for 
# testing this directory and lists subdirectories to be tested as well.
if(CTEST_CONFIGURATION_TYPE MATCHES "^([Dd][Ee][Bb][Uu][Gg])$")
  add_test(varian_cli_tests "E:/Flutter Proyek/varian/build-agent-cli-validation-20261125/Debug/varian_cli_tests.exe")
  set_tests_properties(varian_cli_tests PROPERTIES  _BACKTRACE_TRIPLES "E:/Flutter Proyek/varian/cli/windows/CMakeLists.txt;43;add_test;E:/Flutter Proyek/varian/cli/windows/CMakeLists.txt;0;")
elseif(CTEST_CONFIGURATION_TYPE MATCHES "^([Rr][Ee][Ll][Ee][Aa][Ss][Ee])$")
  add_test(varian_cli_tests "E:/Flutter Proyek/varian/build-agent-cli-validation-20261125/Release/varian_cli_tests.exe")
  set_tests_properties(varian_cli_tests PROPERTIES  _BACKTRACE_TRIPLES "E:/Flutter Proyek/varian/cli/windows/CMakeLists.txt;43;add_test;E:/Flutter Proyek/varian/cli/windows/CMakeLists.txt;0;")
elseif(CTEST_CONFIGURATION_TYPE MATCHES "^([Mm][Ii][Nn][Ss][Ii][Zz][Ee][Rr][Ee][Ll])$")
  add_test(varian_cli_tests "E:/Flutter Proyek/varian/build-agent-cli-validation-20261125/MinSizeRel/varian_cli_tests.exe")
  set_tests_properties(varian_cli_tests PROPERTIES  _BACKTRACE_TRIPLES "E:/Flutter Proyek/varian/cli/windows/CMakeLists.txt;43;add_test;E:/Flutter Proyek/varian/cli/windows/CMakeLists.txt;0;")
elseif(CTEST_CONFIGURATION_TYPE MATCHES "^([Rr][Ee][Ll][Ww][Ii][Tt][Hh][Dd][Ee][Bb][Ii][Nn][Ff][Oo])$")
  add_test(varian_cli_tests "E:/Flutter Proyek/varian/build-agent-cli-validation-20261125/RelWithDebInfo/varian_cli_tests.exe")
  set_tests_properties(varian_cli_tests PROPERTIES  _BACKTRACE_TRIPLES "E:/Flutter Proyek/varian/cli/windows/CMakeLists.txt;43;add_test;E:/Flutter Proyek/varian/cli/windows/CMakeLists.txt;0;")
else()
  add_test(varian_cli_tests NOT_AVAILABLE)
endif()

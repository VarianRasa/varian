#ifndef VARIAN_CLI_ARGUMENTS_H_
#define VARIAN_CLI_ARGUMENTS_H_

#include <string>
#include <vector>

enum class VarianCliCommand { kAgent, kHelp, kInvalid };

struct VarianCliParseResult {
  VarianCliCommand command = VarianCliCommand::kInvalid;
  std::wstring error;
};

VarianCliParseResult ParseVarianCliArguments(
    const std::vector<std::wstring>& arguments);
bool ResolveSiblingAppPath(const std::wstring& cli_executable_path,
                           std::wstring* app_executable_path);
std::wstring BuildAppHostCommandLine(const std::wstring& app_executable_path);

#endif  // VARIAN_CLI_ARGUMENTS_H_

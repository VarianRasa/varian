#include "varian_cli_arguments.h"

#include <windows.h>

#include <filesystem>

VarianCliParseResult ParseVarianCliArguments(
    const std::vector<std::wstring>& arguments) {
  if (arguments.size() == 1 && arguments.front() == L"agent") {
    return {VarianCliCommand::kAgent, {}};
  }
  if (arguments.size() == 2 && arguments[0] == L"agent" &&
      arguments[1] == L"--help") {
    return {VarianCliCommand::kHelp, {}};
  }
  return {VarianCliCommand::kInvalid,
          L"Unknown command or argument. Use 'varian agent --help'."};
}

bool ResolveSiblingAppPath(const std::wstring& cli_executable_path,
                           std::wstring* app_executable_path) {
  if (app_executable_path == nullptr || cli_executable_path.empty()) {
    return false;
  }
  const std::filesystem::path cli_path(cli_executable_path);
  if (!cli_path.is_absolute() || cli_path.filename().empty()) return false;

  const std::filesystem::path app_path = cli_path.parent_path() / L"varian.exe";
  const DWORD attributes = ::GetFileAttributesW(app_path.c_str());
  if (attributes == INVALID_FILE_ATTRIBUTES ||
      (attributes & FILE_ATTRIBUTE_DIRECTORY) != 0) {
    return false;
  }
  *app_executable_path = app_path.wstring();
  return true;
}

std::wstring BuildAppHostCommandLine(const std::wstring& app_executable_path) {
  if (app_executable_path.empty()) return {};
  return L"\"" + app_executable_path + L"\" --varian-agent-host";
}

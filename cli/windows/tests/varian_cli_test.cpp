#include "../varian_cli_arguments.h"
#include "../varian_cli_protocol.h"

#include <windows.h>

#include <cstdlib>
#include <iostream>
#include <string>
#include <vector>

namespace {

void Check(bool condition) {
  if (!condition) {
    std::cerr << "Varian CLI test assertion failed.\n";
    std::abort();
  }
}

void TestArgumentParsing() {
  Check(ParseVarianCliArguments({L"agent"}).command ==
        VarianCliCommand::kAgent);
  Check(ParseVarianCliArguments({L"agent", L"--help"}).command ==
        VarianCliCommand::kHelp);
  Check(ParseVarianCliArguments({}).command == VarianCliCommand::kInvalid);
  Check(ParseVarianCliArguments({L"unknown"}).command ==
        VarianCliCommand::kInvalid);
  Check(ParseVarianCliArguments({L"agent", L"--app", L"other.exe"})
            .command == VarianCliCommand::kInvalid);
  Check(ParseVarianCliArguments({L"agent", L"--admin"}).command ==
        VarianCliCommand::kInvalid);
}

void TestSiblingResolutionWithSpacesAndMissingApp() {
  wchar_t temp_path[MAX_PATH]{};
  const DWORD temp_length = ::GetTempPathW(MAX_PATH, temp_path);
  Check(temp_length > 0 && temp_length < MAX_PATH);

  const std::wstring directory = std::wstring(temp_path) +
      L"Varian CLI Test With Spaces-" +
      std::to_wstring(::GetCurrentProcessId());
  Check(::CreateDirectoryW(directory.c_str(), nullptr) != FALSE);
  const std::wstring cli_path = directory + L"\\varian_cli.exe";
  const std::wstring expected_app_path = directory + L"\\varian.exe";
  std::wstring resolved_path;
  Check(!ResolveSiblingAppPath(cli_path, &resolved_path));

  HANDLE app = ::CreateFileW(expected_app_path.c_str(), GENERIC_WRITE, 0,
                             nullptr, CREATE_NEW, FILE_ATTRIBUTE_NORMAL,
                             nullptr);
  Check(app != INVALID_HANDLE_VALUE);
  ::CloseHandle(app);
  Check(ResolveSiblingAppPath(cli_path, &resolved_path));
  Check(resolved_path == expected_app_path);
  Check(BuildAppHostCommandLine(resolved_path) ==
        L"\"" + expected_app_path + L"\" --varian-agent-host");

  ::DeleteFileW(expected_app_path.c_str());
  ::RemoveDirectoryW(directory.c_str());
}

void TestApplicationFrameVersionAndCorrelation() {
  const auto hello = BuildAgentCliHelloFrame("request-1", "session-1");
  const std::string hello_json(hello.begin(), hello.end());
  Check(hello_json ==
        "{\"version\":1,\"requestId\":\"request-1\","
        "\"sessionId\":\"session-1\",\"type\":\"hello\","
        "\"payload\":{\"client\":\"varian_cli\"}}");
  Check(BuildAgentCliHelloFrame("request\"-1", "session-1").empty());

  const std::string ready_json =
      "{\"version\":1,\"requestId\":\"request-1\","
      "\"sessionId\":\"session-1\",\"type\":\"host_ready\","
      "\"payload\":{\"ready\":true}}";
  const std::vector<std::uint8_t> ready(ready_json.begin(), ready_json.end());
  Check(IsAgentCliHostReadyFrame(ready, "request-1", "session-1"));
  Check(!IsAgentCliHostReadyFrame(ready, "request-2", "session-1"));

  const std::string waiting_json =
      "{\"version\":1,\"requestId\":\"request-1\","
      "\"sessionId\":\"session-1\","
      "\"type\":\"host_waiting_for_app_ready\",\"payload\":{}}";
  const std::vector<std::uint8_t> waiting(waiting_json.begin(),
                                         waiting_json.end());
  Check(IsAgentCliHostWaitingFrame(waiting, "request-1", "session-1"));

  const std::string busy_json =
      "{\"version\":1,\"requestId\":\"request-1\","
      "\"sessionId\":\"session-1\",\"type\":\"session_busy\","
      "\"payload\":{\"active\":true}}";
  const std::vector<std::uint8_t> busy(busy_json.begin(), busy_json.end());
  Check(IsAgentCliSessionBusyFrame(busy, "request-1", "session-1"));
}

void TestInteractiveFrameBuildersAndParser() {
  const std::string prompt = "Create a note: \"Start here\"\nCaf\xc3\xa9";
  const auto prompt_frame =
      BuildAgentCliPromptFrame("request-2", "session-2", prompt);
  AgentCliFrameData parsed;
  Check(ParseAgentCliFrame(prompt_frame, &parsed));
  Check(parsed.type == "user_prompt");
  Check(parsed.request_id == "request-2");
  Check(parsed.session_id == "session-2");
  Check(parsed.payload_strings.at("prompt") == prompt);

  const auto heartbeat =
      BuildAgentCliHeartbeatFrame("request-3", "session-2");
  Check(ParseAgentCliFrame(heartbeat, &parsed));
  Check(parsed.type == "heartbeat");

  const auto approval = BuildAgentCliApprovalFrame(
      "request-4", "session-2", "approval-1", true);
  Check(std::string(approval.begin(), approval.end()) ==
        "{\"version\":1,\"requestId\":\"request-4\","
        "\"sessionId\":\"session-2\",\"type\":\"approval_response\","
        "\"payload\":{\"approvalId\":\"approval-1\",\"approved\":true}}");
  Check(ParseAgentCliFrame(approval, &parsed));
  Check(parsed.payload_strings.at("approvalId") == "approval-1");
  Check(parsed.payload_booleans.at("approved"));

  const auto cancel = BuildAgentCliCancelFrame("request-5", "session-2");
  Check(ParseAgentCliFrame(cancel, &parsed));
  Check(parsed.type == "cancel_turn");
  const auto end = BuildAgentCliEndSessionFrame("request-6", "session-2");
  Check(ParseAgentCliFrame(end, &parsed));
  Check(parsed.type == "end_session");

  const std::string event_json =
      "{\"version\":1,\"requestId\":\"turn-1\","
      "\"sessionId\":\"session-2\",\"type\":\"assistant_delta\","
      "\"payload\":{\"delta\":\"A \\ud83d\\udd0d\\ncanvas\","
      "\"nested\":{\"text\":\"brace } inside string\"}}}";
  const std::vector<std::uint8_t> event(event_json.begin(), event_json.end());
  Check(ParseAgentCliFrame(event, &parsed));
  Check(parsed.payload_strings.at("delta") == "A \xf0\x9f\x94\x8d\ncanvas");
  Check(parsed.payload_json.at("nested") ==
        "{\"text\":\"brace } inside string\"}");

  const std::vector<std::uint8_t> duplicate_keys(
      {'{', '"', 'v', 'e', 'r', 's', 'i', 'o', 'n', '"', ':', '1', ',',
       '"', 'v', 'e', 'r', 's', 'i', 'o', 'n', '"', ':', '1', '}'});
  Check(!ParseAgentCliFrame(duplicate_keys, &parsed));
  Check(BuildAgentCliPromptFrame("request-7", "session-2", "").empty());
  Check(BuildAgentCliPromptFrame("request-7", "session-2",
                                 std::string(4001, 'a'))
            .empty());
}

}  // namespace

int wmain() {
  TestArgumentParsing();
  TestSiblingResolutionWithSpacesAndMissingApp();
  TestApplicationFrameVersionAndCorrelation();
  TestInteractiveFrameBuildersAndParser();
  return EXIT_SUCCESS;
}

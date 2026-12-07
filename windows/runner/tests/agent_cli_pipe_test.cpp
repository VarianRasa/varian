#include "../agent_cli_pipe.h"

#include <aclapi.h>
#include <sddl.h>
#include <windows.h>

#include <cstdint>
#include <cstdlib>
#include <cstring>
#include <condition_variable>
#include <chrono>
#include <iostream>
#include <mutex>
#include <string>
#include <thread>
#include <vector>

namespace {

constexpr std::uint32_t kJsonFrameVersionOne = 1;

void Check(bool condition) {
  if (!condition) {
    std::cerr << "Agent CLI pipe test assertion failed.\n";
    std::abort();
  }
}

std::wstring CurrentUserSid() {
  HANDLE token = nullptr;
  if (!::OpenProcessToken(::GetCurrentProcess(), TOKEN_QUERY, &token)) return {};
  DWORD bytes = 0;
  ::GetTokenInformation(token, TokenUser, nullptr, 0, &bytes);
  if (::GetLastError() != ERROR_INSUFFICIENT_BUFFER || bytes == 0) {
    ::CloseHandle(token);
    return {};
  }
  std::vector<std::uint8_t> storage(bytes);
  if (!::GetTokenInformation(token, TokenUser, storage.data(), bytes, &bytes)) {
    ::CloseHandle(token);
    return {};
  }
  ::CloseHandle(token);

  LPWSTR sid = nullptr;
  const auto* user = reinterpret_cast<const TOKEN_USER*>(storage.data());
  if (!::ConvertSidToStringSidW(user->User.Sid, &sid)) return {};
  const std::wstring result(sid);
  ::LocalFree(sid);
  return result;
}

bool WriteExact(HANDLE pipe, const void* data, DWORD size) {
  const auto* bytes = static_cast<const std::uint8_t*>(data);
  DWORD offset = 0;
  while (offset < size) {
    DWORD written = 0;
    if (!::WriteFile(pipe, bytes + offset, size - offset, &written, nullptr) ||
        written == 0) {
      return false;
    }
    offset += written;
  }
  return true;
}

bool ReadExact(HANDLE pipe, void* data, DWORD size) {
  auto* bytes = static_cast<std::uint8_t*>(data);
  DWORD offset = 0;
  while (offset < size) {
    DWORD read = 0;
    if (!::ReadFile(pipe, bytes + offset, size - offset, &read, nullptr) ||
        read == 0) {
      return false;
    }
    offset += read;
  }
  return true;
}

HANDLE Connect(const std::wstring& name) {
  if (!::WaitNamedPipeW(name.c_str(), 2000)) return INVALID_HANDLE_VALUE;
  return ::CreateFileW(name.c_str(), GENERIC_READ | GENERIC_WRITE, 0, nullptr,
                       OPEN_EXISTING, FILE_ATTRIBUTE_NORMAL, nullptr);
}

std::vector<std::uint8_t> JsonFrame(const std::string& type,
                                    std::uint32_t json_frame_version =
                                        kJsonFrameVersionOne) {
  const std::string json = "{\"version\":" +
      std::to_string(json_frame_version) +
      ",\"requestId\":\"request-1\",\"sessionId\":\"session-1\","
      "\"type\":\"" + type + "\",\"payload\":{}}";
  return std::vector<std::uint8_t>(json.begin(), json.end());
}

void WriteFrame(HANDLE pipe, const std::vector<std::uint8_t>& frame) {
  const auto size = static_cast<std::uint32_t>(frame.size());
  Check(WriteExact(pipe, &size, sizeof(size)));
  Check(WriteExact(pipe, frame.data(), size));
}

std::vector<std::uint8_t> ReadFrame(HANDLE pipe) {
  std::uint32_t size = 0;
  Check(ReadExact(pipe, &size, sizeof(size)));
  Check(size > 0 && size <= AgentCliPipeServer::kMaxFrameBytes);
  std::vector<std::uint8_t> frame(size);
  Check(ReadExact(pipe, frame.data(), size));
  return frame;
}

void CompleteClientHandshake(HANDLE pipe,
                             const std::wstring& response_expected) {
  const std::wstring hello = AgentCliPipeServer::kHandshakeHello;
  const auto hello_bytes = static_cast<std::uint32_t>(hello.size() * sizeof(wchar_t));
  Check(WriteExact(pipe, &hello_bytes, sizeof(hello_bytes)));
  Check(WriteExact(pipe, hello.data(), hello_bytes));
  std::uint32_t response_bytes = 0;
  Check(ReadExact(pipe, &response_bytes, sizeof(response_bytes)));
  Check(response_bytes > 0 && response_bytes <= 256 * sizeof(wchar_t));
  Check(response_bytes % sizeof(wchar_t) == 0);
  std::wstring response(response_bytes / sizeof(wchar_t), L'\0');
  Check(ReadExact(pipe, response.data(), response_bytes));
  Check(response == response_expected);
}

std::wstring ReadHandshakeResponse(HANDLE pipe) {
  std::uint32_t response_bytes = 0;
  Check(ReadExact(pipe, &response_bytes, sizeof(response_bytes)));
  Check(response_bytes > 0 && response_bytes <= 256 * sizeof(wchar_t));
  Check(response_bytes % sizeof(wchar_t) == 0);
  std::wstring response(response_bytes / sizeof(wchar_t), L'\0');
  Check(ReadExact(pipe, response.data(), response_bytes));
  return response;
}

void TestSameUserRoundTrip() {
  const auto sid = CurrentUserSid();
  Check(!sid.empty());
  const std::wstring name = L"\\\\.\\pipe\\varian-agent-cli-test-roundtrip";
  AgentCliPipeServer server;
  Check(server.Start(name, sid));

  const auto request = JsonFrame("user_prompt");
  const auto response = JsonFrame("assistant_delta");
  bool server_ok = false;
  std::thread server_thread([&] {
    server_ok = server.WaitForClient();
    if (!server_ok) return;
    std::vector<std::uint8_t> received;
    server_ok = server.ReadFrame(&received) && received == request &&
                server.WriteFrame(response);
  });

  HANDLE client = Connect(name);
  Check(client != INVALID_HANDLE_VALUE);
  CompleteClientHandshake(client, AgentCliPipeServer::kHandshakeReady);
  WriteFrame(client, request);
  Check(ReadFrame(client) == response);
  ::CloseHandle(client);
  server_thread.join();
  Check(server_ok);
}

void TestPipeClientRoundTrip() {
  const auto sid = CurrentUserSid();
  Check(!sid.empty());
  const std::wstring name = L"\\\\.\\pipe\\varian-agent-cli-test-client";
  AgentCliPipeServer server;
  Check(server.Start(name, sid));

  const auto request = JsonFrame("hello");
  const auto response = JsonFrame("host_ready");
  bool server_ok = false;
  std::thread server_thread([&] {
    if (!server.WaitForClient()) return;
    std::vector<std::uint8_t> received;
    server_ok = server.ReadFrame(&received) && received == request &&
                server.WriteFrame(response);
  });

  AgentCliPipeClient client;
  Check(client.Connect(name, 1000));
  Check(client.IsConnected());
  Check(client.WriteFrame(request));
  std::vector<std::uint8_t> received;
  Check(client.ReadFrame(&received, 1000));
  Check(received == response);
  client.Close();
  server_thread.join();
  Check(server_ok);
}

void TestMultiplePipeInstancesAcceptConcurrentClients() {
  const auto sid = CurrentUserSid();
  Check(!sid.empty());
  const std::wstring name =
      L"\\\\.\\pipe\\varian-agent-cli-test-multiple-clients";
  AgentCliPipeServer first;
  AgentCliPipeServer second;
  Check(first.Start(name, sid));
  Check(second.Start(name, sid, false));

  const auto request_one = JsonFrame("hello_one");
  const auto request_two = JsonFrame("hello_two");
  const auto response = JsonFrame("host_ready");
  bool first_ok = false;
  bool second_ok = false;
  std::thread first_thread([&] {
    if (!first.WaitForClient()) return;
    std::vector<std::uint8_t> received;
    first_ok = first.ReadFrame(&received) &&
               (received == request_one || received == request_two) &&
               first.WriteFrame(response);
  });
  std::thread second_thread([&] {
    if (!second.WaitForClient()) return;
    std::vector<std::uint8_t> received;
    second_ok = second.ReadFrame(&received) &&
                (received == request_one || received == request_two) &&
                second.WriteFrame(response);
  });

  AgentCliPipeClient client_one;
  AgentCliPipeClient client_two;
  Check(client_one.Connect(name, 1000));
  Check(client_two.Connect(name, 1000));
  Check(client_one.WriteFrame(request_one));
  Check(client_two.WriteFrame(request_two));
  std::vector<std::uint8_t> received_one;
  std::vector<std::uint8_t> received_two;
  Check(client_one.ReadFrame(&received_one, 1000));
  Check(client_two.ReadFrame(&received_two, 1000));
  Check(received_one == response);
  Check(received_two == response);
  client_one.Close();
  client_two.Close();
  first_thread.join();
  second_thread.join();
  Check(first_ok && second_ok);
}

void TestApplicationHelloFrameReadTimesOut() {
  const auto sid = CurrentUserSid();
  Check(!sid.empty());
  const std::wstring name =
      L"\\\\.\\pipe\\varian-agent-cli-test-hello-timeout";
  AgentCliPipeServer server;
  Check(server.Start(name, sid));
  bool read_succeeded = true;
  std::thread server_thread([&] {
    if (!server.WaitForClient()) {
      read_succeeded = false;
      return;
    }
    std::vector<std::uint8_t> frame;
    read_succeeded = server.ReadFrameFor(&frame, 30);
  });
  AgentCliPipeClient client;
  Check(client.Connect(name, 1000));
  server_thread.join();
  Check(!read_succeeded);
  client.Close();
}

void TestRejectsOtherUserSid() {
  const auto sid = CurrentUserSid();
  Check(!sid.empty());
  const std::wstring other_user_sid =
      sid == L"S-1-0-0" ? L"S-1-0-1" : L"S-1-0-0";
  AgentCliPipeServer server;
  Check(!server.Start(L"\\\\.\\pipe\\varian-agent-cli-test-other-sid",
                      other_user_sid));
}

void TestRejectsPreexistingPipeInstance() {
  const auto sid = CurrentUserSid();
  Check(!sid.empty());
  const std::wstring name = L"\\\\.\\pipe\\varian-agent-cli-test-first-instance";
  AgentCliPipeServer first;
  AgentCliPipeServer second;
  Check(first.Start(name, sid));
  Check(!second.Start(name, sid));
}

void TestCurrentUserPipeNamesAreStableAndLocal() {
  const std::wstring pipe_name = AgentCliPipeServer::CurrentUserPipeName();
  Check(!pipe_name.empty());
  Check(pipe_name == AgentCliPipeServer::CurrentUserPipeName());
  Check(AgentCliPipeServer::IsLocalPipeName(pipe_name));
  Check(pipe_name.find(L"S-1-") == std::wstring::npos);
}

void TestCurrentUserInstanceLockRejectsSecondOwner() {
  HANDLE first = nullptr;
  Check(TryAcquireCurrentUserInstanceLock(&first) ==
        AgentCliInstanceLockResult::kAcquired);
  Check(first != nullptr);
  HANDLE second = nullptr;
  Check(TryAcquireCurrentUserInstanceLock(&second) ==
        AgentCliInstanceLockResult::kAlreadyRunning);
  Check(second == nullptr);
  ::CloseHandle(first);
}

void TestPipeDaclAllowsOnlyCurrentUser() {
  const auto sid_text = CurrentUserSid();
  Check(!sid_text.empty());
  const std::wstring name = L"\\\\.\\pipe\\varian-agent-cli-test-dacl";
  AgentCliPipeServer server;
  Check(server.Start(name, sid_text));
  HANDLE client = Connect(name);
  Check(client != INVALID_HANDLE_VALUE);

  HANDLE server_pipe = server.ServerPipeHandleForTesting();
  Check(server_pipe != INVALID_HANDLE_VALUE);
  PSECURITY_DESCRIPTOR descriptor = nullptr;
  Check(::GetSecurityInfo(server_pipe, SE_KERNEL_OBJECT,
                         DACL_SECURITY_INFORMATION, nullptr, nullptr, nullptr,
                         nullptr, &descriptor) == ERROR_SUCCESS);
  BOOL dacl_present = FALSE;
  BOOL dacl_defaulted = FALSE;
  PACL dacl = nullptr;
  Check(::GetSecurityDescriptorDacl(descriptor, &dacl_present, &dacl,
                                    &dacl_defaulted) != FALSE);
  Check(dacl_present && dacl != nullptr);

  PSID current_sid = nullptr;
  Check(::ConvertStringSidToSidW(sid_text.c_str(), &current_sid) != FALSE);
  std::size_t allow_count = 0;
  for (DWORD index = 0; index < dacl->AceCount; ++index) {
    void* raw_ace = nullptr;
    Check(::GetAce(dacl, index, &raw_ace) != FALSE);
    const auto* header = static_cast<const ACE_HEADER*>(raw_ace);
    if (header->AceType == ACCESS_ALLOWED_ACE_TYPE) {
      const auto* ace = static_cast<const ACCESS_ALLOWED_ACE*>(raw_ace);
      const auto* ace_sid = const_cast<DWORD*>(&ace->SidStart);
      Check(::EqualSid(current_sid, ace_sid) != FALSE);
      ++allow_count;
    }
  }
  Check(allow_count == 1);
  ::LocalFree(current_sid);
  ::LocalFree(descriptor);
  ::CloseHandle(client);
  server.Stop();
}

void TestRejectsInvalidLength(const std::wstring& name,
                              std::uint32_t invalid_size) {
  const auto sid = CurrentUserSid();
  Check(!sid.empty());
  AgentCliPipeServer server;
  Check(server.Start(name, sid));
  bool accepted = true;
  std::thread server_thread([&] {
    std::vector<std::uint8_t> frame;
    accepted = server.WaitForClient() && server.ReadFrame(&frame);
  });
  HANDLE client = Connect(name);
  Check(client != INVALID_HANDLE_VALUE);
  CompleteClientHandshake(client, AgentCliPipeServer::kHandshakeReady);
  Check(WriteExact(client, &invalid_size, sizeof(invalid_size)));
  server_thread.join();
  ::CloseHandle(client);
  Check(!accepted);
}

void TestForwardToRunningInstance() {
  const auto sid = CurrentUserSid();
  Check(!sid.empty());
  const std::wstring name = L"\\\\.\\pipe\\varian-agent-cli-test-forward";
  AgentCliPipeServer server;
  Check(server.Start(name, sid));
  const auto request = JsonFrame("user_prompt");
  bool received_request = false;
  std::thread server_thread([&] {
    Check(server.WaitForClient());
    Check(server.IsConnected());
    std::vector<std::uint8_t> frame;
    received_request = server.ReadFrame(&frame) && frame == request;
  });
  Check(AgentCliPipeServer::ForwardToRunningInstance(
      name, AgentCliPipeServer::kProtocolVersion, request));
  server_thread.join();
  Check(received_request);
}

void TestServerRejectsIncompatibleHello() {
  const auto sid = CurrentUserSid();
  Check(!sid.empty());
  const std::wstring name = L"\\\\.\\pipe\\varian-agent-cli-test-incompatible";
  AgentCliPipeServer server;
  Check(server.Start(name, sid));
  bool accepted = true;
  std::thread server_thread([&] { accepted = server.WaitForClient(); });
  HANDLE client = Connect(name);
  Check(client != INVALID_HANDLE_VALUE);
  std::wstring incompatible = AgentCliPipeServer::kHandshakeHello;
  incompatible.front() = L'X';
  const auto hello_bytes = static_cast<std::uint32_t>(
      incompatible.size() * sizeof(wchar_t));
  Check(WriteExact(client, &hello_bytes, sizeof(hello_bytes)));
  Check(WriteExact(client, incompatible.data(), hello_bytes));
  Check(ReadHandshakeResponse(client) ==
        AgentCliPipeServer::kHandshakeRejectedName);
  ::CloseHandle(client);
  server_thread.join();
  Check(!accepted);
  Check(!server.IsConnected());
}

void TestServerRejectsMalformedHelloLength() {
  const auto sid = CurrentUserSid();
  Check(!sid.empty());
  const std::wstring name =
      L"\\\\.\\pipe\\varian-agent-cli-test-malformed-hello-length";
  AgentCliPipeServer server;
  Check(server.Start(name, sid));
  bool accepted = true;
  std::thread server_thread([&] { accepted = server.WaitForClient(); });
  HANDLE client = Connect(name);
  Check(client != INVALID_HANDLE_VALUE);
  const std::uint32_t malformed_hello_bytes = 0;
  Check(WriteExact(client, &malformed_hello_bytes,
                   sizeof(malformed_hello_bytes)));
  Check(ReadHandshakeResponse(client) ==
        AgentCliPipeServer::kHandshakeRejectedName);
  ::CloseHandle(client);
  server_thread.join();
  Check(!accepted);
  Check(!server.IsConnected());
}

void TestForwardPreservesOpaqueJsonFrame() {
  const auto sid = CurrentUserSid();
  Check(!sid.empty());
  const std::wstring name = L"\\\\.\\pipe\\varian-agent-cli-test-opaque-frame";
  AgentCliPipeServer server;
  Check(server.Start(name, sid));
  bool server_connected = false;
  std::vector<std::uint8_t> received;
  std::thread server_thread([&] {
    server_connected = server.WaitForClient();
    if (server_connected) server.ReadFrame(&received);
  });
  const auto opaque_frame = JsonFrame("user_prompt", 2);
  const bool forwarded = AgentCliPipeServer::ForwardToRunningInstance(
      name, AgentCliPipeServer::kProtocolVersion, opaque_frame);
  server_thread.join();
  Check(forwarded);
  Check(server_connected);
  Check(received == opaque_frame);
}

void TestForwardRejectsUnsupportedTransportVersion() {
  const auto sid = CurrentUserSid();
  Check(!sid.empty());
  const std::wstring name =
      L"\\\\.\\pipe\\varian-agent-cli-test-unsupported-transport";
  AgentCliPipeServer server;
  Check(server.Start(name, sid));
  bool accepted = true;
  std::thread server_thread([&] { accepted = server.WaitForClient(); });
  const bool forwarded = AgentCliPipeServer::ForwardToRunningInstance(
      name, AgentCliPipeServer::kProtocolVersion + 1,
      JsonFrame("user_prompt", kJsonFrameVersionOne));
  server.Stop();
  server_thread.join();
  Check(!forwarded);
  Check(!accepted);
}

void TestForwardTimesOutWhenHostDoesNotRespond() {
  const std::wstring name =
      L"\\\\.\\pipe\\varian-agent-cli-test-silent-host";
  HANDLE pipe = ::CreateNamedPipeW(
      name.c_str(), PIPE_ACCESS_DUPLEX,
      PIPE_TYPE_BYTE | PIPE_READMODE_BYTE | PIPE_WAIT |
          PIPE_REJECT_REMOTE_CLIENTS,
      1, 4096, 4096, 0, nullptr);
  Check(pipe != INVALID_HANDLE_VALUE);

  bool received_hello = false;
  std::thread server_thread([&] {
    const BOOL connected = ::ConnectNamedPipe(pipe, nullptr);
    if (!connected && ::GetLastError() != ERROR_PIPE_CONNECTED) return;
    std::uint32_t hello_bytes = 0;
    if (!ReadExact(pipe, &hello_bytes, sizeof(hello_bytes)) ||
        hello_bytes == 0 || hello_bytes > 256 * sizeof(wchar_t)) {
      return;
    }
    std::vector<std::uint8_t> hello(hello_bytes);
    if (!ReadExact(pipe, hello.data(), hello_bytes)) return;
    received_hello = true;

    std::this_thread::sleep_for(std::chrono::milliseconds(1500));
    const std::wstring ready = AgentCliPipeServer::kHandshakeReady;
    const auto ready_bytes =
        static_cast<std::uint32_t>(ready.size() * sizeof(wchar_t));
    WriteExact(pipe, &ready_bytes, sizeof(ready_bytes));
    WriteExact(pipe, ready.data(), ready_bytes);
  });

  const bool forwarded = AgentCliPipeServer::ForwardToRunningInstance(
      name, AgentCliPipeServer::kProtocolVersion, JsonFrame("user_prompt"));
  server_thread.join();
  ::DisconnectNamedPipe(pipe);
  ::CloseHandle(pipe);
  Check(received_hello);
  Check(!forwarded);
}

void TestForwardFailsWithoutRunningInstance() {
  const auto request = JsonFrame("user_prompt");
  Check(!AgentCliPipeServer::ForwardToRunningInstance(
      L"\\\\.\\pipe\\varian-agent-cli-test-absent",
      AgentCliPipeServer::kProtocolVersion, request));
  Check(!AgentCliPipeServer::ForwardToRunningInstance(
      L"\\\\remote\\pipe\\varian-agent-cli-test-remote",
      AgentCliPipeServer::kProtocolVersion, request));
}

void TestRejectsNonLocalPipeNames() {
  std::wstring embedded_null = L"\\\\.\\pipe\\varian-agent-cli-local";
  embedded_null.push_back(L'\0');
  embedded_null.append(L"-suffix");
  Check(AgentCliPipeServer::IsLocalPipeNameForTesting(
      L"\\\\.\\pipe\\varian-agent-cli-local"));
  Check(!AgentCliPipeServer::IsLocalPipeNameForTesting(
      L"\\\\remote\\pipe\\varian-agent-cli-remote"));
  Check(!AgentCliPipeServer::IsLocalPipeNameForTesting(
      L"\\\\.\\pipe\\varian\\nested"));
  Check(!AgentCliPipeServer::IsLocalPipeNameForTesting(embedded_null));
}

void TestRejectsInvalidLengths() {
  TestRejectsInvalidLength(L"\\\\.\\pipe\\varian-agent-cli-test-zero",
                           0);
  TestRejectsInvalidLength(
      L"\\\\.\\pipe\\varian-agent-cli-test-oversized",
      AgentCliPipeServer::kMaxFrameBytes + 1);
}

void TestDisconnectEndsFrameRead() {
  const auto sid = CurrentUserSid();
  Check(!sid.empty());
  const std::wstring name = L"\\\\.\\pipe\\varian-agent-cli-test-disconnect";
  AgentCliPipeServer server;
  Check(server.Start(name, sid));
  bool read_succeeded = true;
  std::mutex read_mutex;
  std::condition_variable read_condition;
  bool read_started = false;
  std::thread server_thread([&] {
    if (!server.WaitForClient()) {
      read_succeeded = false;
      return;
    }
    std::vector<std::uint8_t> frame;
    read_succeeded = server.ReadFrameForTesting(&frame, [&] {
      {
        std::lock_guard<std::mutex> lock(read_mutex);
        read_started = true;
      }
      read_condition.notify_one();
    });
  });
  HANDLE client = Connect(name);
  Check(client != INVALID_HANDLE_VALUE);
  CompleteClientHandshake(client, AgentCliPipeServer::kHandshakeReady);
  {
    std::unique_lock<std::mutex> lock(read_mutex);
    read_condition.wait(lock, [&] { return read_started; });
  }
  ::CloseHandle(client);
  server_thread.join();
  Check(!read_succeeded);
}

void TestStopWakesPendingConnect() {
  const auto sid = CurrentUserSid();
  Check(!sid.empty());
  const std::wstring name = L"\\\\.\\pipe\\varian-agent-cli-test-stop";
  AgentCliPipeServer server;
  Check(server.Start(name, sid));
  std::mutex wait_mutex;
  std::condition_variable wait_condition;
  bool wait_started = false;
  bool connected = true;
  std::thread server_thread([&] {
    connected = server.WaitForClientForTesting([&] {
      {
        std::lock_guard<std::mutex> lock(wait_mutex);
        wait_started = true;
      }
      wait_condition.notify_one();
    });
  });
  {
    std::unique_lock<std::mutex> lock(wait_mutex);
    wait_condition.wait(lock, [&] { return wait_started; });
  }
  server.Stop();
  server_thread.join();
  Check(!connected);
}

}  // namespace

int main() {
  TestCurrentUserPipeNamesAreStableAndLocal();
  TestCurrentUserInstanceLockRejectsSecondOwner();
  TestSameUserRoundTrip();
  TestPipeClientRoundTrip();
  TestMultiplePipeInstancesAcceptConcurrentClients();
  TestApplicationHelloFrameReadTimesOut();
  TestForwardToRunningInstance();
  TestServerRejectsIncompatibleHello();
  TestServerRejectsMalformedHelloLength();
  TestForwardPreservesOpaqueJsonFrame();
  TestForwardRejectsUnsupportedTransportVersion();
  TestForwardTimesOutWhenHostDoesNotRespond();
  TestForwardFailsWithoutRunningInstance();
  TestRejectsNonLocalPipeNames();
  TestRejectsOtherUserSid();
  TestRejectsPreexistingPipeInstance();
  TestPipeDaclAllowsOnlyCurrentUser();
  TestRejectsInvalidLengths();
  TestDisconnectEndsFrameRead();
  TestStopWakesPendingConnect();
  std::cout << "Agent CLI pipe tests passed.\n";
  return 0;
}

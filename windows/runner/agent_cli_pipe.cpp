#include "agent_cli_pipe.h"

#include <aclapi.h>
#include <sddl.h>

#include <algorithm>
#include <cstring>
#include <iomanip>
#include <limits>
#include <sstream>
#include <vector>

namespace {

constexpr DWORD kForwardPipeIoTimeoutMs = 1000;

bool TransferExactWithTimeout(HANDLE pipe, void* data, std::uint32_t bytes,
                              bool write,
                              DWORD timeout_ms = kForwardPipeIoTimeoutMs) {
  auto* cursor = static_cast<std::uint8_t*>(data);
  std::uint32_t offset = 0;
  while (offset < bytes) {
    OVERLAPPED operation{};
    operation.hEvent = ::CreateEventW(nullptr, TRUE, FALSE, nullptr);
    if (operation.hEvent == nullptr) return false;

    DWORD written = 0;
    const DWORD remaining = bytes - offset;
    const BOOL started = write
        ? ::WriteFile(pipe, cursor + offset, remaining, &written, &operation)
        : ::ReadFile(pipe, cursor + offset, remaining, &written, &operation);
    if (!started) {
      const DWORD error = ::GetLastError();
      if (error != ERROR_IO_PENDING) {
        ::CloseHandle(operation.hEvent);
        return false;
      }
      const DWORD wait_result =
          ::WaitForSingleObject(operation.hEvent, timeout_ms);
      if (wait_result != WAIT_OBJECT_0 ||
          !::GetOverlappedResult(pipe, &operation, &written, FALSE)) {
        ::CancelIoEx(pipe, &operation);
        ::WaitForSingleObject(operation.hEvent, INFINITE);
        ::GetOverlappedResult(pipe, &operation, &written, FALSE);
        ::CloseHandle(operation.hEvent);
        return false;
      }
    }
    ::CloseHandle(operation.hEvent);
    if (written == 0) return false;
    offset += written;
  }
  return true;
}

bool WriteExactWithTimeout(HANDLE pipe, const void* data,
                           std::uint32_t bytes,
                           DWORD timeout_ms = kForwardPipeIoTimeoutMs) {
  return TransferExactWithTimeout(pipe, const_cast<void*>(data), bytes, true,
                                  timeout_ms);
}

bool ReadExactWithTimeout(HANDLE pipe, void* data, std::uint32_t bytes,
                          DWORD timeout_ms = kForwardPipeIoTimeoutMs) {
  return TransferExactWithTimeout(pipe, data, bytes, false, timeout_ms);
}

struct LocalSecurityDescriptor {
  PSECURITY_DESCRIPTOR descriptor = nullptr;
  ~LocalSecurityDescriptor() {
    if (descriptor != nullptr) ::LocalFree(descriptor);
  }
};

struct LocalSecurityAttributes {
  SECURITY_ATTRIBUTES attributes{};
};

bool CanonicalCurrentUserSid(const std::wstring& input, std::wstring* output) {
  if (output == nullptr) return false;
  PSID requested_sid = nullptr;
  if (!::ConvertStringSidToSidW(input.c_str(), &requested_sid)) return false;

  HANDLE token = nullptr;
  if (!::OpenProcessToken(::GetCurrentProcess(), TOKEN_QUERY, &token)) {
    ::LocalFree(requested_sid);
    return false;
  }
  DWORD bytes = 0;
  ::GetTokenInformation(token, TokenUser, nullptr, 0, &bytes);
  bool matches = false;
  if (::GetLastError() == ERROR_INSUFFICIENT_BUFFER && bytes > 0) {
    std::vector<std::uint8_t> storage(bytes);
    if (::GetTokenInformation(token, TokenUser, storage.data(), bytes, &bytes)) {
      const auto* user = reinterpret_cast<const TOKEN_USER*>(storage.data());
      matches = ::IsValidSid(requested_sid) &&
                ::IsValidSid(user->User.Sid) &&
                ::EqualSid(requested_sid, user->User.Sid);
    }
  }
  ::CloseHandle(token);
  if (!matches) {
    ::LocalFree(requested_sid);
    return false;
  }

  LPWSTR canonical = nullptr;
  if (!::ConvertSidToStringSidW(requested_sid, &canonical)) {
    ::LocalFree(requested_sid);
    return false;
  }
  *output = canonical;
  ::LocalFree(canonical);
  return true;
}

std::wstring CurrentUserSessionIdentity() {
  HANDLE token = nullptr;
  if (!::OpenProcessToken(::GetCurrentProcess(), TOKEN_QUERY, &token)) {
    return {};
  }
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

  const auto* user = reinterpret_cast<const TOKEN_USER*>(storage.data());
  LPWSTR sid_text = nullptr;
  if (!::ConvertSidToStringSidW(user->User.Sid, &sid_text)) return {};
  const std::wstring sid(sid_text);
  ::LocalFree(sid_text);

  std::uint64_t hash = 14695981039346656037ULL;
  for (const wchar_t character : sid) {
    const auto code_unit = static_cast<std::uint16_t>(character);
    hash ^= static_cast<std::uint8_t>(code_unit & 0xff);
    hash *= 1099511628211ULL;
    hash ^= static_cast<std::uint8_t>(code_unit >> 8);
    hash *= 1099511628211ULL;
  }

  DWORD session_id = 0;
  if (!::ProcessIdToSessionId(::GetCurrentProcessId(), &session_id)) return {};
  std::wostringstream identity;
  identity << std::hex << std::setw(16) << std::setfill(L'0') << hash
           << L'-' << std::dec << session_id;
  return identity.str();
}

std::wstring CurrentUserSidText() {
  HANDLE token = nullptr;
  if (!::OpenProcessToken(::GetCurrentProcess(), TOKEN_QUERY, &token)) {
    return {};
  }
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

  const auto* user = reinterpret_cast<const TOKEN_USER*>(storage.data());
  LPWSTR sid_text = nullptr;
  if (!::ConvertSidToStringSidW(user->User.Sid, &sid_text)) return {};
  const std::wstring sid(sid_text);
  ::LocalFree(sid_text);
  return sid;
}

std::wstring CurrentUserInstanceLockDirectory() {
  const DWORD required = ::GetEnvironmentVariableW(L"LOCALAPPDATA", nullptr, 0);
  if (required <= 1) return {};
  std::vector<wchar_t> local_app_data(required);
  const DWORD length = ::GetEnvironmentVariableW(
      L"LOCALAPPDATA", local_app_data.data(),
      static_cast<DWORD>(local_app_data.size()));
  if (length == 0 || length >= local_app_data.size()) return {};

  std::wstring path(local_app_data.data(), length);
  while (path.size() > 3 && (path.back() == L'\\' || path.back() == L'/')) {
    path.pop_back();
  }
  return path + L"\\Varian";
}

bool NamedPipeServerMatchesCurrentUser(HANDLE pipe) {
  // GetNamedPipeServerProcessId expects a server-side CreateNamedPipe handle.
  // The client instead checks the pipe object's owner through its READ_CONTROL
  // handle before trusting the transport handshake.
  PSID pipe_owner = nullptr;
  PSECURITY_DESCRIPTOR descriptor = nullptr;
  const DWORD security_result = ::GetSecurityInfo(
      pipe, SE_KERNEL_OBJECT, OWNER_SECURITY_INFORMATION, &pipe_owner, nullptr,
      nullptr, nullptr, &descriptor);
  if (security_result != ERROR_SUCCESS) {
    if (descriptor != nullptr) ::LocalFree(descriptor);
    return false;
  }

  HANDLE token = nullptr;
  if (!::OpenProcessToken(::GetCurrentProcess(), TOKEN_QUERY, &token)) {
    ::LocalFree(descriptor);
    return false;
  }
  auto read_sid = [](HANDLE current_token, TOKEN_INFORMATION_CLASS kind,
                     std::vector<std::uint8_t>* storage) -> PSID {
    DWORD bytes = 0;
    ::GetTokenInformation(current_token, kind, nullptr, 0, &bytes);
    if (::GetLastError() != ERROR_INSUFFICIENT_BUFFER || bytes == 0) {
      return nullptr;
    }
    storage->resize(bytes);
    if (!::GetTokenInformation(current_token, kind, storage->data(), bytes,
                               &bytes)) {
      return nullptr;
    }
    if (kind == TokenUser) {
      const auto* user = reinterpret_cast<const TOKEN_USER*>(storage->data());
      return user->User.Sid;
    }
    const auto* owner = reinterpret_cast<const TOKEN_OWNER*>(storage->data());
    return owner->Owner;
  };

  std::vector<std::uint8_t> user_storage;
  std::vector<std::uint8_t> owner_storage;
  PSID user_sid = read_sid(token, TokenUser, &user_storage);
  PSID default_owner_sid = read_sid(token, TokenOwner, &owner_storage);
  ::CloseHandle(token);

  const bool matches =
      pipe_owner != nullptr && ::IsValidSid(pipe_owner) &&
      ((user_sid != nullptr && ::IsValidSid(user_sid) &&
        ::EqualSid(pipe_owner, user_sid)) ||
       (default_owner_sid != nullptr && ::IsValidSid(default_owner_sid) &&
        ::EqualSid(pipe_owner, default_owner_sid)));
  ::LocalFree(descriptor);
  return matches;
}

}  // namespace

AgentCliPipeServer::~AgentCliPipeServer() { Stop(); }

bool AgentCliPipeServer::IsLocalPipeNameForTesting(
    const std::wstring& pipe_name) {
  return IsLocalPipeName(pipe_name);
}

bool AgentCliPipeServer::IsLocalPipeName(const std::wstring& pipe_name) {
  constexpr wchar_t kPrefix[] = L"\\\\.\\pipe\\";
  constexpr size_t kPrefixLength = sizeof(kPrefix) / sizeof(kPrefix[0]) - 1;
  if (pipe_name.size() <= kPrefixLength ||
      pipe_name.compare(0, kPrefixLength, kPrefix) != 0 ||
      pipe_name.find(L'\0') != std::wstring::npos ||
      pipe_name.find_first_of(L"\\/\r\n", kPrefixLength) !=
          std::wstring::npos) {
    return false;
  }
  const auto suffix = pipe_name.substr(kPrefixLength);
  return suffix != L"." && suffix != L"..";
}

std::wstring AgentCliPipeServer::CurrentUserPipeName() {
  const std::wstring identity = CurrentUserSessionIdentity();
  return identity.empty() ? std::wstring()
                          : L"\\\\.\\pipe\\varian-agent-cli-" + identity;
}

std::wstring AgentCliPipeServer::CurrentUserSid() {
  return CurrentUserSidText();
}

AgentCliInstanceLockResult TryAcquireCurrentUserInstanceLock(
    HANDLE* instance_lock) {
  if (instance_lock == nullptr) return AgentCliInstanceLockResult::kError;
  *instance_lock = nullptr;

  const std::wstring directory = CurrentUserInstanceLockDirectory();
  if (directory.empty()) return AgentCliInstanceLockResult::kError;
  if (!::CreateDirectoryW(directory.c_str(), nullptr) &&
      ::GetLastError() != ERROR_ALREADY_EXISTS) {
    return AgentCliInstanceLockResult::kError;
  }
  const DWORD directory_attributes = ::GetFileAttributesW(directory.c_str());
  if (directory_attributes == INVALID_FILE_ATTRIBUTES ||
      (directory_attributes & FILE_ATTRIBUTE_DIRECTORY) == 0 ||
      (directory_attributes & FILE_ATTRIBUTE_REPARSE_POINT) != 0) {
    return AgentCliInstanceLockResult::kError;
  }

  DWORD session_id = 0;
  if (!::ProcessIdToSessionId(::GetCurrentProcessId(), &session_id)) {
    return AgentCliInstanceLockResult::kError;
  }
  const std::wstring lock_path =
      directory + L"\\agent-host-" + std::to_wstring(session_id) +
      L".instance.lock";
  HANDLE lock = ::CreateFileW(lock_path.c_str(), GENERIC_READ | GENERIC_WRITE,
                              0, nullptr, OPEN_ALWAYS, FILE_ATTRIBUTE_NORMAL,
                              nullptr);
  if (lock == INVALID_HANDLE_VALUE) {
    const DWORD error = ::GetLastError();
    if (error == ERROR_SHARING_VIOLATION || error == ERROR_LOCK_VIOLATION) {
      return AgentCliInstanceLockResult::kAlreadyRunning;
    }
    return AgentCliInstanceLockResult::kError;
  }
  *instance_lock = lock;
  return AgentCliInstanceLockResult::kAcquired;
}

bool AgentCliPipeServer::Start(const std::wstring& pipe_name,
                               const std::wstring& current_user_sid,
                               bool first_instance) {
  {
    std::lock_guard<std::mutex> lock(mutex_);
    if (started_) return false;
  }
  std::wstring canonical_sid;
  if (!IsLocalPipeName(pipe_name) ||
      !CanonicalCurrentUserSid(current_user_sid, &canonical_sid)) {
    return false;
  }
  if (pipe_name.find(L'\0') != std::wstring::npos) return false;

  const std::wstring sddl = L"D:P(A;;GA;;;" + canonical_sid + L")";
  LocalSecurityDescriptor descriptor;
  if (!::ConvertStringSecurityDescriptorToSecurityDescriptorW(
          sddl.c_str(), SDDL_REVISION_1, &descriptor.descriptor, nullptr)) {
    return false;
  }

  LocalSecurityAttributes attributes;
  attributes.attributes.nLength = sizeof(SECURITY_ATTRIBUTES);
  attributes.attributes.lpSecurityDescriptor = descriptor.descriptor;
  attributes.attributes.bInheritHandle = FALSE;

  HANDLE stop_event = ::CreateEventW(nullptr, TRUE, FALSE, nullptr);
  if (stop_event == nullptr) return false;

  const DWORD open_mode =
      kServerOpenMode | (first_instance ? FILE_FLAG_FIRST_PIPE_INSTANCE : 0);
  HANDLE pipe = ::CreateNamedPipeW(
      pipe_name.c_str(),
      open_mode,
      kServerPipeMode,
      kMaxPipeInstances,
      kMaxFrameBytes,
      kMaxFrameBytes,
      0,
      &attributes.attributes);
  if (pipe == INVALID_HANDLE_VALUE) {
    ::CloseHandle(stop_event);
    return false;
  }

  std::lock_guard<std::mutex> lock(mutex_);
  if (started_) {
    ::DisconnectNamedPipe(pipe);
    ::CloseHandle(pipe);
    ::CloseHandle(stop_event);
    return false;
  }
  pipe_name_ = pipe_name;
  pipe_ = pipe;
  stop_event_ = stop_event;
  started_ = true;
  stopped_ = false;
  connected_ = false;
  return true;
}

void AgentCliPipeServer::Stop() {
  HANDLE pipe = INVALID_HANDLE_VALUE;
  HANDLE stop_event = nullptr;
  {
    std::unique_lock<std::mutex> lock(mutex_);
    if (!started_) return;
    stopped_ = true;
    pipe = pipe_;
    stop_event = stop_event_;
    pipe_ = INVALID_HANDLE_VALUE;
    stop_event_ = nullptr;
    ::SetEvent(stop_event);
    if (pipe != INVALID_HANDLE_VALUE) ::CancelIoEx(pipe, nullptr);
    operations_finished_.wait(lock, [this] { return active_operations_ == 0; });
    started_ = false;
    connected_ = false;
    pipe_name_.clear();
  }
  if (pipe != INVALID_HANDLE_VALUE) {
    ::DisconnectNamedPipe(pipe);
    ::CloseHandle(pipe);
  }
  if (stop_event != nullptr) ::CloseHandle(stop_event);
}

bool AgentCliPipeServer::BeginOperation(HANDLE* pipe, HANDLE* stop_event,
                                        bool require_connected) {
  std::lock_guard<std::mutex> lock(mutex_);
  if (!started_ || stopped_ || pipe_ == INVALID_HANDLE_VALUE ||
      stop_event_ == nullptr || (require_connected && !connected_)) {
    return false;
  }
  ++active_operations_;
  *pipe = pipe_;
  *stop_event = stop_event_;
  return true;
}

void AgentCliPipeServer::EndOperation() {
  std::lock_guard<std::mutex> lock(mutex_);
  if (active_operations_ > 0) --active_operations_;
  if (active_operations_ == 0) operations_finished_.notify_all();
}

bool AgentCliPipeServer::IsConnected() const {
  std::lock_guard<std::mutex> lock(mutex_);
  return started_ && !stopped_ && connected_;
}

HANDLE AgentCliPipeServer::ServerPipeHandleForTesting() const {
  std::lock_guard<std::mutex> lock(mutex_);
  return started_ && !stopped_ ? pipe_ : INVALID_HANDLE_VALUE;
}

bool AgentCliPipeServer::TransferExact(
    HANDLE pipe, HANDLE stop_event, void* buffer, std::uint32_t bytes,
    bool write, const std::function<void()>* on_read_pending,
    DWORD timeout_ms) {
  if (bytes == 0) return true;
  auto* cursor = static_cast<std::uint8_t*>(buffer);
  std::uint32_t offset = 0;
  const ULONGLONG deadline = timeout_ms == INFINITE
      ? INFINITE
      : ::GetTickCount64() + timeout_ms;
  while (offset < bytes) {
    OVERLAPPED operation{};
    operation.hEvent = ::CreateEventW(nullptr, TRUE, FALSE, nullptr);
    if (operation.hEvent == nullptr) return false;

    DWORD transferred = 0;
    const DWORD remaining = bytes - offset;
    const BOOL started = write
        ? ::WriteFile(pipe, cursor + offset, remaining, &transferred, &operation)
        : ::ReadFile(pipe, cursor + offset, remaining, &transferred, &operation);
    if (!started) {
      const DWORD error = ::GetLastError();
      if (error != ERROR_IO_PENDING) {
        ::CloseHandle(operation.hEvent);
        return false;
      }
      if (!write && on_read_pending != nullptr && *on_read_pending) {
        (*on_read_pending)();
      }

      HANDLE wait_handles[] = {operation.hEvent, stop_event};
      DWORD wait_ms = INFINITE;
      if (deadline != INFINITE) {
        const ULONGLONG now = ::GetTickCount64();
        if (now >= deadline) {
          wait_ms = 0;
        } else {
          wait_ms = static_cast<DWORD>(std::min<ULONGLONG>(
              deadline - now, static_cast<ULONGLONG>(MAXDWORD - 1)));
        }
      }
      const DWORD wait_result =
          ::WaitForMultipleObjects(2, wait_handles, FALSE, wait_ms);
      if (wait_result != WAIT_OBJECT_0 ||
          !::GetOverlappedResult(pipe, &operation, &transferred, FALSE)) {
        ::CancelIoEx(pipe, &operation);
        ::WaitForSingleObject(operation.hEvent, INFINITE);
        ::CloseHandle(operation.hEvent);
        return false;
      }
    }
    ::CloseHandle(operation.hEvent);
    if (transferred == 0) return false;
    offset += transferred;
  }
  return true;
}

bool AgentCliPipeServer::WaitForClient() {
  return WaitForClientInternal(nullptr, INFINITE);
}

bool AgentCliPipeServer::WaitForClientFor(DWORD timeout_ms) {
  return WaitForClientInternal(nullptr, timeout_ms);
}

bool AgentCliPipeServer::WaitForClientForTesting(
    std::function<void()> on_connect_pending) {
  return WaitForClientInternal(&on_connect_pending, INFINITE);
}

bool AgentCliPipeServer::WaitForClientInternal(
    const std::function<void()>* on_connect_pending, DWORD timeout_ms) {
  HANDLE pipe = INVALID_HANDLE_VALUE;
  HANDLE stop_event = nullptr;
  if (!BeginOperation(&pipe, &stop_event)) return false;

  OVERLAPPED operation{};
  operation.hEvent = ::CreateEventW(nullptr, TRUE, FALSE, nullptr);
  bool connected = false;
  if (operation.hEvent != nullptr) {
    const BOOL result = ::ConnectNamedPipe(pipe, &operation);
    if (result) {
      connected = true;
    } else {
      const DWORD error = ::GetLastError();
      if (error == ERROR_PIPE_CONNECTED) {
        connected = true;
      } else if (error == ERROR_IO_PENDING) {
        if (on_connect_pending != nullptr && *on_connect_pending) {
          (*on_connect_pending)();
        }
        HANDLE wait_handles[] = {operation.hEvent, stop_event};
        const DWORD wait_result = ::WaitForMultipleObjects(2, wait_handles,
                                                            FALSE, timeout_ms);
        DWORD ignored = 0;
        if (wait_result == WAIT_OBJECT_0) {
          connected = ::GetOverlappedResult(pipe, &operation, &ignored, FALSE) !=
                      FALSE;
        } else {
          ::CancelIoEx(pipe, &operation);
          ::WaitForSingleObject(operation.hEvent, INFINITE);
          ::GetOverlappedResult(pipe, &operation, &ignored, FALSE);
        }
      }
    }
    ::CloseHandle(operation.hEvent);
  }

  if (connected) {
    std::uint32_t hello_bytes = 0;
    const bool hello_length_received =
        TransferExact(pipe, stop_event, &hello_bytes, sizeof(hello_bytes),
                      false, nullptr, timeout_ms);
    const std::uint32_t expected_hello_bytes = static_cast<std::uint32_t>(
        (sizeof(kHandshakeHello) / sizeof(wchar_t) - 1) * sizeof(wchar_t));
    const bool valid_size =
        hello_length_received && hello_bytes == expected_hello_bytes;
    std::vector<std::uint8_t> hello;
    bool hello_payload_received = false;
    if (valid_size) {
      hello.resize(hello_bytes);
      hello_payload_received =
          TransferExact(pipe, stop_event, hello.data(), hello_bytes, false,
                        nullptr, timeout_ms);
    }
    const std::wstring hello_text = hello_payload_received
        ? std::wstring(reinterpret_cast<const wchar_t*>(hello.data()),
                       hello.size() / sizeof(wchar_t))
        : std::wstring();
    const bool compatible = valid_size && hello_payload_received &&
                            hello_text == kHandshakeHello;
    const std::wstring response = compatible ? kHandshakeReady
                                             : kHandshakeRejectedName;
    auto response_bytes = static_cast<std::uint32_t>(
        response.size() * sizeof(wchar_t));
    const bool response_sent =
        hello_length_received &&
        TransferExact(pipe, stop_event, &response_bytes, sizeof(response_bytes),
                      true) &&
        TransferExact(pipe, stop_event, const_cast<wchar_t*>(response.data()),
                      response_bytes, true);
    connected = response_sent && compatible;
  }

  {
    std::lock_guard<std::mutex> lock(mutex_);
    if (connected && !stopped_ && pipe_ == pipe) {
      connected_ = true;
    } else {
      connected = false;
    }
  }
  EndOperation();
  return connected;
}

bool AgentCliPipeServer::ReadFrame(std::vector<std::uint8_t>* frame) {
  return ReadFrameInternal(frame, nullptr, INFINITE);
}

bool AgentCliPipeServer::ReadFrameFor(std::vector<std::uint8_t>* frame,
                                      DWORD timeout_ms) {
  return ReadFrameInternal(frame, nullptr, timeout_ms);
}

bool AgentCliPipeServer::ReadFrameForTesting(
    std::vector<std::uint8_t>* frame,
    std::function<void()> on_read_pending) {
  return ReadFrameInternal(frame, &on_read_pending, INFINITE);
}

bool AgentCliPipeServer::ReadFrameInternal(
    std::vector<std::uint8_t>* frame,
    const std::function<void()>* on_read_pending, DWORD timeout_ms) {
  if (frame == nullptr) return false;
  std::lock_guard<std::mutex> io_lock(read_mutex_);
  HANDLE pipe = INVALID_HANDLE_VALUE;
  HANDLE stop_event = nullptr;
  if (!BeginOperation(&pipe, &stop_event, true)) return false;

  std::uint32_t size = 0;
  bool ok = false;
  if (TransferExact(pipe, stop_event, &size, sizeof(size), false, on_read_pending,
                    timeout_ms) &&
      size > 0 && size <= kMaxFrameBytes) {
    frame->resize(size);
    ok = TransferExact(pipe, stop_event, frame->data(), size, false, nullptr,
                       timeout_ms);
  }
  if (!ok && size > kMaxFrameBytes) {
    ::CancelIoEx(pipe, nullptr);
  }
  EndOperation();
  if (!ok) frame->clear();
  return ok;
}

bool AgentCliPipeServer::WriteFrame(
    const std::vector<std::uint8_t>& frame) {
  return WriteFrameInternal(frame, INFINITE);
}

bool AgentCliPipeServer::WriteFrameFor(
    const std::vector<std::uint8_t>& frame, DWORD timeout_ms) {
  return WriteFrameInternal(frame, timeout_ms);
}

bool AgentCliPipeServer::WriteFrameInternal(
    const std::vector<std::uint8_t>& frame, DWORD timeout_ms) {
  if (frame.empty() || frame.size() > kMaxFrameBytes ||
      frame.size() > std::numeric_limits<std::uint32_t>::max()) {
    return false;
  }
  std::lock_guard<std::mutex> io_lock(write_mutex_);
  HANDLE pipe = INVALID_HANDLE_VALUE;
  HANDLE stop_event = nullptr;
  if (!BeginOperation(&pipe, &stop_event, true)) return false;

  auto size = static_cast<std::uint32_t>(frame.size());
  bool ok = TransferExact(pipe, stop_event, &size, sizeof(size), true,
                          nullptr, timeout_ms) &&
            TransferExact(pipe, stop_event,
                          const_cast<std::uint8_t*>(frame.data()), size, true,
                          nullptr, timeout_ms);
  EndOperation();
  return ok;
}

AgentCliPipeClient::~AgentCliPipeClient() { Close(); }

bool AgentCliPipeClient::Connect(const std::wstring& pipe_name,
                                 DWORD timeout_ms) {
  {
    std::lock_guard<std::mutex> lock(state_mutex_);
    if (pipe_ != INVALID_HANDLE_VALUE || active_operations_ != 0) return false;
  }
  if (!AgentCliPipeServer::IsLocalPipeName(pipe_name) ||
      !::WaitNamedPipeW(pipe_name.c_str(), timeout_ms)) {
    return false;
  }

  HANDLE pipe = ::CreateFileW(
      pipe_name.c_str(), GENERIC_READ | GENERIC_WRITE | READ_CONTROL, 0,
      nullptr, OPEN_EXISTING,
      FILE_ATTRIBUTE_NORMAL | FILE_FLAG_OVERLAPPED, nullptr);
  if (pipe == INVALID_HANDLE_VALUE) return false;

  DWORD mode = PIPE_READMODE_BYTE;
  bool connected = NamedPipeServerMatchesCurrentUser(pipe) &&
                   ::SetNamedPipeHandleState(pipe, &mode, nullptr, nullptr);
  const std::wstring hello = AgentCliPipeServer::kHandshakeHello;
  auto hello_bytes = static_cast<std::uint32_t>(hello.size() * sizeof(wchar_t));
  if (connected) {
    connected = WriteExactWithTimeout(pipe, &hello_bytes, sizeof(hello_bytes)) &&
                WriteExactWithTimeout(pipe, hello.data(), hello_bytes);
  }

  std::uint32_t response_bytes = 0;
  if (connected) {
    connected = ReadExactWithTimeout(pipe, &response_bytes,
                                     sizeof(response_bytes)) &&
                response_bytes > 0 &&
                response_bytes <= 256 * sizeof(wchar_t) &&
                response_bytes % sizeof(wchar_t) == 0;
  }
  std::wstring response;
  if (connected) {
    response.resize(response_bytes / sizeof(wchar_t));
    connected = ReadExactWithTimeout(pipe, response.data(), response_bytes) &&
                response == AgentCliPipeServer::kHandshakeReady;
  }
  if (!connected) {
    ::CancelIoEx(pipe, nullptr);
    ::CloseHandle(pipe);
    return false;
  }

  std::lock_guard<std::mutex> lock(state_mutex_);
  if (pipe_ != INVALID_HANDLE_VALUE || active_operations_ != 0) {
    ::CloseHandle(pipe);
    return false;
  }
  pipe_ = pipe;
  return true;
}

void AgentCliPipeClient::Close() {
  HANDLE pipe = INVALID_HANDLE_VALUE;
  {
    std::unique_lock<std::mutex> lock(state_mutex_);
    if (pipe_ == INVALID_HANDLE_VALUE) return;
    pipe = pipe_;
    pipe_ = INVALID_HANDLE_VALUE;
    ::CancelIoEx(pipe, nullptr);
    operations_finished_.wait(lock,
                               [this] { return active_operations_ == 0; });
  }
  ::CloseHandle(pipe);
}

bool AgentCliPipeClient::IsConnected() const {
  std::lock_guard<std::mutex> lock(state_mutex_);
  return pipe_ != INVALID_HANDLE_VALUE;
}

bool AgentCliPipeClient::BeginOperation(HANDLE* pipe) {
  std::lock_guard<std::mutex> lock(state_mutex_);
  if (pipe == nullptr || pipe_ == INVALID_HANDLE_VALUE) return false;
  ++active_operations_;
  *pipe = pipe_;
  return true;
}

void AgentCliPipeClient::EndOperation() {
  std::lock_guard<std::mutex> lock(state_mutex_);
  if (active_operations_ > 0) --active_operations_;
  if (active_operations_ == 0) operations_finished_.notify_all();
}

bool AgentCliPipeClient::ReadFrame(std::vector<std::uint8_t>* frame,
                                   DWORD timeout_ms) {
  if (frame == nullptr) return false;
  std::lock_guard<std::mutex> io_lock(read_mutex_);
  HANDLE pipe = INVALID_HANDLE_VALUE;
  if (!BeginOperation(&pipe)) return false;

  std::uint32_t size = 0;
  bool ok = ReadExactWithTimeout(pipe, &size, sizeof(size), timeout_ms) &&
            size > 0 && size <= AgentCliPipeServer::kMaxFrameBytes;
  if (ok) {
    frame->resize(size);
    ok = ReadExactWithTimeout(pipe, frame->data(), size, timeout_ms);
  }
  EndOperation();
  if (!ok) {
    frame->clear();
    Close();
  }
  return ok;
}

bool AgentCliPipeClient::WriteFrame(
    const std::vector<std::uint8_t>& frame) {
  if (frame.empty() || frame.size() > AgentCliPipeServer::kMaxFrameBytes ||
      frame.size() > std::numeric_limits<std::uint32_t>::max()) {
    return false;
  }
  std::lock_guard<std::mutex> io_lock(write_mutex_);
  HANDLE pipe = INVALID_HANDLE_VALUE;
  if (!BeginOperation(&pipe)) return false;

  auto size = static_cast<std::uint32_t>(frame.size());
  const bool ok =
      WriteExactWithTimeout(pipe, &size, sizeof(size)) &&
      WriteExactWithTimeout(pipe, frame.data(), size);
  EndOperation();
  if (!ok) Close();
  return ok;
}

bool AgentCliPipeServer::ForwardToRunningInstance(
    const std::wstring& pipe_name,
    std::uint32_t frame_protocol_version,
    const std::vector<std::uint8_t>& frame) {
  if (frame_protocol_version != kProtocolVersion ||
      !IsLocalPipeName(pipe_name) || frame.empty() ||
      frame.size() > kMaxFrameBytes ||
      frame.size() > std::numeric_limits<std::uint32_t>::max()) {
    return false;
  }
  AgentCliPipeClient client;
  return client.Connect(pipe_name, kForwardPipeIoTimeoutMs) &&
         client.WriteFrame(frame);
}

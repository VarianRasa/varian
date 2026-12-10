#ifndef RUNNER_AGENT_CLI_PIPE_H_
#define RUNNER_AGENT_CLI_PIPE_H_

#include <windows.h>

#include <condition_variable>
#include <cstdint>
#include <functional>
#include <mutex>
#include <string>
#include <vector>

class AgentCliPipeServer {
 public:
  static constexpr std::uint32_t kMaxFrameBytes = 1024 * 1024;
  static constexpr DWORD kMaxPipeInstances = 8;
  // Transport envelope version; JSON frame content is validated by the Dart
  // AgentCliFrame decoder after the pipe delivers the bytes.
  static constexpr std::uint32_t kProtocolVersion = 1;
  static constexpr DWORD kServerOpenMode =
      PIPE_ACCESS_DUPLEX | FILE_FLAG_OVERLAPPED;
  static constexpr DWORD kServerPipeMode =
      PIPE_TYPE_BYTE | PIPE_READMODE_BYTE | PIPE_WAIT |
      PIPE_REJECT_REMOTE_CLIENTS;
  static constexpr wchar_t kHandshakeHello[] = L"VARIAN_AGENT_HELLO_V1";
  static constexpr wchar_t kHandshakeReady[] = L"VARIAN_AGENT_READY_V1";
  static constexpr wchar_t kHandshakeRejectedName[] =
      L"VARIAN_AGENT_REJECTED";

  AgentCliPipeServer() = default;
  AgentCliPipeServer(const AgentCliPipeServer&) = delete;
  AgentCliPipeServer& operator=(const AgentCliPipeServer&) = delete;
  ~AgentCliPipeServer();

  // Creates a local-only named pipe whose DACL grants access to the current
  // Windows user SID only. The SID must be a canonical Windows SID string.
  bool Start(const std::wstring& pipe_name,
             const std::wstring& current_user_sid,
             bool first_instance = true);
  void Stop();

  // Stable per-user/session pipe name. The SID is hashed and is never
  // included in the name.
  static std::wstring CurrentUserPipeName();
  static std::wstring CurrentUserSid();
  static bool IsLocalPipeName(const std::wstring& pipe_name);

  // Blocks until one client connects or Stop() is called.
  bool WaitForClient();
  bool WaitForClientFor(DWORD timeout_ms);
  bool WaitForClientForTesting(std::function<void()> on_connect_pending);
  bool IsConnected() const;
  HANDLE ServerPipeHandleForTesting() const;

  // ReadFrame and WriteFrame each use one overlapped operation. Callers must
  // serialize writes so frames from concurrent callers cannot interleave.
  bool ReadFrame(std::vector<std::uint8_t>* frame);
  bool ReadFrameFor(std::vector<std::uint8_t>* frame, DWORD timeout_ms);
  bool ReadFrameForTesting(std::vector<std::uint8_t>* frame,
                           std::function<void()> on_read_started);
  bool WriteFrame(const std::vector<std::uint8_t>& frame);
  bool WriteFrameFor(const std::vector<std::uint8_t>& frame,
                     DWORD timeout_ms);

  // Sends a length-prefixed UTF-16 hello; returns false unless a compatible
  // transport server answers with the exact ready token, then writes one
  // bounded frame. frame_protocol_version identifies the transport envelope,
  // not JSON payload contents. The app-side AgentCliFrame decoder remains the
  // authority for the JSON frame version and fields. No secrets/prompts in hello.
  // Returns false if no compatible server is listening, the name/frame is
  // invalid, or I/O fails.
  static bool ForwardToRunningInstance(
      const std::wstring& pipe_name,
      std::uint32_t frame_protocol_version,
      const std::vector<std::uint8_t>& frame);
  static bool IsLocalPipeNameForTesting(const std::wstring& pipe_name);

 private:
  bool WaitForClientInternal(
      const std::function<void()>* on_connect_pending,
      DWORD timeout_ms = INFINITE);
  bool ReadFrameInternal(std::vector<std::uint8_t>* frame,
                         const std::function<void()>* on_read_pending,
                         DWORD timeout_ms = INFINITE);
  bool WriteFrameInternal(const std::vector<std::uint8_t>& frame,
                          DWORD timeout_ms);
  bool BeginOperation(HANDLE* pipe, HANDLE* stop_event,
                      bool require_connected = false);
  void EndOperation();
  bool TransferExact(HANDLE pipe, HANDLE stop_event, void* buffer,
                     std::uint32_t bytes, bool write,
                     const std::function<void()>* on_read_pending = nullptr,
                     DWORD timeout_ms = INFINITE);
  mutable std::mutex mutex_;
  std::mutex read_mutex_;
  std::mutex write_mutex_;
  std::condition_variable operations_finished_;
  std::wstring pipe_name_;
  HANDLE pipe_ = INVALID_HANDLE_VALUE;
  HANDLE stop_event_ = nullptr;
  std::uint32_t active_operations_ = 0;
  bool started_ = false;
  bool stopped_ = false;
  bool connected_ = false;
};

enum class AgentCliInstanceLockResult { kAcquired, kAlreadyRunning, kError };

// Uses an exclusive profile-local file handle so another account cannot
// pre-create a predictable named mutex and block app startup.
AgentCliInstanceLockResult TryAcquireCurrentUserInstanceLock(
    HANDLE* instance_lock);

class AgentCliPipeClient {
 public:
  AgentCliPipeClient() = default;
  AgentCliPipeClient(const AgentCliPipeClient&) = delete;
  AgentCliPipeClient& operator=(const AgentCliPipeClient&) = delete;
  ~AgentCliPipeClient();

  // Performs the separate transport hello/ready exchange before reporting a
  // connection. The JSON frame protocol is exchanged only by ReadFrame and
  // WriteFrame after this returns true.
  bool Connect(const std::wstring& pipe_name, DWORD timeout_ms);
  void Close();
  bool IsConnected() const;
  bool ReadFrame(std::vector<std::uint8_t>* frame, DWORD timeout_ms);
  bool WriteFrame(const std::vector<std::uint8_t>& frame);

 private:
  bool BeginOperation(HANDLE* pipe);
  void EndOperation();

  mutable std::mutex state_mutex_;
  std::mutex read_mutex_;
  std::mutex write_mutex_;
  std::condition_variable operations_finished_;
  HANDLE pipe_ = INVALID_HANDLE_VALUE;
  std::uint32_t active_operations_ = 0;
};

#endif  // RUNNER_AGENT_CLI_PIPE_H_

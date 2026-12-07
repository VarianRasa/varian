#include <windows.h>

#include <algorithm>
#include <atomic>
#include <chrono>
#include <cctype>
#include <condition_variable>
#include <cstdint>
#include <cstdlib>
#include <deque>
#include <iostream>
#include <memory>
#include <mutex>
#include <string>
#include <thread>
#include <utility>
#include <vector>

#include "../../windows/runner/agent_cli_pipe.h"
#include "varian_cli_arguments.h"
#include "varian_cli_protocol.h"

namespace {

using Clock = std::chrono::steady_clock;
constexpr DWORD kInitialConnectTimeoutMs = 200;
constexpr DWORD kReconnectIntervalMs = 250;
constexpr ULONGLONG kHostReadyTimeoutMs = 120000;
constexpr DWORD kReaderTimeoutMs = INFINITE;
constexpr std::size_t kMaxQueuedFrameBytes = 4 * 1024 * 1024;
constexpr std::size_t kMaxQueuedInputLines = 32;

std::atomic_bool g_control_c_received = false;

BOOL WINAPI HandleConsoleControl(DWORD control_type) {
  if (control_type == CTRL_C_EVENT || control_type == CTRL_BREAK_EVENT) {
    g_control_c_received.store(true);
    return TRUE;
  }
  return FALSE;
}

void PrintUsage() {
  std::cout << "Usage: varian_cli.exe agent [--help]\n"
               "Connects to the Varian desktop app and runs canvas tasks.\n";
}

std::wstring CurrentExecutablePath() {
  std::vector<wchar_t> path(260);
  while (true) {
    const DWORD length = ::GetModuleFileNameW(
        nullptr, path.data(), static_cast<DWORD>(path.size()));
    if (length == 0) return {};
    if (length + 1 < path.size()) {
      return std::wstring(path.data(), length);
    }
    if (path.size() > MAXDWORD / 2) return {};
    path.resize(path.size() * 2);
  }
}

bool LaunchAppHost(const std::wstring& app_executable_path,
                   PROCESS_INFORMATION* process) {
  if (process == nullptr) return false;
  STARTUPINFOW startup{};
  startup.cb = sizeof(startup);
  const std::wstring command_line =
      BuildAppHostCommandLine(app_executable_path);
  if (command_line.empty()) return false;
  std::vector<wchar_t> mutable_command(command_line.begin(), command_line.end());
  mutable_command.push_back(L'\0');
  const auto separator = app_executable_path.find_last_of(L"\\/");
  const std::wstring working_directory =
      separator == std::wstring::npos
          ? std::wstring()
          : app_executable_path.substr(0, separator);
  return ::CreateProcessW(
             app_executable_path.c_str(), mutable_command.data(), nullptr,
             nullptr, FALSE, CREATE_UNICODE_ENVIRONMENT, nullptr,
             working_directory.empty() ? nullptr : working_directory.c_str(),
             &startup, process) != FALSE;
}

std::string MakeId(const char* prefix) {
  static std::atomic_uint64_t sequence = 0;
  return std::string(prefix) + "-" +
         std::to_string(::GetCurrentProcessId()) + "-" +
         std::to_string(::GetTickCount64()) + "-" +
         std::to_string(sequence.fetch_add(1));
}

bool ConnectOrLaunch(AgentCliPipeClient* client,
                     const std::wstring& pipe_name,
                     const std::wstring& app_executable_path,
                     ULONGLONG deadline) {
  if (client == nullptr) return false;
  if (client->Connect(pipe_name, kInitialConnectTimeoutMs)) return true;

  PROCESS_INFORMATION process{};
  if (!LaunchAppHost(app_executable_path, &process)) {
    std::cerr << "Could not start the Varian desktop app.\n";
    return false;
  }
  ::CloseHandle(process.hThread);

  while (true) {
    if (g_control_c_received.exchange(false)) {
      ::CloseHandle(process.hProcess);
      return false;
    }
    const ULONGLONG now = ::GetTickCount64();
    if (now >= deadline) break;
    const ULONGLONG remaining = deadline - now;
    const DWORD wait_ms = static_cast<DWORD>(
        std::min<ULONGLONG>(remaining, kReconnectIntervalMs));
    if (client->Connect(pipe_name, wait_ms)) {
      ::CloseHandle(process.hProcess);
      return true;
    }
  }
  ::CloseHandle(process.hProcess);
  return false;
}

struct QueuedFrame {
  std::uint64_t generation = 0;
  std::vector<std::uint8_t> bytes;
};

class CliEventQueue {
 public:
  void PushInput(std::string line) {
    std::lock_guard<std::mutex> lock(mutex_);
    if (input_lines_.size() < kMaxQueuedInputLines) {
      input_lines_.push_back(std::move(line));
    } else {
      input_overflow_ = true;
    }
    changed_.notify_one();
  }

  void MarkInputClosed() {
    std::lock_guard<std::mutex> lock(mutex_);
    input_closed_ = true;
    changed_.notify_one();
  }

  bool TryPopInput(std::string* line) {
    if (line == nullptr) return false;
    std::lock_guard<std::mutex> lock(mutex_);
    if (input_lines_.empty()) return false;
    *line = std::move(input_lines_.front());
    input_lines_.pop_front();
    return true;
  }

  bool IsInputClosed() {
    std::lock_guard<std::mutex> lock(mutex_);
    return input_closed_ && input_lines_.empty();
  }

  bool TakeInputOverflow() {
    std::lock_guard<std::mutex> lock(mutex_);
    return std::exchange(input_overflow_, false);
  }

  bool PushFrame(std::uint64_t generation,
                 std::vector<std::uint8_t> frame) {
    std::lock_guard<std::mutex> lock(mutex_);
    if (frame.size() > kMaxQueuedFrameBytes - queued_frame_bytes_) {
      disconnected_.push_back(generation);
      changed_.notify_one();
      return false;
    }
    queued_frame_bytes_ += frame.size();
    frames_.push_back({generation, std::move(frame)});
    changed_.notify_one();
    return true;
  }

  void MarkDisconnected(std::uint64_t generation) {
    std::lock_guard<std::mutex> lock(mutex_);
    if (std::find(disconnected_.begin(), disconnected_.end(), generation) ==
        disconnected_.end()) {
      disconnected_.push_back(generation);
    }
    changed_.notify_one();
  }

  bool TryPopFrame(std::uint64_t generation,
                   std::vector<std::uint8_t>* frame) {
    if (frame == nullptr) return false;
    std::lock_guard<std::mutex> lock(mutex_);
    for (auto item = frames_.begin(); item != frames_.end(); ++item) {
      if (item->generation == generation) {
        queued_frame_bytes_ -= item->bytes.size();
        *frame = std::move(item->bytes);
        frames_.erase(item);
        return true;
      }
    }
    return false;
  }

  bool IsDisconnected(std::uint64_t generation) {
    std::lock_guard<std::mutex> lock(mutex_);
    return std::find(disconnected_.begin(), disconnected_.end(), generation) !=
           disconnected_.end();
  }

  void ClearGeneration(std::uint64_t generation) {
    std::lock_guard<std::mutex> lock(mutex_);
    for (auto item = frames_.begin(); item != frames_.end();) {
      if (item->generation == generation) {
        queued_frame_bytes_ -= item->bytes.size();
        item = frames_.erase(item);
      } else {
        ++item;
      }
    }
    disconnected_.erase(
        std::remove(disconnected_.begin(), disconnected_.end(), generation),
        disconnected_.end());
  }

  void WaitForActivity(std::chrono::milliseconds duration) {
    std::unique_lock<std::mutex> lock(mutex_);
    changed_.wait_for(lock, duration);
  }

 private:
  std::mutex mutex_;
  std::condition_variable changed_;
  std::deque<std::string> input_lines_;
  std::deque<QueuedFrame> frames_;
  std::vector<std::uint64_t> disconnected_;
  std::size_t queued_frame_bytes_ = 0;
  bool input_closed_ = false;
  bool input_overflow_ = false;
};

void StartInputReader(const std::shared_ptr<CliEventQueue>& events) {
  std::thread([events]() {
    std::string line;
    while (std::getline(std::cin, line)) {
      events->PushInput(std::move(line));
      line.clear();
    }
    events->MarkInputClosed();
  }).detach();
}

struct PipeConnection {
  std::unique_ptr<AgentCliPipeClient> client;
  std::thread reader;
  std::uint64_t generation = 0;
};

std::uint64_t g_connection_generation = 0;

bool OpenConnection(PipeConnection* connection,
                    const std::wstring& pipe_name,
                    const std::wstring& app_executable_path,
                    const std::shared_ptr<CliEventQueue>& events,
                    ULONGLONG deadline) {
  if (connection == nullptr) return false;
  connection->client = std::make_unique<AgentCliPipeClient>();
  if (!ConnectOrLaunch(connection->client.get(), pipe_name,
                       app_executable_path, deadline)) {
    connection->client.reset();
    std::cerr << "Open Varian, sign in, and select a writable document, then "
                 "retry.\n";
    return false;
  }
  connection->generation = ++g_connection_generation;
  const auto generation = connection->generation;
  AgentCliPipeClient* client = connection->client.get();
  connection->reader = std::thread([client, events, generation]() {
    while (true) {
      std::vector<std::uint8_t> frame;
      if (!client->ReadFrame(&frame, kReaderTimeoutMs)) break;
      if (!events->PushFrame(generation, std::move(frame))) break;
    }
    events->MarkDisconnected(generation);
  });
  return true;
}

void CloseConnection(PipeConnection* connection,
                     const std::shared_ptr<CliEventQueue>& events) {
  if (connection == nullptr) return;
  const auto generation = connection->generation;
  if (connection->client != nullptr) connection->client->Close();
  if (connection->reader.joinable()) connection->reader.join();
  events->ClearGeneration(generation);
  connection->client.reset();
  connection->generation = 0;
}

bool Send(PipeConnection* connection,
          const std::vector<std::uint8_t>& frame) {
  return connection != nullptr && connection->client != nullptr &&
         !frame.empty() && connection->client->WriteFrame(frame);
}

enum class HostReadyResult { kReady, kBusy, kDisconnected, kTimedOut, kExit };

HostReadyResult WaitForHostReady(
    PipeConnection* connection,
    const std::shared_ptr<CliEventQueue>& events,
    std::deque<std::string>* pending_inputs,
    const std::string& request_id,
    const std::string& session_id,
    ULONGLONG deadline,
    bool retry_busy) {
  if (connection == nullptr || pending_inputs == nullptr) {
    return HostReadyResult::kDisconnected;
  }
  bool waiting_message_printed = false;
  auto next_heartbeat = Clock::now() + std::chrono::seconds(20);
  while (true) {
    if (g_control_c_received.exchange(false)) {
      Send(connection, BuildAgentCliEndSessionFrame(MakeId("request"),
                                                    session_id));
      return HostReadyResult::kExit;
    }
    if (events->IsDisconnected(connection->generation)) {
      return HostReadyResult::kDisconnected;
    }
    if (::GetTickCount64() >= deadline) return HostReadyResult::kTimedOut;

    std::string input;
    while (events->TryPopInput(&input)) {
      if (input == "/exit" || input == "/quit") {
        Send(connection, BuildAgentCliEndSessionFrame(MakeId("request"),
                                                      session_id));
        return HostReadyResult::kExit;
      }
      if (!input.empty()) pending_inputs->push_back(std::move(input));
    }
    if (events->IsInputClosed() && pending_inputs->empty()) {
      Send(connection, BuildAgentCliEndSessionFrame(MakeId("request"),
                                                    session_id));
      return HostReadyResult::kExit;
    }
    if (events->TakeInputOverflow()) {
      std::cerr << "Input queue is full; some terminal lines were ignored.\n";
    }

    std::vector<std::uint8_t> bytes;
    if (events->TryPopFrame(connection->generation, &bytes)) {
      AgentCliFrameData frame;
      if (!ParseAgentCliFrame(bytes, &frame) ||
          frame.request_id != request_id || frame.session_id != session_id) {
        continue;
      }
      if (frame.type == "host_ready") {
        const auto ready = frame.payload_booleans.find("ready");
        if (ready != frame.payload_booleans.end() && ready->second) {
          return HostReadyResult::kReady;
        }
      } else if (frame.type == "host_waiting_for_app_ready" &&
                 !waiting_message_printed) {
        std::cout << "Varian is open. Sign in and select a writable document; "
                     "this terminal will keep waiting.\n";
        waiting_message_printed = true;
      } else if (frame.type == "session_busy") {
        if (!retry_busy) return HostReadyResult::kBusy;
        std::this_thread::sleep_for(std::chrono::milliseconds(250));
        return HostReadyResult::kBusy;
      } else if (frame.type == "turn_failed") {
        const auto message = frame.payload_strings.find("message");
        std::cerr << (message == frame.payload_strings.end()
                          ? "The Varian agent host rejected the session.\n"
                          : message->second + "\n");
      }
    }

    if (Clock::now() >= next_heartbeat) {
      Send(connection, BuildAgentCliHeartbeatFrame(MakeId("request"),
                                                   session_id));
      next_heartbeat = Clock::now() + std::chrono::seconds(20);
    }
    events->WaitForActivity(std::chrono::milliseconds(100));
  }
}

HostReadyResult BeginAppSession(
    PipeConnection* connection,
    const std::shared_ptr<CliEventQueue>& events,
    std::deque<std::string>* pending_inputs,
    ULONGLONG deadline,
    bool retry_busy,
    std::string* request_id,
    std::string* session_id) {
  if (connection == nullptr || pending_inputs == nullptr ||
      request_id == nullptr || session_id == nullptr) {
    return HostReadyResult::kDisconnected;
  }
  while (::GetTickCount64() < deadline) {
    *request_id = MakeId("request");
    *session_id = MakeId("session");
    if (!Send(connection,
              BuildAgentCliHelloFrame(*request_id, *session_id))) {
      return HostReadyResult::kDisconnected;
    }
    const HostReadyResult result = WaitForHostReady(
        connection, events, pending_inputs, *request_id, *session_id, deadline,
        retry_busy);
    if (result != HostReadyResult::kBusy || !retry_busy) return result;
  }
  return HostReadyResult::kTimedOut;
}

void PrintInteractiveHelp() {
  std::cout << "Enter a canvas task in natural language. Commands:\n"
               "  /cancel      cancel the active model turn\n"
               "  /reconnect   end this session and connect again\n"
               "  /help        show commands\n"
               "  /exit        close the Varian agent session\n"
               "Approve each canvas change or media job with y; press n or Enter "
               "to reject it.\n";
}

void PrintCliPrompt() {
  std::cout << "\nvarian> ";
  std::cout.flush();
}

std::string PayloadString(const AgentCliFrameData& frame,
                          const std::string& key) {
  const auto found = frame.payload_strings.find(key);
  return found == frame.payload_strings.end() ? std::string() : found->second;
}

std::string PayloadJson(const AgentCliFrameData& frame,
                        const std::string& key) {
  const auto found = frame.payload_json.find(key);
  return found == frame.payload_json.end() ? std::string() : found->second;
}

void PrintApproval(const AgentCliFrameData& frame) {
  if (frame.type == "tool_proposal") {
    std::cout << "\nCanvas change requires approval\n";
    const std::string action = PayloadString(frame, "action");
    const std::string summary = PayloadString(frame, "summary");
    const std::string preview = PayloadString(frame, "preview");
    if (!action.empty()) std::cout << "Action: " << action << "\n";
    if (!summary.empty()) std::cout << "Summary: " << summary << "\n";
    if (!preview.empty()) std::cout << "Preview: " << preview << "\n";
    const std::string targets = PayloadJson(frame, "targetIds");
    if (!targets.empty() && targets != "[]") {
      std::cout << "Targets: " << targets << "\n";
    }
    const std::string planned_nodes = PayloadJson(frame, "plannedNodes");
    const std::string planned_edges = PayloadJson(frame, "plannedEdges");
    if (!planned_nodes.empty() || !planned_edges.empty()) {
      std::cout << "Planned nodes: "
                << (planned_nodes.empty() ? "0" : planned_nodes)
                << ", connectors: "
                << (planned_edges.empty() ? "0" : planned_edges) << "\n";
    }
  } else {
    std::cout << "\nMedia job requires confirmation\n";
    for (const auto& [key, label] :
         std::vector<std::pair<std::string, std::string>>{
             {"operation", "Operation"},
             {"provider", "Provider"},
             {"model", "Model"},
             {"outputSemantics", "Output"},
             {"sourceSummary", "Source"},
             {"billingNotice", "Cost"}}) {
      const std::string value = PayloadString(frame, key);
      if (!value.empty()) std::cout << label << ": " << value << "\n";
    }
  }
  std::cout << "Approve? [y/N] ";
  std::cout.flush();
}

struct PendingApproval {
  std::string id;
  std::string type;
};

struct ActiveTurn {
  std::string request_id;
  std::string cancel_request_id;
  PendingApproval approval;
  bool cancelling = false;
  bool exit_after = false;
  bool reconnect_after = false;
  bool assistant_started = false;
};

bool RequestCancel(PipeConnection* connection,
                   const std::string& session_id,
                   ActiveTurn* turn) {
  if (connection == nullptr || turn == nullptr || turn->cancelling) return true;
  turn->cancelling = true;
  turn->cancel_request_id = MakeId("request");
  if (!Send(connection,
            BuildAgentCliCancelFrame(turn->cancel_request_id, session_id))) {
    return false;
  }
  std::cout << "Cancelling the active agent turn...\n";
  return true;
}

bool SendApproval(PipeConnection* connection,
                  const std::string& session_id,
                  ActiveTurn* turn,
                  bool approved) {
  if (connection == nullptr || turn == nullptr || turn->approval.id.empty()) {
    return false;
  }
  const bool sent = Send(
      connection,
      BuildAgentCliApprovalFrame(MakeId("request"), session_id,
                                 turn->approval.id, approved));
  turn->approval = {};
  if (sent) {
    std::cout << (approved ? "Approval sent.\n" : "Proposal rejected.\n");
  }
  return sent;
}

bool IsYes(std::string line) {
  std::transform(line.begin(), line.end(), line.begin(), [](unsigned char ch) {
    return static_cast<char>(std::tolower(ch));
  });
  return line == "y" || line == "yes";
}

bool IsNo(std::string line) {
  std::transform(line.begin(), line.end(), line.begin(), [](unsigned char ch) {
    return static_cast<char>(std::tolower(ch));
  });
  return line.empty() || line == "n" || line == "no";
}

bool TryTakeNextPrompt(CliEventQueue* events,
                       std::deque<std::string>* pending,
                       std::string* line) {
  if (events == nullptr || pending == nullptr || line == nullptr) return false;
  if (!pending->empty()) {
    *line = std::move(pending->front());
    pending->pop_front();
    return true;
  }
  return events->TryPopInput(line);
}

bool QueuePrompt(std::deque<std::string>* pending, std::string line) {
  if (pending == nullptr || pending->size() >= 32) {
    std::cerr << "Prompt queue is full; wait for the current turn to finish.\n";
    return false;
  }
  pending->push_back(std::move(line));
  std::cout << "Prompt queued.\n";
  return true;
}

void SendEndSession(PipeConnection* connection, const std::string& session_id) {
  Send(connection,
       BuildAgentCliEndSessionFrame(MakeId("request"), session_id));
}

int RunAgent() {
  ::SetConsoleCP(CP_UTF8);
  ::SetConsoleOutputCP(CP_UTF8);
  ::SetConsoleCtrlHandler(HandleConsoleControl, TRUE);

  const std::wstring cli_executable_path = CurrentExecutablePath();
  std::wstring app_executable_path;
  if (cli_executable_path.empty() ||
      !ResolveSiblingAppPath(cli_executable_path, &app_executable_path)) {
    std::cerr << "The Varian desktop app is missing beside the CLI.\n";
    ::SetConsoleCtrlHandler(HandleConsoleControl, FALSE);
    return EXIT_FAILURE;
  }

  const std::wstring pipe_name = AgentCliPipeServer::CurrentUserPipeName();
  if (pipe_name.empty()) {
    std::cerr << "Could not determine the current Windows user session.\n";
    ::SetConsoleCtrlHandler(HandleConsoleControl, FALSE);
    return EXIT_FAILURE;
  }

  auto events = std::make_shared<CliEventQueue>();
  StartInputReader(events);
  std::deque<std::string> pending_inputs;
  PipeConnection connection;
  bool exiting = false;
  bool retry_busy_on_next_session = false;
  bool reconnect_needed = false;
  std::string request_id;
  std::string session_id;

  std::cout << "Connecting to Varian...\n";
  while (!exiting) {
    if (connection.client == nullptr) {
      const ULONGLONG deadline = ::GetTickCount64() + kHostReadyTimeoutMs;
      if (!OpenConnection(&connection, pipe_name, app_executable_path, events,
                          deadline)) {
        if (g_control_c_received.exchange(false) || events->IsInputClosed()) {
          break;
        }
        ::SetConsoleCtrlHandler(HandleConsoleControl, FALSE);
        return EXIT_FAILURE;
      }
    }

    if (reconnect_needed || request_id.empty() || session_id.empty()) {
      const ULONGLONG deadline = ::GetTickCount64() + kHostReadyTimeoutMs;
      const HostReadyResult ready = BeginAppSession(
          &connection, events, &pending_inputs, deadline,
          retry_busy_on_next_session, &request_id, &session_id);
      retry_busy_on_next_session = false;
      reconnect_needed = false;
      if (ready == HostReadyResult::kExit) {
        exiting = true;
        break;
      }
      if (ready == HostReadyResult::kDisconnected) {
        std::cerr << "The Varian agent host disconnected; reconnecting...\n";
        CloseConnection(&connection, events);
        request_id.clear();
        session_id.clear();
        retry_busy_on_next_session = true;
        continue;
      }
      if (ready == HostReadyResult::kBusy) {
        std::cerr << "Another Varian agent session is already active.\n";
        CloseConnection(&connection, events);
        ::SetConsoleCtrlHandler(HandleConsoleControl, FALSE);
        return EXIT_FAILURE;
      }
      if (ready != HostReadyResult::kReady) {
        std::cerr << "Open Varian, sign in, and select a writable document, "
                     "then retry.\n";
        CloseConnection(&connection, events);
        ::SetConsoleCtrlHandler(HandleConsoleControl, FALSE);
        return EXIT_FAILURE;
      }
      std::cout << "Varian agent host is ready.\n";
      PrintInteractiveHelp();
      PrintCliPrompt();
    }

    bool active = false;
    bool reconnect_after_turn = false;
    ActiveTurn turn;
    auto next_heartbeat = Clock::now() + std::chrono::seconds(20);

    while (!exiting && !reconnect_needed) {
      if (events->TakeInputOverflow()) {
        std::cerr << "Input queue is full; some terminal lines were ignored.\n";
      }
      if (g_control_c_received.exchange(false)) {
        if (active) {
          if (turn.cancelling) {
            exiting = true;
          } else {
            if (!turn.approval.id.empty()) {
              SendApproval(&connection, session_id, &turn, false);
            }
            RequestCancel(&connection, session_id, &turn);
          }
        } else {
          exiting = true;
        }
      }

      if (active && turn.exit_after && !turn.cancelling) {
        RequestCancel(&connection, session_id, &turn);
      }
      if (active && turn.reconnect_after && !turn.cancelling) {
        RequestCancel(&connection, session_id, &turn);
      }

      std::string input;
      const bool got_input = active
                                 ? events->TryPopInput(&input)
                                 : TryTakeNextPrompt(events.get(), &pending_inputs,
                                                     &input);
      if (got_input) {
        if (active && !turn.approval.id.empty()) {
          if (IsYes(input)) {
            SendApproval(&connection, session_id, &turn, true);
          } else if (IsNo(input)) {
            SendApproval(&connection, session_id, &turn, false);
          } else if (input == "/cancel") {
            SendApproval(&connection, session_id, &turn, false);
            RequestCancel(&connection, session_id, &turn);
          } else if (input == "/exit" || input == "/quit") {
            SendApproval(&connection, session_id, &turn, false);
            turn.exit_after = true;
            RequestCancel(&connection, session_id, &turn);
          } else if (input == "/reconnect") {
            SendApproval(&connection, session_id, &turn, false);
            turn.reconnect_after = true;
            RequestCancel(&connection, session_id, &turn);
          } else {
            std::cout << "Enter y or n to answer this approval.\nApprove? "
                         "[y/N] ";
            std::cout.flush();
          }
        } else if (active) {
          if (input == "/cancel") {
            RequestCancel(&connection, session_id, &turn);
          } else if (input == "/exit" || input == "/quit") {
            turn.exit_after = true;
            RequestCancel(&connection, session_id, &turn);
          } else if (input == "/reconnect") {
            turn.reconnect_after = true;
            RequestCancel(&connection, session_id, &turn);
          } else if (input == "/help") {
            PrintInteractiveHelp();
          } else {
            QueuePrompt(&pending_inputs, std::move(input));
          }
        } else if (input == "/help") {
          PrintInteractiveHelp();
          PrintCliPrompt();
        } else if (input == "/cancel") {
          std::cout << "There is no active agent turn to cancel.\n";
          PrintCliPrompt();
        } else if (input == "/exit" || input == "/quit") {
          exiting = true;
        } else if (input == "/reconnect") {
          SendEndSession(&connection, session_id);
          reconnect_after_turn = true;
        } else if (!input.empty()) {
          const auto prompt_frame =
              BuildAgentCliPromptFrame(MakeId("request"), session_id, input);
          if (prompt_frame.empty()) {
            std::cerr << "Prompts must be valid UTF-8 and contain at most "
                         "4000 UTF-16 code units.\n";
          } else if (!Send(&connection, prompt_frame)) {
            reconnect_needed = true;
          } else {
            AgentCliFrameData parsed_prompt;
            if (ParseAgentCliFrame(prompt_frame, &parsed_prompt)) {
              turn.request_id = parsed_prompt.request_id;
              active = true;
              std::cout << "\nAgent: ";
              std::cout.flush();
            }
          }
        }
      }

      if (active && !turn.approval.id.empty() && events->IsInputClosed()) {
        SendApproval(&connection, session_id, &turn, false);
      }

      if (events->IsInputClosed() && !active) exiting = true;

      std::vector<std::uint8_t> bytes;
      while (events->TryPopFrame(connection.generation, &bytes)) {
        AgentCliFrameData frame;
        if (!ParseAgentCliFrame(bytes, &frame) ||
            frame.session_id != session_id) {
          continue;
        }
        if (frame.type == "session_ended") {
          const std::string reason = PayloadString(frame, "reason");
          if (reason == "app_context_lost") {
            if (active) {
              if (turn.assistant_started) std::cout << "\n";
              std::cout << "The signed-in canvas changed. The active turn was "
                           "stopped; waiting for a writable Varian document.\n";
            } else {
              std::cout << "The signed-in canvas changed. Waiting for a "
                           "writable Varian document.\n";
            }
            active = false;
            turn = {};
            reconnect_needed = true;
            retry_busy_on_next_session = true;
            break;
          }
          if (reason == "user_exit") {
            if (reconnect_after_turn) {
              reconnect_needed = true;
              retry_busy_on_next_session = true;
            } else {
              exiting = true;
            }
          } else {
            std::cerr << "Varian ended the agent session (" << reason
                      << "); reconnecting...\n";
            reconnect_needed = true;
            retry_busy_on_next_session = true;
          }
          active = false;
          turn = {};
          break;
        }
        if (active && frame.session_id == session_id &&
            frame.type == "turn_complete" &&
            frame.request_id == turn.cancel_request_id) {
          std::cout << "Cancellation acknowledged.\n";
          continue;
        }
        if (!active || frame.request_id != turn.request_id) continue;

        if (frame.type == "assistant_delta") {
          const std::string delta = PayloadString(frame, "delta");
          if (!delta.empty()) {
            turn.assistant_started = true;
            std::cout << delta;
            std::cout.flush();
          }
        } else if (frame.type == "assistant_status") {
          const std::string status = PayloadString(frame, "status");
          if (!status.empty()) std::cout << "\n[" << status << "]\n";
        } else if (frame.type == "tool_proposal" ||
                   frame.type == "media_confirmation") {
          const std::string approval_id = PayloadString(frame, "approvalId");
          if (approval_id.empty() || !turn.approval.id.empty()) {
            std::cerr << "The agent sent an invalid approval request; "
                         "cancelling the turn.\n";
            RequestCancel(&connection, session_id, &turn);
            continue;
          }
          turn.approval = {approval_id, frame.type};
          PrintApproval(frame);
        } else if (frame.type == "turn_complete") {
          const auto cancelled = frame.payload_booleans.find("cancelled");
          if (turn.assistant_started) std::cout << "\n";
          std::cout << (cancelled != frame.payload_booleans.end() &&
                                cancelled->second
                            ? "Agent turn cancelled.\n"
                            : "Agent turn complete.\n");
          active = false;
          const bool should_exit = turn.exit_after;
          const bool should_reconnect = turn.reconnect_after;
          turn = {};
          if (should_exit) exiting = true;
          if (should_reconnect) {
            SendEndSession(&connection, session_id);
            reconnect_after_turn = true;
          }
          if (!exiting && !should_reconnect) PrintCliPrompt();
        } else if (frame.type == "turn_failed") {
          const std::string message = PayloadString(frame, "message");
          if (turn.assistant_started) std::cout << "\n";
          if (turn.cancelling) {
            std::cout << "Agent turn cancelled.\n";
          } else {
            std::cerr << "Agent turn failed: "
                      << (message.empty() ? "The model request failed." : message)
                      << "\n";
          }
          active = false;
          const bool should_exit = turn.exit_after;
          const bool should_reconnect = turn.reconnect_after;
          turn = {};
          if (should_exit) exiting = true;
          if (should_reconnect) {
            SendEndSession(&connection, session_id);
            reconnect_after_turn = true;
          }
          if (!exiting && !should_reconnect) PrintCliPrompt();
        }
      }

      if (!active && reconnect_after_turn && !reconnect_needed) {
        reconnect_after_turn = false;
        reconnect_needed = true;
        retry_busy_on_next_session = true;
      }

      if (events->IsDisconnected(connection.generation)) {
        if (active) {
          if (turn.assistant_started) std::cout << "\n";
          std::cerr << "The Varian connection closed; the active turn did not "
                       "finish. Reconnecting...\n";
        } else {
          std::cerr << "The Varian connection closed; reconnecting...\n";
        }
        active = false;
        reconnect_needed = true;
        retry_busy_on_next_session = true;
        break;
      }

      if (Clock::now() >= next_heartbeat) {
        Send(&connection,
             BuildAgentCliHeartbeatFrame(MakeId("request"), session_id));
        next_heartbeat = Clock::now() + std::chrono::seconds(20);
      }
      events->WaitForActivity(std::chrono::milliseconds(100));
    }

    if (exiting) SendEndSession(&connection, session_id);
    if (reconnect_needed) {
      CloseConnection(&connection, events);
      request_id.clear();
      session_id.clear();
      std::this_thread::sleep_for(std::chrono::milliseconds(250));
      continue;
    }
    if (reconnect_after_turn) {
      CloseConnection(&connection, events);
      request_id.clear();
      session_id.clear();
      retry_busy_on_next_session = true;
      reconnect_needed = true;
      continue;
    }
  }

  CloseConnection(&connection, events);
  ::SetConsoleCtrlHandler(HandleConsoleControl, FALSE);
  return EXIT_SUCCESS;
}

}  // namespace

int wmain(int argc, wchar_t* argv[]) {
  std::vector<std::wstring> arguments;
  for (int index = 1; index < argc; ++index) {
    arguments.emplace_back(argv[index]);
  }
  const VarianCliParseResult parsed = ParseVarianCliArguments(arguments);
  if (parsed.command == VarianCliCommand::kHelp) {
    PrintUsage();
    return EXIT_SUCCESS;
  }
  if (parsed.command != VarianCliCommand::kAgent) {
    std::cerr << "Unknown command or argument.\n";
    PrintUsage();
    return 2;
  }
  return RunAgent();
}

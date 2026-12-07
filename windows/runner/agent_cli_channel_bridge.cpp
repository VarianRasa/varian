#include "agent_cli_channel_bridge.h"

#include <flutter/encodable_value.h>
#include <flutter/event_channel.h>
#include <flutter/event_sink.h>
#include <flutter/event_stream_handler.h>
#include <flutter/method_channel.h>
#include <flutter/standard_method_codec.h>
#include <flutter_windows.h>

#include <deque>
#include <functional>
#include <condition_variable>
#include <chrono>
#include <memory>
#include <mutex>
#include <string>
#include <thread>
#include <utility>
#include <vector>

#include "agent_cli_pipe.h"

namespace {

constexpr char kEventsChannelName[] = "varian/agent_cli/events";
constexpr char kMethodsChannelName[] = "varian/agent_cli/methods";
constexpr size_t kBufferedEventLimit = 16;
constexpr std::uint32_t kPendingMethodWriteLimit = 32;
constexpr DWORD kTransportConnectTimeoutMs = 30000;
constexpr DWORD kApplicationHelloTimeoutMs = 5000;
constexpr DWORD kConnectedClientIdleTimeoutMs = 150000;
constexpr DWORD kFrameWriteTimeoutMs = 5000;
constexpr DWORD kFrameAckTimeoutMs = 30000;

using EncodableValue = flutter::EncodableValue;
using EncodableMap = flutter::EncodableMap;
using EventSink = flutter::EventSink<EncodableValue>;

class LockedEventMessenger final : public flutter::BinaryMessenger {
 public:
  LockedEventMessenger(flutter::BinaryMessenger* delegate,
                       FlutterDesktopMessengerRef messenger)
      : delegate_(delegate),
        messenger_(messenger == nullptr
                       ? nullptr
                       : FlutterDesktopMessengerAddRef(messenger)),
        platform_thread_id_(GetCurrentThreadId()) {}

  ~LockedEventMessenger() override {
    if (messenger_ != nullptr) FlutterDesktopMessengerRelease(messenger_);
  }

  bool is_valid() const { return messenger_ != nullptr; }

  void Send(const std::string& channel,
            const std::uint8_t* message,
            size_t message_size,
            flutter::BinaryReply reply = nullptr) const override {
    if (GetCurrentThreadId() == platform_thread_id_) {
      delegate_->Send(channel, message, message_size, std::move(reply));
      return;
    }
    if (messenger_ == nullptr) {
      if (reply) reply(nullptr, 0);
      return;
    }
    FlutterDesktopMessengerRef locked =
        FlutterDesktopMessengerLock(messenger_);
    if (locked == nullptr) {
      if (reply) reply(nullptr, 0);
      return;
    }
    if (!FlutterDesktopMessengerIsAvailable(locked)) {
      FlutterDesktopMessengerUnlock(locked);
      if (reply) reply(nullptr, 0);
      return;
    }

    bool sent = false;
    std::unique_ptr<flutter::BinaryReply> reply_callback;
    if (reply) {
      reply_callback =
          std::make_unique<flutter::BinaryReply>(std::move(reply));
      sent = FlutterDesktopMessengerSendWithReply(
          locked, channel.c_str(), message, message_size,
          [](const std::uint8_t* data, size_t size, void* user_data) {
            std::unique_ptr<flutter::BinaryReply> callback(
                static_cast<flutter::BinaryReply*>(user_data));
            (*callback)(data, size);
          },
          reply_callback.get());
      if (sent) reply_callback.release();
    } else {
      sent = FlutterDesktopMessengerSend(
          locked, channel.c_str(), message, message_size);
    }
    FlutterDesktopMessengerUnlock(locked);
    if (!sent && reply_callback) (*reply_callback)(nullptr, 0);
  }

  void SetMessageHandler(const std::string& channel,
                         flutter::BinaryMessageHandler handler) override {
    delegate_->SetMessageHandler(channel, std::move(handler));
  }

 private:
  flutter::BinaryMessenger* delegate_;
  FlutterDesktopMessengerRef messenger_;
  DWORD platform_thread_id_;
};

EncodableValue StringValue(const std::string& value) {
  return EncodableValue(value);
}

const EncodableValue* MapValue(const EncodableMap& map,
                               const std::string& key) {
  const auto found = map.find(StringValue(key));
  return found == map.end() ? nullptr : &found->second;
}

class BridgeEventStreamHandler
    : public flutter::StreamHandler<EncodableValue> {
 public:
  explicit BridgeEventStreamHandler(
      std::function<void(std::unique_ptr<EventSink>&&)> on_listen,
      std::function<void()> on_cancel)
      : on_listen_(std::move(on_listen)),
        on_cancel_(std::move(on_cancel)) {}

 protected:
  std::unique_ptr<flutter::StreamHandlerError<EncodableValue>>
  OnListenInternal(const EncodableValue*,
                   std::unique_ptr<EventSink>&& events) override {
    on_listen_(std::move(events));
    return nullptr;
  }

  std::unique_ptr<flutter::StreamHandlerError<EncodableValue>>
  OnCancelInternal(const EncodableValue*) override {
    on_cancel_();
    return nullptr;
  }

 private:
  std::function<void(std::unique_ptr<EventSink>&&)> on_listen_;
  std::function<void()> on_cancel_;
};

}  // namespace

class AgentCliChannelBridge::Impl {
 public:
  Impl(flutter::BinaryMessenger* messenger,
       FlutterDesktopMessengerRef desktop_messenger)
      : event_messenger_(
            std::make_unique<LockedEventMessenger>(messenger,
                                                   desktop_messenger)),
        events_(event_messenger_.get(), kEventsChannelName,
                &flutter::StandardMethodCodec::GetInstance()),
        methods_(messenger, kMethodsChannelName,
                 &flutter::StandardMethodCodec::GetInstance()) {}

  ~Impl() { Stop(); }

  bool Start() {
    std::lock_guard<std::mutex> start_lock(lifecycle_mutex_);
    if (started_ || stopped_) return false;
    const std::wstring pipe_name = AgentCliPipeServer::CurrentUserPipeName();
    const std::wstring user_sid = AgentCliPipeServer::CurrentUserSid();

    events_.SetStreamHandler(std::make_unique<BridgeEventStreamHandler>(
        [this](std::unique_ptr<EventSink>&& sink) {
          SetEventSink(std::move(sink));
        },
        [this]() { ClearEventSink(); }));
    methods_.SetMethodCallHandler(
        [this](const flutter::MethodCall<EncodableValue>& call,
               std::unique_ptr<flutter::MethodResult<EncodableValue>> result) {
          HandleMethod(call, std::move(result));
        });

    if (pipe_name.empty() || user_sid.empty() || !event_messenger_->is_valid()) {
      Emit("unavailable", "");
      return false;
    }

    pipe_name_ = pipe_name;
    user_sid_ = user_sid;
    for (DWORD index = 0; index < AgentCliPipeServer::kMaxPipeInstances;
         ++index) {
      auto worker = std::make_shared<Worker>();
      worker->server = std::make_shared<AgentCliPipeServer>();
      if (!worker->server->Start(pipe_name_, user_sid_, index == 0)) {
        StopWorkers();
        Emit("unavailable", "");
        return false;
      }
      {
        std::lock_guard<std::mutex> worker_lock(worker_mutex_);
        workers_.push_back(std::move(worker));
      }
    }
    started_ = true;
    writer_thread_ = std::thread([this]() { RunWriter(); });
    std::vector<std::shared_ptr<Worker>> workers;
    {
      std::lock_guard<std::mutex> worker_lock(worker_mutex_);
      workers = workers_;
    }
    for (const auto& worker : workers) {
      worker->thread = std::thread([this, worker]() { RunWorker(worker); });
    }
    return true;
  }

  void Stop() {
    {
      std::lock_guard<std::mutex> lock(lifecycle_mutex_);
      if (stopped_) return;
      stopped_ = true;
    }
    writer_available_.notify_all();
    StopWorkers();
    if (writer_thread_.joinable()) writer_thread_.join();
    UnregisterChannels();
    ClearEventSink();
  }

 private:
  struct Worker {
    std::shared_ptr<AgentCliPipeServer> server;
    std::thread thread;
    std::string connection_id;
    std::mutex frame_ack_mutex;
    std::condition_variable frame_ack_available;
    bool awaiting_frame_ack = false;
  };

  struct PendingWrite {
    std::string connection_id;
    std::vector<std::uint8_t> frame;
    std::unique_ptr<flutter::MethodResult<EncodableValue>> result;
  };

  void SetEventSink(std::unique_ptr<EventSink>&& sink) {
    std::lock_guard<std::mutex> lock(event_mutex_);
    event_sink_ = std::move(sink);
    while (event_sink_ != nullptr && !pending_events_.empty()) {
      event_sink_->Success(pending_events_.front());
      pending_events_.pop_front();
    }
  }

  void ClearEventSink() {
    std::lock_guard<std::mutex> lock(event_mutex_);
    event_sink_.reset();
  }

  bool Emit(const std::string& kind, const std::string& connection_id,
            const std::vector<std::uint8_t>* frame = nullptr) {
    EncodableMap map;
    map.emplace(StringValue("kind"), StringValue(kind));
    map.emplace(StringValue("connectionId"), StringValue(connection_id));
    if (frame != nullptr) {
      map.emplace(StringValue("frame"), EncodableValue(*frame));
    }
    EncodableValue event(std::move(map));

    std::lock_guard<std::mutex> lock(event_mutex_);
    if (event_sink_ != nullptr) {
      event_sink_->Success(event);
      return true;
    }
    if (pending_events_.size() >= kBufferedEventLimit) return false;
    pending_events_.push_back(std::move(event));
    return true;
  }

  void HandleMethod(
      const flutter::MethodCall<EncodableValue>& call,
      std::unique_ptr<flutter::MethodResult<EncodableValue>> result) {
    if (call.method_name() == "ackFrame" && call.arguments() != nullptr) {
      const auto* arguments = std::get_if<EncodableMap>(call.arguments());
      const auto* raw_connection = arguments == nullptr
          ? nullptr
          : MapValue(*arguments, "connectionId");
      const auto* connection_id = raw_connection == nullptr
          ? nullptr
          : std::get_if<std::string>(raw_connection);
      if (connection_id == nullptr || !AcknowledgeFrame(*connection_id)) {
        result->Error("disconnected", "No frame is awaiting acknowledgment.");
        return;
      }
      result->Success();
      return;
    }
    if (call.method_name() != "sendFrame" || call.arguments() == nullptr) {
      result->NotImplemented();
      return;
    }
    const auto* arguments = std::get_if<EncodableMap>(call.arguments());
    if (arguments == nullptr) {
      result->Error("invalid_arguments", "Expected a frame map.");
      return;
    }
    const EncodableValue* raw_connection =
        MapValue(*arguments, "connectionId");
    const EncodableValue* raw_frame = MapValue(*arguments, "frame");
    const auto* connection_id = raw_connection == nullptr
        ? nullptr
        : std::get_if<std::string>(raw_connection);
    const auto* frame = raw_frame == nullptr
        ? nullptr
        : std::get_if<std::vector<std::uint8_t>>(raw_frame);
    if (connection_id == nullptr || connection_id->empty() || frame == nullptr ||
        frame->empty() || frame->size() > AgentCliPipeServer::kMaxFrameBytes) {
      result->Error("invalid_arguments", "Invalid frame arguments.");
      return;
    }
    QueueFrame(*connection_id, *frame, std::move(result));
  }

  void QueueFrame(
      const std::string& connection_id,
      const std::vector<std::uint8_t>& frame,
      std::unique_ptr<flutter::MethodResult<EncodableValue>> result) {
    bool rejected = false;
    bool queue_full = false;
    {
      std::lock_guard<std::mutex> lock(lifecycle_mutex_);
      if (stopped_ || !started_) {
        rejected = true;
      } else if (pending_method_writes_ >= kPendingMethodWriteLimit) {
        rejected = true;
        queue_full = true;
      } else {
        ++pending_method_writes_;
        pending_frame_writes_.push_back(PendingWrite{
            connection_id,
            frame,
            std::move(result),
        });
      }
    }
    if (rejected) {
      result->Error(
          queue_full ? "busy" : "disconnected",
          queue_full ? "The Agent CLI write queue is full."
                     : "The Agent CLI bridge is stopped.");
      return;
    }
    writer_available_.notify_one();
  }

  void RunWriter() {
    while (true) {
      PendingWrite pending;
      bool stopping = false;
      {
        std::unique_lock<std::mutex> lock(lifecycle_mutex_);
        writer_available_.wait(lock, [this]() {
          return stopped_ || !pending_frame_writes_.empty();
        });
        if (stopped_ && pending_frame_writes_.empty()) return;
        pending = std::move(pending_frame_writes_.front());
        pending_frame_writes_.pop_front();
        stopping = stopped_;
      }
      if (!stopping && SendFrame(pending.connection_id, pending.frame)) {
        pending.result->Success();
      } else {
        pending.result->Error("disconnected", "The Agent CLI connection is closed.");
      }
      {
        std::lock_guard<std::mutex> lock(lifecycle_mutex_);
        if (pending_method_writes_ > 0) --pending_method_writes_;
      }
    }
  }

  bool SendFrame(const std::string& connection_id,
                 const std::vector<std::uint8_t>& frame) {
    if (IsStopping()) return false;
    std::shared_ptr<AgentCliPipeServer> server;
    {
      std::lock_guard<std::mutex> lock(worker_mutex_);
      for (const auto& worker : workers_) {
        if (worker->connection_id == connection_id) {
          server = worker->server;
          break;
        }
      }
    }
    if (server == nullptr) return false;
    if (server->WriteFrameFor(frame, kFrameWriteTimeoutMs)) return true;
    server->Stop();
    return false;
  }

  bool AcknowledgeFrame(const std::string& connection_id) {
    std::shared_ptr<Worker> worker;
    {
      std::lock_guard<std::mutex> lock(worker_mutex_);
      for (const auto& candidate : workers_) {
        if (candidate->connection_id == connection_id) {
          worker = candidate;
          break;
        }
      }
    }
    if (worker == nullptr) return false;
    {
      std::lock_guard<std::mutex> lock(worker->frame_ack_mutex);
      if (!worker->awaiting_frame_ack) return false;
      worker->awaiting_frame_ack = false;
    }
    worker->frame_ack_available.notify_one();
    return true;
  }

  bool WaitForFrameAcknowledgment(const std::shared_ptr<Worker>& worker) {
    std::unique_lock<std::mutex> lock(worker->frame_ack_mutex);
    const bool acknowledged = worker->frame_ack_available.wait_for(
        lock, std::chrono::milliseconds(kFrameAckTimeoutMs),
        [this, &worker]() {
          return !worker->awaiting_frame_ack || IsStopping();
        });
    const bool keep_running = acknowledged && !IsStopping() &&
                              !worker->awaiting_frame_ack;
    worker->awaiting_frame_ack = false;
    return keep_running;
  }

  void RunWorker(const std::shared_ptr<Worker>& worker) {
    while (true) {
      if (!worker->server->WaitForClientFor(kTransportConnectTimeoutMs)) {
        if (IsStopping()) return;
        worker->server->Stop();
        if (!RestartServer(worker)) return;
        continue;
      }

      std::string connection_id;
      {
        std::lock_guard<std::mutex> lock(worker_mutex_);
        connection_id = "pipe-" + std::to_string(++next_connection_id_);
        worker->connection_id = connection_id;
      }
      if (!Emit("connected", connection_id)) {
        {
          std::lock_guard<std::mutex> lock(worker_mutex_);
          worker->connection_id.clear();
        }
        worker->server->Stop();
        if (!RestartServer(worker)) return;
        continue;
      }

      bool is_first_frame = true;
      while (!IsStopping()) {
        std::vector<std::uint8_t> frame;
        const DWORD read_timeout = is_first_frame
            ? kApplicationHelloTimeoutMs
            : kConnectedClientIdleTimeoutMs;
        if (!worker->server->ReadFrameFor(&frame, read_timeout)) break;
        is_first_frame = false;
        {
          std::lock_guard<std::mutex> lock(worker->frame_ack_mutex);
          worker->awaiting_frame_ack = true;
        }
        if (!Emit("frame", connection_id, &frame)) break;
        if (!WaitForFrameAcknowledgment(worker)) break;
      }

      {
        std::lock_guard<std::mutex> lock(worker_mutex_);
        worker->connection_id.clear();
      }
      if (!IsStopping()) Emit("disconnected", connection_id);
      worker->server->Stop();
      if (!RestartServer(worker)) return;
    }
  }

  bool IsStopping() const {
    std::lock_guard<std::mutex> lock(lifecycle_mutex_);
    return stopped_;
  }

  bool RestartServer(const std::shared_ptr<Worker>& worker) {
    std::lock_guard<std::mutex> lock(lifecycle_mutex_);
    if (stopped_) return false;
    auto server = std::make_shared<AgentCliPipeServer>();
    if (!server->Start(pipe_name_, user_sid_, false)) return false;
    {
      std::lock_guard<std::mutex> worker_lock(worker_mutex_);
      worker->server = std::move(server);
    }
    return true;
  }

  void StopWorkers() {
    std::vector<std::shared_ptr<Worker>> workers;
    {
      std::lock_guard<std::mutex> lock(worker_mutex_);
      workers = workers_;
    }
    for (const auto& worker : workers) worker->server->Stop();
    for (const auto& worker : workers) {
      {
        std::lock_guard<std::mutex> lock(worker->frame_ack_mutex);
        worker->awaiting_frame_ack = false;
      }
      worker->frame_ack_available.notify_all();
    }
    for (const auto& worker : workers) {
      if (worker->thread.joinable()) worker->thread.join();
    }
    {
      std::lock_guard<std::mutex> lock(worker_mutex_);
      workers_.clear();
    }
  }

  void UnregisterChannels() {
    events_.SetStreamHandler(nullptr);
    methods_.SetMethodCallHandler({});
  }

  std::unique_ptr<LockedEventMessenger> event_messenger_;
  flutter::EventChannel<EncodableValue> events_;
  flutter::MethodChannel<EncodableValue> methods_;
  mutable std::mutex lifecycle_mutex_;
  std::mutex worker_mutex_;
  std::mutex event_mutex_;
  std::condition_variable writer_available_;
  std::unique_ptr<EventSink> event_sink_;
  std::deque<EncodableValue> pending_events_;
  std::deque<PendingWrite> pending_frame_writes_;
  std::vector<std::shared_ptr<Worker>> workers_;
  std::thread writer_thread_;
  std::wstring pipe_name_;
  std::wstring user_sid_;
  std::uint64_t next_connection_id_ = 0;
  std::uint32_t pending_method_writes_ = 0;
  bool started_ = false;
  bool stopped_ = false;
};

AgentCliChannelBridge::AgentCliChannelBridge(
    flutter::BinaryMessenger* messenger,
    FlutterDesktopMessengerRef desktop_messenger)
    : impl_(std::make_unique<Impl>(messenger, desktop_messenger)) {}

AgentCliChannelBridge::~AgentCliChannelBridge() = default;

bool AgentCliChannelBridge::Start() { return impl_->Start(); }

void AgentCliChannelBridge::Stop() { impl_->Stop(); }

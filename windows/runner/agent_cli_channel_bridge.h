#ifndef RUNNER_AGENT_CLI_CHANNEL_BRIDGE_H_
#define RUNNER_AGENT_CLI_CHANNEL_BRIDGE_H_

#include <flutter_windows.h>

#include <memory>

namespace flutter {
class BinaryMessenger;
}

class AgentCliChannelBridge {
 public:
  AgentCliChannelBridge(flutter::BinaryMessenger* messenger,
                        FlutterDesktopMessengerRef desktop_messenger);
  AgentCliChannelBridge(const AgentCliChannelBridge&) = delete;
  AgentCliChannelBridge& operator=(const AgentCliChannelBridge&) = delete;
  ~AgentCliChannelBridge();

  bool Start();
  void Stop();

 private:
  class Impl;
  std::unique_ptr<Impl> impl_;
};

#endif  // RUNNER_AGENT_CLI_CHANNEL_BRIDGE_H_

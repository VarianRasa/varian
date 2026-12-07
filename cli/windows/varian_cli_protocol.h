#ifndef VARIAN_CLI_PROTOCOL_H_
#define VARIAN_CLI_PROTOCOL_H_

#include <cstdint>
#include <map>
#include <string>
#include <vector>

struct AgentCliFrameData {
  std::string request_id;
  std::string session_id;
  std::string type;
  std::map<std::string, std::string> payload_strings;
  std::map<std::string, bool> payload_booleans;
  std::map<std::string, std::string> payload_json;
};

std::vector<std::uint8_t> BuildAgentCliHelloFrame(
    const std::string& request_id, const std::string& session_id);
std::vector<std::uint8_t> BuildAgentCliPromptFrame(
    const std::string& request_id, const std::string& session_id,
    const std::string& prompt);
std::vector<std::uint8_t> BuildAgentCliHeartbeatFrame(
    const std::string& request_id, const std::string& session_id);
std::vector<std::uint8_t> BuildAgentCliApprovalFrame(
    const std::string& request_id, const std::string& session_id,
    const std::string& approval_id, bool approved);
std::vector<std::uint8_t> BuildAgentCliCancelFrame(
    const std::string& request_id, const std::string& session_id);
std::vector<std::uint8_t> BuildAgentCliEndSessionFrame(
    const std::string& request_id, const std::string& session_id);
bool ParseAgentCliFrame(const std::vector<std::uint8_t>& frame,
                        AgentCliFrameData* parsed);
bool IsAgentCliHostReadyFrame(const std::vector<std::uint8_t>& frame,
                              const std::string& request_id,
                              const std::string& session_id);
bool IsAgentCliHostWaitingFrame(const std::vector<std::uint8_t>& frame,
                                const std::string& request_id,
                                const std::string& session_id);
bool IsAgentCliSessionBusyFrame(const std::vector<std::uint8_t>& frame,
                                const std::string& request_id,
                                const std::string& session_id);

#endif  // VARIAN_CLI_PROTOCOL_H_

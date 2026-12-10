#include "varian_cli_protocol.h"

#include <algorithm>
#include <cstdint>
#include <map>
#include <string_view>
#include <utility>
#include <vector>

namespace {

constexpr std::uint32_t kJsonFrameVersion = 1;
constexpr std::size_t kMaxFrameBytes = 1024 * 1024;

bool IsValidId(std::string_view value) {
  return !value.empty() && value.size() <= 256 &&
         std::all_of(value.begin(), value.end(), [](char character) {
           return (character >= 'a' && character <= 'z') ||
                  (character >= 'A' && character <= 'Z') ||
                  (character >= '0' && character <= '9') || character == '-' ||
                  character == '_';
         });
}

bool IsValidUtf8(std::string_view value) {
  std::size_t index = 0;
  while (index < value.size()) {
    const auto first = static_cast<std::uint8_t>(value[index]);
    std::uint32_t code_point = 0;
    std::size_t continuation_count = 0;
    if (first <= 0x7f) {
      ++index;
      continue;
    } else if (first >= 0xc2 && first <= 0xdf) {
      code_point = first & 0x1f;
      continuation_count = 1;
    } else if (first >= 0xe0 && first <= 0xef) {
      code_point = first & 0x0f;
      continuation_count = 2;
    } else if (first >= 0xf0 && first <= 0xf4) {
      code_point = first & 0x07;
      continuation_count = 3;
    } else {
      return false;
    }
    if (continuation_count > value.size() - index - 1) return false;
    for (std::size_t offset = 1; offset <= continuation_count; ++offset) {
      const auto next = static_cast<std::uint8_t>(value[index + offset]);
      if ((next & 0xc0) != 0x80) return false;
      code_point = (code_point << 6) | (next & 0x3f);
    }
    if ((continuation_count == 1 && code_point < 0x80) ||
        (continuation_count == 2 && code_point < 0x800) ||
        (continuation_count == 3 && code_point < 0x10000) ||
        (code_point >= 0xd800 && code_point <= 0xdfff) ||
        code_point > 0x10ffff) {
      return false;
    }
    index += continuation_count + 1;
  }
  return true;
}

void AppendUtf8(std::uint32_t code_point, std::string* output) {
  if (code_point <= 0x7f) {
    output->push_back(static_cast<char>(code_point));
  } else if (code_point <= 0x7ff) {
    output->push_back(static_cast<char>(0xc0 | (code_point >> 6)));
    output->push_back(static_cast<char>(0x80 | (code_point & 0x3f)));
  } else if (code_point <= 0xffff) {
    output->push_back(static_cast<char>(0xe0 | (code_point >> 12)));
    output->push_back(static_cast<char>(0x80 | ((code_point >> 6) & 0x3f)));
    output->push_back(static_cast<char>(0x80 | (code_point & 0x3f)));
  } else {
    output->push_back(static_cast<char>(0xf0 | (code_point >> 18)));
    output->push_back(static_cast<char>(0x80 | ((code_point >> 12) & 0x3f)));
    output->push_back(static_cast<char>(0x80 | ((code_point >> 6) & 0x3f)));
    output->push_back(static_cast<char>(0x80 | (code_point & 0x3f)));
  }
}

std::string EscapeJson(std::string_view value) {
  std::string escaped;
  escaped.reserve(value.size() + 2);
  for (const unsigned char character : value) {
    switch (character) {
      case '"':
        escaped += "\\\"";
        break;
      case '\\':
        escaped += "\\\\";
        break;
      case '\b':
        escaped += "\\b";
        break;
      case '\f':
        escaped += "\\f";
        break;
      case '\n':
        escaped += "\\n";
        break;
      case '\r':
        escaped += "\\r";
        break;
      case '\t':
        escaped += "\\t";
        break;
      default:
        if (character < 0x20) {
          constexpr char kHex[] = "0123456789abcdef";
          escaped += "\\u00";
          escaped.push_back(kHex[character >> 4]);
          escaped.push_back(kHex[character & 0x0f]);
        } else {
          escaped.push_back(static_cast<char>(character));
        }
    }
  }
  return escaped;
}

std::vector<std::uint8_t> ToBytes(const std::string& value) {
  if (value.size() > kMaxFrameBytes) return {};
  return std::vector<std::uint8_t>(value.begin(), value.end());
}

std::vector<std::uint8_t> BuildFrame(const std::string& request_id,
                                     const std::string& session_id,
                                     std::string_view type,
                                     std::string_view payload) {
  if (!IsValidId(request_id) || !IsValidId(session_id)) return {};
  return ToBytes("{\"version\":1,\"requestId\":\"" + request_id +
                 "\",\"sessionId\":\"" + session_id +
                 "\",\"type\":\"" + std::string(type) +
                 "\",\"payload\":" + std::string(payload) + "}");
}

struct JsonValue {
  enum class Type { kNull, kBoolean, kNumber, kString, kObject, kArray };
  Type type = Type::kNull;
  std::string text;
  std::string raw;
  bool boolean = false;
  std::map<std::string, JsonValue> object;
  std::vector<JsonValue> array;
};

class JsonParser {
 public:
  explicit JsonParser(std::string_view input) : input_(input) {}

  bool Parse(JsonValue* value) {
    if (value == nullptr || !IsValidUtf8(input_)) return false;
    SkipWhitespace();
    if (!ParseValue(value, 0)) return false;
    SkipWhitespace();
    return position_ == input_.size();
  }

 private:
  static constexpr int kMaxDepth = 32;

  void SkipWhitespace() {
    while (position_ < input_.size() &&
           (input_[position_] == ' ' || input_[position_] == '\t' ||
            input_[position_] == '\n' || input_[position_] == '\r')) {
      ++position_;
    }
  }

  bool ParseString(std::string* value) {
    if (value == nullptr || position_ >= input_.size() ||
        input_[position_++] != '"') {
      return false;
    }
    value->clear();
    while (position_ < input_.size()) {
      const unsigned char character =
          static_cast<unsigned char>(input_[position_++]);
      if (character == '"') return true;
      if (character < 0x20) return false;
      if (character != '\\') {
        value->push_back(static_cast<char>(character));
        continue;
      }
      if (position_ >= input_.size()) return false;
      switch (input_[position_++]) {
        case '"':
          value->push_back('"');
          break;
        case '\\':
          value->push_back('\\');
          break;
        case '/':
          value->push_back('/');
          break;
        case 'b':
          value->push_back('\b');
          break;
        case 'f':
          value->push_back('\f');
          break;
        case 'n':
          value->push_back('\n');
          break;
        case 'r':
          value->push_back('\r');
          break;
        case 't':
          value->push_back('\t');
          break;
        case 'u': {
          std::uint32_t code_point = 0;
          if (!ParseHexCodeUnit(&code_point)) return false;
          if (code_point >= 0xd800 && code_point <= 0xdbff) {
            if (input_.size() - position_ < 6 || input_[position_] != '\\' ||
                input_[position_ + 1] != 'u') {
              return false;
            }
            position_ += 2;
            std::uint32_t low_surrogate = 0;
            if (!ParseHexCodeUnit(&low_surrogate) || low_surrogate < 0xdc00 ||
                low_surrogate > 0xdfff) {
              return false;
            }
            code_point = 0x10000 + ((code_point - 0xd800) << 10) +
                         (low_surrogate - 0xdc00);
          } else if (code_point >= 0xdc00 && code_point <= 0xdfff) {
            return false;
          }
          AppendUtf8(code_point, value);
          break;
        }
        default:
          return false;
      }
    }
    return false;
  }

  bool ParseHexCodeUnit(std::uint32_t* value) {
    if (value == nullptr || input_.size() - position_ < 4) return false;
    std::uint32_t parsed = 0;
    for (int index = 0; index < 4; ++index) {
      const char character = input_[position_++];
      std::uint32_t digit = 0;
      if (character >= '0' && character <= '9') {
        digit = static_cast<std::uint32_t>(character - '0');
      } else if (character >= 'a' && character <= 'f') {
        digit = static_cast<std::uint32_t>(character - 'a' + 10);
      } else if (character >= 'A' && character <= 'F') {
        digit = static_cast<std::uint32_t>(character - 'A' + 10);
      } else {
        return false;
      }
      parsed = (parsed << 4) | digit;
    }
    *value = parsed;
    return true;
  }

  bool ParseValue(JsonValue* value, int depth) {
    if (value == nullptr || depth > kMaxDepth || position_ >= input_.size()) {
      return false;
    }
    SkipWhitespace();
    if (position_ >= input_.size()) return false;
    const std::size_t start = position_;
    const char character = input_[position_];
    bool parsed = false;
    if (character == '"') {
      value->type = JsonValue::Type::kString;
      parsed = ParseString(&value->text);
    } else if (character == '{') {
      parsed = ParseObject(value, depth);
    } else if (character == '[') {
      parsed = ParseArray(value, depth);
    } else if (character == 't') {
      parsed = ParseLiteral("true", value, true);
    } else if (character == 'f') {
      parsed = ParseLiteral("false", value, false);
    } else if (character == 'n') {
      parsed = ParseNull(value);
    } else {
      parsed = ParseNumber(value);
    }
    if (parsed) {
      value->raw = std::string(input_.substr(start, position_ - start));
    }
    return parsed;
  }

  bool ParseLiteral(std::string_view literal, JsonValue* value, bool boolean) {
    if (input_.substr(position_, literal.size()) != literal) return false;
    position_ += literal.size();
    value->type = JsonValue::Type::kBoolean;
    value->boolean = boolean;
    return true;
  }

  bool ParseNull(JsonValue* value) {
    if (input_.substr(position_, 4) != "null") return false;
    position_ += 4;
    value->type = JsonValue::Type::kNull;
    return true;
  }

  bool ParseNumber(JsonValue* value) {
    const std::size_t start = position_;
    if (position_ < input_.size() && input_[position_] == '-') ++position_;
    if (position_ >= input_.size()) return false;
    if (input_[position_] == '0') {
      ++position_;
      if (position_ < input_.size() && input_[position_] >= '0' &&
          input_[position_] <= '9') {
        return false;
      }
    } else {
      if (input_[position_] < '1' || input_[position_] > '9') return false;
      while (position_ < input_.size() && input_[position_] >= '0' &&
             input_[position_] <= '9') {
        ++position_;
      }
    }
    if (position_ < input_.size() && input_[position_] == '.') {
      ++position_;
      const std::size_t fraction_start = position_;
      while (position_ < input_.size() && input_[position_] >= '0' &&
             input_[position_] <= '9') {
        ++position_;
      }
      if (fraction_start == position_) return false;
    }
    if (position_ < input_.size() &&
        (input_[position_] == 'e' || input_[position_] == 'E')) {
      ++position_;
      if (position_ < input_.size() &&
          (input_[position_] == '+' || input_[position_] == '-')) {
        ++position_;
      }
      const std::size_t exponent_start = position_;
      while (position_ < input_.size() && input_[position_] >= '0' &&
             input_[position_] <= '9') {
        ++position_;
      }
      if (exponent_start == position_) return false;
    }
    value->type = JsonValue::Type::kNumber;
    value->text = std::string(input_.substr(start, position_ - start));
    return true;
  }

  bool ParseObject(JsonValue* value, int depth) {
    ++position_;
    SkipWhitespace();
    value->type = JsonValue::Type::kObject;
    if (position_ < input_.size() && input_[position_] == '}') {
      ++position_;
      return true;
    }
    while (position_ < input_.size()) {
      std::string key;
      if (!ParseString(&key)) return false;
      SkipWhitespace();
      if (position_ >= input_.size() || input_[position_++] != ':') return false;
      JsonValue member;
      if (!ParseValue(&member, depth + 1) ||
          !value->object.emplace(std::move(key), std::move(member)).second) {
        return false;
      }
      SkipWhitespace();
      if (position_ >= input_.size()) return false;
      const char delimiter = input_[position_++];
      if (delimiter == '}') return true;
      if (delimiter != ',') return false;
      SkipWhitespace();
    }
    return false;
  }

  bool ParseArray(JsonValue* value, int depth) {
    ++position_;
    SkipWhitespace();
    value->type = JsonValue::Type::kArray;
    if (position_ < input_.size() && input_[position_] == ']') {
      ++position_;
      return true;
    }
    while (position_ < input_.size()) {
      JsonValue item;
      if (!ParseValue(&item, depth + 1)) return false;
      value->array.push_back(std::move(item));
      SkipWhitespace();
      if (position_ >= input_.size()) return false;
      const char delimiter = input_[position_++];
      if (delimiter == ']') return true;
      if (delimiter != ',') return false;
      SkipWhitespace();
    }
    return false;
  }

  std::string_view input_;
  std::size_t position_ = 0;
};

const JsonValue* Find(const JsonValue& object, std::string_view key) {
  if (object.type != JsonValue::Type::kObject) return nullptr;
  const auto found = object.object.find(std::string(key));
  return found == object.object.end() ? nullptr : &found->second;
}

bool Correlates(const AgentCliFrameData& parsed,
                const std::string& request_id,
                const std::string& session_id) {
  return parsed.request_id == request_id && parsed.session_id == session_id;
}

}  // namespace

std::vector<std::uint8_t> BuildAgentCliHelloFrame(
    const std::string& request_id, const std::string& session_id) {
  return BuildFrame(request_id, session_id, "hello",
                    "{\"client\":\"varian_cli\"}");
}

std::vector<std::uint8_t> BuildAgentCliPromptFrame(
    const std::string& request_id, const std::string& session_id,
    const std::string& prompt) {
  if (!IsValidUtf8(prompt) || prompt.empty() || prompt.size() > 16000) {
    return {};
  }
  std::size_t utf16_units = 0;
  for (const unsigned char byte : prompt) {
    if ((byte & 0xc0) == 0x80) continue;
    utf16_units += byte >= 0xf0 ? 2 : 1;
    if (utf16_units > 4000) return {};
  }
  return BuildFrame(request_id, session_id, "user_prompt",
                    "{\"prompt\":\"" + EscapeJson(prompt) + "\"}");
}

std::vector<std::uint8_t> BuildAgentCliHeartbeatFrame(
    const std::string& request_id, const std::string& session_id) {
  return BuildFrame(request_id, session_id, "heartbeat", "{}");
}

std::vector<std::uint8_t> BuildAgentCliApprovalFrame(
    const std::string& request_id, const std::string& session_id,
    const std::string& approval_id, bool approved) {
  if (!IsValidId(approval_id)) return {};
  return BuildFrame(request_id, session_id, "approval_response",
                    "{\"approvalId\":\"" + approval_id +
                        "\",\"approved\":" +
                        (approved ? "true}" : "false}"));
}

std::vector<std::uint8_t> BuildAgentCliCancelFrame(
    const std::string& request_id, const std::string& session_id) {
  return BuildFrame(request_id, session_id, "cancel_turn", "{}");
}

std::vector<std::uint8_t> BuildAgentCliEndSessionFrame(
    const std::string& request_id, const std::string& session_id) {
  return BuildFrame(request_id, session_id, "end_session", "{}");
}

bool ParseAgentCliFrame(const std::vector<std::uint8_t>& frame,
                        AgentCliFrameData* parsed) {
  if (parsed == nullptr || frame.empty() || frame.size() > kMaxFrameBytes) {
    return false;
  }
  const std::string input(frame.begin(), frame.end());
  JsonValue root;
  if (!JsonParser(input).Parse(&root) ||
      root.type != JsonValue::Type::kObject || root.object.size() != 5) {
    return false;
  }
  const JsonValue* version = Find(root, "version");
  const JsonValue* request_id = Find(root, "requestId");
  const JsonValue* session_id = Find(root, "sessionId");
  const JsonValue* type = Find(root, "type");
  const JsonValue* payload = Find(root, "payload");
  if (version == nullptr || version->type != JsonValue::Type::kNumber ||
      version->text != "1" || request_id == nullptr ||
      request_id->type != JsonValue::Type::kString || session_id == nullptr ||
      session_id->type != JsonValue::Type::kString || type == nullptr ||
      type->type != JsonValue::Type::kString || payload == nullptr ||
      payload->type != JsonValue::Type::kObject ||
      !IsValidId(request_id->text) || !IsValidId(session_id->text) ||
      type->text.empty() || type->text.size() > 64) {
    return false;
  }
  static const std::vector<std::string> kExpectedFields = {
      "payload", "requestId", "sessionId", "type", "version"};
  for (const auto& [key, value] : root.object) {
    (void)value;
    if (std::find(kExpectedFields.begin(), kExpectedFields.end(), key) ==
        kExpectedFields.end()) {
      return false;
    }
  }

  AgentCliFrameData result;
  result.request_id = request_id->text;
  result.session_id = session_id->text;
  result.type = type->text;
  for (const auto& [key, value] : payload->object) {
    if (value.type == JsonValue::Type::kString) {
      result.payload_strings.emplace(key, value.text);
    } else if (value.type == JsonValue::Type::kBoolean) {
      result.payload_booleans.emplace(key, value.boolean);
    }
    result.payload_json.emplace(key, value.raw);
  }
  *parsed = std::move(result);
  return true;
}

bool IsAgentCliHostReadyFrame(const std::vector<std::uint8_t>& frame,
                              const std::string& request_id,
                              const std::string& session_id) {
  AgentCliFrameData parsed;
  if (!ParseAgentCliFrame(frame, &parsed) ||
      !Correlates(parsed, request_id, session_id) ||
      parsed.type != "host_ready") {
    return false;
  }
  const auto ready = parsed.payload_booleans.find("ready");
  return ready != parsed.payload_booleans.end() && ready->second;
}

bool IsAgentCliHostWaitingFrame(const std::vector<std::uint8_t>& frame,
                                const std::string& request_id,
                                const std::string& session_id) {
  AgentCliFrameData parsed;
  return ParseAgentCliFrame(frame, &parsed) &&
         Correlates(parsed, request_id, session_id) &&
         parsed.type == "host_waiting_for_app_ready";
}

bool IsAgentCliSessionBusyFrame(const std::vector<std::uint8_t>& frame,
                                const std::string& request_id,
                                const std::string& session_id) {
  AgentCliFrameData parsed;
  if (!ParseAgentCliFrame(frame, &parsed) ||
      !Correlates(parsed, request_id, session_id) ||
      parsed.type != "session_busy") {
    return false;
  }
  const auto active = parsed.payload_booleans.find("active");
  return active != parsed.payload_booleans.end() && active->second;
}


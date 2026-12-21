// Strict JSON validator, pretty-printer and minifier written in C++20.
// The parser keeps the original number tokens so formatting never loses precision.
#include "at_native.h"

#include <cstdint>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <memory>
#include <string>
#include <utility>
#include <vector>

namespace {

constexpr int kMaxDepth = 256;

enum class Type { Null, Bool, Number, String, Array, Object };

struct Value {
  Type type = Type::Null;
  bool boolean = false;
  std::string text;  // number literal or decoded string bytes
  std::vector<std::unique_ptr<Value>> items;
  std::vector<std::pair<std::string, std::unique_ptr<Value>>> members;
};

struct Error {
  bool set = false;
  size_t offset = 0;
  std::string message;
};

class Parser {
 public:
  Parser(const char* data, size_t size) : data_(data), size_(size) {}

  bool parse(Value& out, Error& error) {
    skip_ws();
    if (!parse_value(out, 0, error)) {
      return false;
    }
    skip_ws();
    if (pos_ != size_) {
      return fail(error, "Unexpected trailing characters after JSON value");
    }
    return true;
  }

 private:
  const char* data_;
  size_t size_;
  size_t pos_ = 0;

  bool fail(Error& error, const char* message) {
    error.set = true;
    error.offset = pos_;
    error.message = message;
    return false;
  }

  void skip_ws() {
    while (pos_ < size_) {
      char c = data_[pos_];
      if (c == ' ' || c == '\t' || c == '\n' || c == '\r') {
        ++pos_;
      } else {
        break;
      }
    }
  }

  bool parse_value(Value& out, int depth, Error& error) {
    if (depth > kMaxDepth) {
      return fail(error, "Maximum nesting depth exceeded");
    }
    if (pos_ >= size_) {
      return fail(error, "Unexpected end of input");
    }
    char c = data_[pos_];
    switch (c) {
      case 'n':
        return parse_literal("null", Type::Null, out, error);
      case 't':
        if (!parse_literal("true", Type::Bool, out, error)) return false;
        out.boolean = true;
        return true;
      case 'f':
        if (!parse_literal("false", Type::Bool, out, error)) return false;
        out.boolean = false;
        return true;
      case '"':
        out.type = Type::String;
        return parse_string(out.text, error);
      case '[':
        return parse_array(out, depth, error);
      case '{':
        return parse_object(out, depth, error);
      default:
        if (c == '-' || (c >= '0' && c <= '9')) {
          return parse_number(out, error);
        }
        return fail(error, "Unexpected character");
    }
  }

  bool parse_literal(const char* literal, Type type, Value& out, Error& error) {
    size_t len = std::strlen(literal);
    if (size_ - pos_ < len || std::memcmp(data_ + pos_, literal, len) != 0) {
      return fail(error, "Invalid literal");
    }
    pos_ += len;
    out.type = type;
    return true;
  }

  bool parse_number(Value& out, Error& error) {
    size_t start = pos_;
    if (pos_ < size_ && data_[pos_] == '-') ++pos_;
    if (pos_ >= size_) return fail(error, "Incomplete number");
    if (data_[pos_] == '0') {
      ++pos_;
    } else if (data_[pos_] >= '1' && data_[pos_] <= '9') {
      while (pos_ < size_ && data_[pos_] >= '0' && data_[pos_] <= '9') ++pos_;
    } else {
      return fail(error, "Invalid number");
    }
    if (pos_ < size_ && data_[pos_] == '.') {
      ++pos_;
      size_t digits = pos_;
      while (pos_ < size_ && data_[pos_] >= '0' && data_[pos_] <= '9') ++pos_;
      if (pos_ == digits) return fail(error, "Expected digits after decimal point");
    }
    if (pos_ < size_ && (data_[pos_] == 'e' || data_[pos_] == 'E')) {
      ++pos_;
      if (pos_ < size_ && (data_[pos_] == '+' || data_[pos_] == '-')) ++pos_;
      size_t digits = pos_;
      while (pos_ < size_ && data_[pos_] >= '0' && data_[pos_] <= '9') ++pos_;
      if (pos_ == digits) return fail(error, "Expected digits in exponent");
    }
    out.type = Type::Number;
    out.text.assign(data_ + start, pos_ - start);
    return true;
  }

  static int hex_value(char c) {
    if (c >= '0' && c <= '9') return c - '0';
    if (c >= 'a' && c <= 'f') return c - 'a' + 10;
    if (c >= 'A' && c <= 'F') return c - 'A' + 10;
    return -1;
  }

  bool read_hex4(uint32_t& code, Error& error) {
    if (size_ - pos_ < 4) return fail(error, "Incomplete unicode escape");
    code = 0;
    for (int i = 0; i < 4; ++i) {
      int v = hex_value(data_[pos_ + i]);
      if (v < 0) return fail(error, "Invalid unicode escape");
      code = (code << 4) | static_cast<uint32_t>(v);
    }
    pos_ += 4;
    return true;
  }

  static void append_utf8(std::string& target, uint32_t cp) {
    if (cp < 0x80) {
      target.push_back(static_cast<char>(cp));
    } else if (cp < 0x800) {
      target.push_back(static_cast<char>(0xC0 | (cp >> 6)));
      target.push_back(static_cast<char>(0x80 | (cp & 0x3F)));
    } else if (cp < 0x10000) {
      target.push_back(static_cast<char>(0xE0 | (cp >> 12)));
      target.push_back(static_cast<char>(0x80 | ((cp >> 6) & 0x3F)));
      target.push_back(static_cast<char>(0x80 | (cp & 0x3F)));
    } else {
      target.push_back(static_cast<char>(0xF0 | (cp >> 18)));
      target.push_back(static_cast<char>(0x80 | ((cp >> 12) & 0x3F)));
      target.push_back(static_cast<char>(0x80 | ((cp >> 6) & 0x3F)));
      target.push_back(static_cast<char>(0x80 | (cp & 0x3F)));
    }
  }

  bool parse_string(std::string& out, Error& error) {
    if (pos_ >= size_ || data_[pos_] != '"') return fail(error, "Expected string");
    ++pos_;
    out.clear();
    while (pos_ < size_) {
      unsigned char c = static_cast<unsigned char>(data_[pos_++]);
      if (c == '"') {
        return true;
      }
      if (c < 0x20) {
        --pos_;
        return fail(error, "Unescaped control character in string");
      }
      if (c != '\\') {
        out.push_back(static_cast<char>(c));
        continue;
      }
      if (pos_ >= size_) return fail(error, "Unterminated escape sequence");
      char esc = data_[pos_++];
      switch (esc) {
        case '"': out.push_back('"'); break;
        case '\\': out.push_back('\\'); break;
        case '/': out.push_back('/'); break;
        case 'b': out.push_back('\b'); break;
        case 'f': out.push_back('\f'); break;
        case 'n': out.push_back('\n'); break;
        case 'r': out.push_back('\r'); break;
        case 't': out.push_back('\t'); break;
        case 'u': {
          uint32_t code = 0;
          if (!read_hex4(code, error)) return false;
          if (code >= 0xD800 && code <= 0xDBFF) {
            if (size_ - pos_ < 2 || data_[pos_] != '\\' || data_[pos_ + 1] != 'u') {
              return fail(error, "High surrogate without low surrogate");
            }
            pos_ += 2;
            uint32_t low = 0;
            if (!read_hex4(low, error)) return false;
            if (low < 0xDC00 || low > 0xDFFF) {
              return fail(error, "Invalid low surrogate");
            }
            code = 0x10000 + ((code - 0xD800) << 10) + (low - 0xDC00);
          } else if (code >= 0xDC00 && code <= 0xDFFF) {
            return fail(error, "Unexpected low surrogate");
          }
          append_utf8(out, code);
          break;
        }
        default:
          --pos_;
          return fail(error, "Invalid escape sequence");
      }
    }
    return fail(error, "Unterminated string");
  }

  bool parse_array(Value& out, int depth, Error& error) {
    out.type = Type::Array;
    ++pos_;
    skip_ws();
    if (pos_ < size_ && data_[pos_] == ']') {
      ++pos_;
      return true;
    }
    while (true) {
      skip_ws();
      auto item = std::make_unique<Value>();
      if (!parse_value(*item, depth + 1, error)) return false;
      out.items.push_back(std::move(item));
      skip_ws();
      if (pos_ >= size_) return fail(error, "Unterminated array");
      if (data_[pos_] == ',') {
        ++pos_;
        continue;
      }
      if (data_[pos_] == ']') {
        ++pos_;
        return true;
      }
      return fail(error, "Expected ',' or ']' in array");
    }
  }

  bool parse_object(Value& out, int depth, Error& error) {
    out.type = Type::Object;
    ++pos_;
    skip_ws();
    if (pos_ < size_ && data_[pos_] == '}') {
      ++pos_;
      return true;
    }
    while (true) {
      skip_ws();
      std::string key;
      if (pos_ >= size_ || data_[pos_] != '"') {
        return fail(error, "Expected string key in object");
      }
      if (!parse_string(key, error)) return false;
      skip_ws();
      if (pos_ >= size_ || data_[pos_] != ':') {
        return fail(error, "Expected ':' after object key");
      }
      ++pos_;
      skip_ws();
      auto value = std::make_unique<Value>();
      if (!parse_value(*value, depth + 1, error)) return false;
      out.members.emplace_back(std::move(key), std::move(value));
      skip_ws();
      if (pos_ >= size_) return fail(error, "Unterminated object");
      if (data_[pos_] == ',') {
        ++pos_;
        continue;
      }
      if (data_[pos_] == '}') {
        ++pos_;
        return true;
      }
      return fail(error, "Expected ',' or '}' in object");
    }
  }
};

void append_escaped(std::string& out, const std::string& value) {
  out.push_back('"');
  for (unsigned char c : value) {
    switch (c) {
      case '"': out += "\\\""; break;
      case '\\': out += "\\\\"; break;
      case '\b': out += "\\b"; break;
      case '\f': out += "\\f"; break;
      case '\n': out += "\\n"; break;
      case '\r': out += "\\r"; break;
      case '\t': out += "\\t"; break;
      default:
        if (c < 0x20) {
          char buf[8];
          std::snprintf(buf, sizeof(buf), "\\u%04x", static_cast<unsigned int>(c));
          out += buf;
        } else {
          out.push_back(static_cast<char>(c));
        }
    }
  }
  out.push_back('"');
}

void write_value(std::string& out, const Value& value, int indent, int level) {
  const bool pretty = indent > 0;
  switch (value.type) {
    case Type::Null: out += "null"; break;
    case Type::Bool: out += value.boolean ? "true" : "false"; break;
    case Type::Number: out += value.text; break;
    case Type::String: append_escaped(out, value.text); break;
    case Type::Array: {
      if (value.items.empty()) {
        out += "[]";
        break;
      }
      out.push_back('[');
      for (size_t i = 0; i < value.items.size(); ++i) {
        if (i > 0) out.push_back(',');
        if (pretty) {
          out.push_back('\n');
          out.append(static_cast<size_t>((level + 1) * indent), ' ');
        }
        write_value(out, *value.items[i], indent, level + 1);
      }
      if (pretty) {
        out.push_back('\n');
        out.append(static_cast<size_t>(level * indent), ' ');
      }
      out.push_back(']');
      break;
    }
    case Type::Object: {
      if (value.members.empty()) {
        out += "{}";
        break;
      }
      out.push_back('{');
      for (size_t i = 0; i < value.members.size(); ++i) {
        if (i > 0) out.push_back(',');
        if (pretty) {
          out.push_back('\n');
          out.append(static_cast<size_t>((level + 1) * indent), ' ');
        }
        append_escaped(out, value.members[i].first);
        out += pretty ? ": " : ":";
        write_value(out, *value.members[i].second, indent, level + 1);
      }
      if (pretty) {
        out.push_back('\n');
        out.append(static_cast<size_t>(level * indent), ' ');
      }
      out.push_back('}');
      break;
    }
  }
}

AtStatus validate_and_parse(const char* input, size_t length, Value& value, std::string& message) {
  if (input == nullptr && length > 0) {
    message = "Input pointer is null";
    return AT_ERR_INVALID_ARGUMENT;
  }
  Error error;
  Parser parser(input != nullptr ? input : "", length);
  if (!parser.parse(value, error)) {
    char header[64];
    std::snprintf(header, sizeof(header), "JSON error at offset %zu: ", error.offset);
    message = header + error.message;
    return AT_ERR_JSON_SYNTAX;
  }
  return AT_OK;
}

char* duplicate_string(const std::string& value) {
  char* buffer = static_cast<char*>(std::malloc(value.size() + 1));
  if (buffer == nullptr) return nullptr;
  std::memcpy(buffer, value.c_str(), value.size() + 1);
  return buffer;
}

}  // namespace

extern "C" {

AtStatus at_json_validate(const char* input, size_t length, char* error, size_t error_capacity) {
  if (error != nullptr && error_capacity > 0) {
    error[0] = '\0';
  }
  Value value;
  std::string message;
  AtStatus status = validate_and_parse(input, length, value, message);
  if (status != AT_OK && error != nullptr && error_capacity > 0) {
    size_t copy = message.size() < error_capacity - 1 ? message.size() : error_capacity - 1;
    std::memcpy(error, message.data(), copy);
    error[copy] = '\0';
  }
  return status;
}

AtStatus at_json_format(const char* input, size_t length, uint32_t indent, char** out) {
  if (out == nullptr || indent > 16) return AT_ERR_INVALID_ARGUMENT;
  *out = nullptr;
  Value value;
  std::string message;
  AtStatus status = validate_and_parse(input, length, value, message);
  if (status != AT_OK) return status;
  std::string formatted;
  write_value(formatted, value, static_cast<int>(indent), 0);
  if (indent > 0) formatted.push_back('\n');
  char* buffer = duplicate_string(formatted);
  if (buffer == nullptr) return AT_ERR_OUT_OF_MEMORY;
  *out = buffer;
  return AT_OK;
}

AtStatus at_json_minify(const char* input, size_t length, char** out) {
  if (out == nullptr) return AT_ERR_INVALID_ARGUMENT;
  *out = nullptr;
  Value value;
  std::string message;
  AtStatus status = validate_and_parse(input, length, value, message);
  if (status != AT_OK) return status;
  std::string compact;
  write_value(compact, value, 0, 0);
  char* buffer = duplicate_string(compact);
  if (buffer == nullptr) return AT_ERR_OUT_OF_MEMORY;
  *out = buffer;
  return AT_OK;
}

}  // extern "C"

// UTF-8 text statistics and transforms written in C++20. No platform dependencies.
#include "at_native.h"

#include <cstdlib>
#include <cstring>
#include <string>
#include <vector>

namespace {

// Decodes one UTF-8 code point at index i. Returns 0 and does not advance on
// invalid input, so callers can report AT_ERR_INVALID_UTF8.
size_t decode_utf8(const unsigned char* data, size_t size, size_t i, uint32_t& code) {
  if (i >= size) return 0;
  unsigned char c = data[i];
  if (c < 0x80) {
    code = c;
    return 1;
  }
  size_t extra = 0;
  uint32_t value = 0;
  if ((c & 0xE0) == 0xC0) {
    extra = 1;
    value = c & 0x1F;
  } else if ((c & 0xF0) == 0xE0) {
    extra = 2;
    value = c & 0x0F;
  } else if ((c & 0xF8) == 0xF0) {
    extra = 3;
    value = c & 0x07;
  } else {
    return 0;
  }
  if (i + extra >= size) return 0;
  for (size_t k = 1; k <= extra; ++k) {
    unsigned char next = data[i + k];
    if ((next & 0xC0) != 0x80) return 0;
    value = (value << 6) | (next & 0x3F);
  }
  // Reject overlong encodings, surrogates and values above U+10FFFF.
  if ((extra == 1 && value < 0x80) || (extra == 2 && value < 0x800) ||
      (extra == 3 && value < 0x10000) || value > 0x10FFFF ||
      (value >= 0xD800 && value <= 0xDFFF)) {
    return 0;
  }
  code = value;
  return extra + 1;
}

bool is_space(uint32_t cp) {
  return cp == ' ' || cp == '\t' || cp == '\n' || cp == '\r' || cp == '\f' || cp == '\v' ||
         cp == 0x00A0 || cp == 0x2007 || cp == 0x202F || cp == 0x3000;
}

void append_utf8(std::string& out, uint32_t cp) {
  if (cp < 0x80) {
    out.push_back(static_cast<char>(cp));
  } else if (cp < 0x800) {
    out.push_back(static_cast<char>(0xC0 | (cp >> 6)));
    out.push_back(static_cast<char>(0x80 | (cp & 0x3F)));
  } else if (cp < 0x10000) {
    out.push_back(static_cast<char>(0xE0 | (cp >> 12)));
    out.push_back(static_cast<char>(0x80 | ((cp >> 6) & 0x3F)));
    out.push_back(static_cast<char>(0x80 | (cp & 0x3F)));
  } else {
    out.push_back(static_cast<char>(0xF0 | (cp >> 18)));
    out.push_back(static_cast<char>(0x80 | ((cp >> 12) & 0x3F)));
    out.push_back(static_cast<char>(0x80 | ((cp >> 6) & 0x3F)));
    out.push_back(static_cast<char>(0x80 | (cp & 0x3F)));
  }
}

}  // namespace

extern "C" {

AtStatus at_text_stats(const char* input, size_t length, AtTextStats* out) {
  if (out == nullptr || (input == nullptr && length > 0)) return AT_ERR_INVALID_ARGUMENT;
  std::memset(out, 0, sizeof(*out));
  out->bytes = length;
  if (length == 0) return AT_OK;

  const unsigned char* data = reinterpret_cast<const unsigned char*>(input);
  std::vector<uint32_t> code_points;
  code_points.reserve(length);
  size_t i = 0;
  while (i < length) {
    uint32_t cp = 0;
    size_t step = decode_utf8(data, length, i, cp);
    if (step == 0) return AT_ERR_INVALID_UTF8;
    code_points.push_back(cp);
    i += step;
  }

  bool in_word = false;
  uint64_t words = 0;
  uint64_t lines = 0;
  uint64_t non_ascii = 0;
  for (uint32_t cp : code_points) {
    if (cp > 0x7F) ++non_ascii;
    if (is_space(cp)) {
      if (in_word) {
        ++words;
        in_word = false;
      }
      if (cp == '\n') ++lines;
    } else {
      in_word = true;
    }
  }
  if (in_word) ++words;
  if (code_points.back() != '\n') ++lines;

  out->code_points = code_points.size();
  out->words = words;
  out->lines = lines;
  out->non_ascii_code_points = non_ascii;
  return AT_OK;
}

AtStatus at_text_transform(const char* input, size_t length, uint32_t mode, char** out) {
  if (out == nullptr || (input == nullptr && length > 0)) return AT_ERR_INVALID_ARGUMENT;
  *out = nullptr;
  const unsigned char* data = reinterpret_cast<const unsigned char*>(input != nullptr ? input : "");
  std::vector<uint32_t> code_points;
  code_points.reserve(length);
  size_t i = 0;
  while (i < length) {
    uint32_t cp = 0;
    size_t step = decode_utf8(data, length, i, cp);
    if (step == 0) return AT_ERR_INVALID_UTF8;
    code_points.push_back(cp);
    i += step;
  }

  std::string result;
  result.reserve(length);
  switch (mode) {
    case AT_TEXT_UPPERCASE:
      for (uint32_t cp : code_points) {
        if (cp >= 'a' && cp <= 'z') cp -= 32;
        append_utf8(result, cp);
      }
      break;
    case AT_TEXT_LOWERCASE:
      for (uint32_t cp : code_points) {
        if (cp >= 'A' && cp <= 'Z') cp += 32;
        append_utf8(result, cp);
      }
      break;
    case AT_TEXT_REVERSE:
      for (auto it = code_points.rbegin(); it != code_points.rend(); ++it) {
        append_utf8(result, *it);
      }
      break;
    default:
      return AT_ERR_INVALID_ARGUMENT;
  }

  char* buffer = static_cast<char*>(std::malloc(result.size() + 1));
  if (buffer == nullptr) return AT_ERR_OUT_OF_MEMORY;
  std::memcpy(buffer, result.data(), result.size());
  buffer[result.size()] = '\0';
  *out = buffer;
  return AT_OK;
}

}  // extern "C"

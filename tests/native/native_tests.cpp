// Host-side unit tests for the portable native core (C and C++20).
#include "at_native.h"

#include <cstdio>
#include <cstring>
#include <string>

namespace {

int failures = 0;

#define CHECK(condition)                                                          \
  do {                                                                            \
    if (!(condition)) {                                                           \
      std::fprintf(stderr, "FAIL %s:%d: %s\n", __FILE__, __LINE__, #condition);   \
      ++failures;                                                                 \
    }                                                                             \
  } while (0)

void test_identity() {
  CHECK(at_abi_version() == 1u);
  CHECK(std::strstr(at_build_info(), "at-native") != nullptr);
}

void test_crc32() {
  const char* input = "123456789";
  CHECK(at_crc32(reinterpret_cast<const uint8_t*>(input), 9) == 0xCBF43926u);
  CHECK(at_crc32(nullptr, 0) == 0u);
}

void test_base64() {
  const char* text = "App Template";
  char* encoded = nullptr;
  CHECK(at_base64_encode(reinterpret_cast<const uint8_t*>(text), std::strlen(text), &encoded) == AT_OK);
  CHECK(encoded != nullptr && std::string(encoded) == "QXBwIFRlbXBsYXRl");
  uint8_t* decoded = nullptr;
  size_t decoded_length = 0;
  CHECK(at_base64_decode(encoded, std::strlen(encoded), &decoded, &decoded_length) == AT_OK);
  CHECK(decoded_length == std::strlen(text));
  CHECK(std::memcmp(decoded, text, decoded_length) == 0);
  at_string_free(encoded);
  at_buffer_free(decoded);

  char* invalid = nullptr;
  uint8_t* out = nullptr;
  size_t out_length = 0;
  CHECK(at_base64_decode("!!!!", 4, &out, &out_length) == AT_ERR_INVALID_ARGUMENT);
  CHECK(out == nullptr);
  CHECK(at_base64_encode(nullptr, 1, &invalid) == AT_ERR_INVALID_ARGUMENT);
  CHECK(at_base64_decode("abc", 3, &out, &out_length) == AT_ERR_INVALID_ARGUMENT);
}

void test_json() {
  const char* source = "{\"a\":[1,2,{\"b\":true}],\"c\":null}";
  char error[256];
  CHECK(at_json_validate(source, std::strlen(source), error, sizeof(error)) == AT_OK);
  CHECK(at_json_validate("{\"a\":}", 6, error, sizeof(error)) == AT_ERR_JSON_SYNTAX);
  CHECK(std::strstr(error, "offset") != nullptr);

  char* pretty = nullptr;
  CHECK(at_json_format(source, std::strlen(source), 2, &pretty) == AT_OK);
  CHECK(pretty != nullptr && std::strstr(pretty, "\n  \"a\": [") != nullptr);
  char* compact = nullptr;
  CHECK(at_json_minify(pretty, std::strlen(pretty), &compact) == AT_OK);
  CHECK(compact != nullptr && std::string(compact) == source);
  at_string_free(pretty);
  at_string_free(compact);

  char* out = nullptr;
  CHECK(at_json_minify("[1, 2", 5, &out) == AT_ERR_JSON_SYNTAX);
  CHECK(out == nullptr);
  CHECK(at_json_format("[1]", 3, 99, &out) == AT_ERR_INVALID_ARGUMENT);
}

void test_text() {
  const char* text = "Hello native world\ncaf\xC3\xA9 \xF0\x9F\x9A\x80";
  AtTextStats stats;
  CHECK(at_text_stats(text, std::strlen(text), &stats) == AT_OK);
  CHECK(stats.words == 5);
  CHECK(stats.lines == 2);
  CHECK(stats.code_points == 25);
  CHECK(stats.non_ascii_code_points == 2);

  char* upper = nullptr;
  CHECK(at_text_transform("Abc xyz", 7, AT_TEXT_UPPERCASE, &upper) == AT_OK);
  CHECK(upper != nullptr && std::string(upper) == "ABC XYZ");
  at_string_free(upper);

  char* reversed = nullptr;
  CHECK(at_text_transform("h\xC3\xA9llo", 6, AT_TEXT_REVERSE, &reversed) == AT_OK);
  CHECK(reversed != nullptr && std::string(reversed) == "oll\xC3\xA9h");
  at_string_free(reversed);

  char* invalid = nullptr;
  CHECK(at_text_transform("abc", 3, 99, &invalid) == AT_ERR_INVALID_ARGUMENT);
  const char bad_utf8[] = {'a', static_cast<char>(0xFF), 'b'};
  CHECK(at_text_stats(bad_utf8, 3, &stats) == AT_ERR_INVALID_UTF8);
  CHECK(at_text_stats(nullptr, 1, &stats) == AT_ERR_INVALID_ARGUMENT);
}

}  // namespace

int main() {
  test_identity();
  test_crc32();
  test_base64();
  test_json();
  test_text();
  if (failures == 0) {
    std::printf("native_tests: all checks passed\n");
    return 0;
  }
  std::fprintf(stderr, "native_tests: %d check(s) failed\n", failures);
  return 1;
}

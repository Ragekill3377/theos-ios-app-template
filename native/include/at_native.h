#ifndef APP_TEMPLATE_NATIVE_H
#define APP_TEMPLATE_NATIVE_H

#include <stddef.h>
#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

/* Stable C ABI shared by Dart FFI and native platform code. */
#define AT_ABI_VERSION 1u

typedef enum AtStatus {
  AT_OK = 0,
  AT_ERR_INVALID_ARGUMENT = 1,
  AT_ERR_OUT_OF_MEMORY = 2,
  AT_ERR_INVALID_UTF8 = 3,
  AT_ERR_JSON_SYNTAX = 4,
  AT_ERR_BUFFER_TOO_SMALL = 5,
  AT_ERR_UNSUPPORTED = 6,
  AT_ERR_INTERNAL = 7
} AtStatus;

typedef struct AtTextStats {
  uint64_t bytes;
  uint64_t code_points;
  uint64_t words;
  uint64_t lines;
  uint64_t non_ascii_code_points;
} AtTextStats;

typedef struct AtPlatformInfo {
  char device_model[128];
  char system_name[64];
  char system_version[64];
  char locale[64];
  char bundle_identifier[160];
  char documents_directory[1024];
  uint32_t physical_memory_mb;
  uint32_t processor_count;
} AtPlatformInfo;

typedef enum AtTextTransform {
  AT_TEXT_UPPERCASE = 1,
  AT_TEXT_LOWERCASE = 2,
  AT_TEXT_REVERSE = 3
} AtTextTransform;

/* ABI and build identity. */
uint32_t at_abi_version(void);
const char *at_build_info(void);

/* Ownership: every non-const pointer returned through an out parameter is
 * allocated by the native library and must be released with the matching
 * free function. NULL is always safe to pass to at_string_free/at_buffer_free. */
void at_string_free(char *value);
void at_buffer_free(void *buffer);

/* C utility: CRC-32 (IEEE 802.3) and Base64. */
uint32_t at_crc32(const uint8_t *data, size_t length);
AtStatus at_base64_encode(const uint8_t *data, size_t length, char **out);
AtStatus at_base64_decode(const char *input, size_t length, uint8_t **out_data, size_t *out_length);

/* C++20 utilities: strict JSON validator, formatter and minifier. */
AtStatus at_json_validate(const char *input, size_t length, char *error, size_t error_capacity);
AtStatus at_json_format(const char *input, size_t length, uint32_t indent, char **out);
AtStatus at_json_minify(const char *input, size_t length, char **out);

/* C++20 utilities: UTF-8 aware text statistics and transforms. */
AtStatus at_text_stats(const char *input, size_t length, AtTextStats *out);
AtStatus at_text_transform(const char *input, size_t length, uint32_t mode, char **out);

/* iOS platform services implemented in Objective-C++ (not available off-device). */
AtStatus at_platform_get_info(AtPlatformInfo *out);
AtStatus at_platform_clipboard_get(char **out);
AtStatus at_platform_clipboard_set(const char *input, size_t length);

#ifdef __cplusplus
}
#endif

#endif /* APP_TEMPLATE_NATIVE_H */

/* Portable C utilities: CRC-32 and Base64. No platform or Flutter dependencies. */
#include "at_native.h"

#include <stdlib.h>
#include <string.h>

static uint32_t g_crc32_table[256];
static int g_crc32_ready = 0;

static void crc32_init(void) {
  if (g_crc32_ready) {
    return;
  }
  for (uint32_t i = 0; i < 256; ++i) {
    uint32_t c = i;
    for (int bit = 0; bit < 8; ++bit) {
      c = (c & 1u) ? (0xEDB88320u ^ (c >> 1)) : (c >> 1);
    }
    g_crc32_table[i] = c;
  }
  g_crc32_ready = 1;
}

uint32_t at_abi_version(void) {
  return AT_ABI_VERSION;
}

const char *at_build_info(void) {
  return "at-native 1.0.0 (C + C++20, ABI 1)";
}

void at_string_free(char *value) {
  free(value);
}

void at_buffer_free(void *buffer) {
  free(buffer);
}

uint32_t at_crc32(const uint8_t *data, size_t length) {
  crc32_init();
  uint32_t crc = 0xFFFFFFFFu;
  if (data != NULL) {
    for (size_t i = 0; i < length; ++i) {
      crc = g_crc32_table[(crc ^ data[i]) & 0xFFu] ^ (crc >> 8);
    }
  }
  return crc ^ 0xFFFFFFFFu;
}

static const char kBase64Alphabet[] =
    "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/";

AtStatus at_base64_encode(const uint8_t *data, size_t length, char **out) {
  if (out == NULL || (data == NULL && length > 0)) {
    return AT_ERR_INVALID_ARGUMENT;
  }
  *out = NULL;
  if (length > (SIZE_MAX - 1) / 4 * 3) {
    return AT_ERR_OUT_OF_MEMORY;
  }
  size_t encoded_length = ((length + 2) / 3) * 4;
  char *buffer = (char *)malloc(encoded_length + 1);
  if (buffer == NULL) {
    return AT_ERR_OUT_OF_MEMORY;
  }
  size_t in = 0;
  size_t pos = 0;
  while (in + 3 <= length) {
    uint32_t v = ((uint32_t)data[in] << 16) | ((uint32_t)data[in + 1] << 8) | data[in + 2];
    buffer[pos++] = kBase64Alphabet[(v >> 18) & 0x3F];
    buffer[pos++] = kBase64Alphabet[(v >> 12) & 0x3F];
    buffer[pos++] = kBase64Alphabet[(v >> 6) & 0x3F];
    buffer[pos++] = kBase64Alphabet[v & 0x3F];
    in += 3;
  }
  size_t remaining = length - in;
  if (remaining == 1) {
    uint32_t v = (uint32_t)data[in] << 16;
    buffer[pos++] = kBase64Alphabet[(v >> 18) & 0x3F];
    buffer[pos++] = kBase64Alphabet[(v >> 12) & 0x3F];
    buffer[pos++] = '=';
    buffer[pos++] = '=';
  } else if (remaining == 2) {
    uint32_t v = ((uint32_t)data[in] << 16) | ((uint32_t)data[in + 1] << 8);
    buffer[pos++] = kBase64Alphabet[(v >> 18) & 0x3F];
    buffer[pos++] = kBase64Alphabet[(v >> 12) & 0x3F];
    buffer[pos++] = kBase64Alphabet[(v >> 6) & 0x3F];
    buffer[pos++] = '=';
  }
  buffer[pos] = '\0';
  *out = buffer;
  return AT_OK;
}

static int base64_value(unsigned char c) {
  if (c >= 'A' && c <= 'Z') return c - 'A';
  if (c >= 'a' && c <= 'z') return c - 'a' + 26;
  if (c >= '0' && c <= '9') return c - '0' + 52;
  if (c == '+') return 62;
  if (c == '/') return 63;
  return -1;
}

AtStatus at_base64_decode(const char *input, size_t length, uint8_t **out_data, size_t *out_length) {
  if (input == NULL || out_data == NULL || out_length == NULL) {
    return AT_ERR_INVALID_ARGUMENT;
  }
  *out_data = NULL;
  *out_length = 0;
  if (length % 4 != 0) {
    return AT_ERR_INVALID_ARGUMENT;
  }
  size_t capacity = (length / 4) * 3;
  uint8_t *buffer = (uint8_t *)malloc(capacity > 0 ? capacity : 1);
  if (buffer == NULL) {
    return AT_ERR_OUT_OF_MEMORY;
  }
  size_t written = 0;
  for (size_t i = 0; i < length; i += 4) {
    int a = base64_value((unsigned char)input[i]);
    int b = base64_value((unsigned char)input[i + 1]);
    int c = input[i + 2] == '=' ? -2 : base64_value((unsigned char)input[i + 2]);
    int d = input[i + 3] == '=' ? -2 : base64_value((unsigned char)input[i + 3]);
    if (a < 0 || b < 0 || c == -1 || d == -1) {
      free(buffer);
      return AT_ERR_INVALID_ARGUMENT;
    }
    int is_last = (i + 4 == length);
    if (c == -2 && d != -2) {
      free(buffer);
      return AT_ERR_INVALID_ARGUMENT;
    }
    if ((c == -2 || d == -2) && !is_last) {
      free(buffer);
      return AT_ERR_INVALID_ARGUMENT;
    }
    uint32_t v = ((uint32_t)a << 18) | ((uint32_t)b << 12);
    buffer[written++] = (uint8_t)((v >> 16) & 0xFF);
    if (c >= 0) {
      v |= (uint32_t)c << 6;
      buffer[written++] = (uint8_t)((v >> 8) & 0xFF);
      if (d >= 0) {
        v |= (uint32_t)d;
        buffer[written++] = (uint8_t)(v & 0xFF);
      }
    }
  }
  *out_data = buffer;
  *out_length = written;
  return AT_OK;
}

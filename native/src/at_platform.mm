// Objective-C++ integration layer: bridges UIKit/Foundation with the C ABI.
#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#import <sys/sysctl.h>

#include "at_native.h"

#include <cstdio>
#include <cstring>
#include <string>

namespace {

void copy_string(char* destination, size_t capacity, NSString* value) {
  if (destination == nullptr || capacity == 0) return;
  const char* utf8 = value != nil ? value.UTF8String : nullptr;
  if (utf8 == nullptr) {
    destination[0] = '\0';
    return;
  }
  std::snprintf(destination, capacity, "%s", utf8);
}

std::string current_machine(void) {
  char buffer[128] = {0};
  size_t size = sizeof(buffer);
  if (sysctlbyname("hw.machine", buffer, &size, nullptr, 0) != 0 || buffer[0] == '\0') {
    return "unknown";
  }
  return std::string(buffer);
}

}  // namespace

extern "C" {

AtStatus at_platform_get_info(AtPlatformInfo* out) {
  if (out == nullptr) return AT_ERR_INVALID_ARGUMENT;
  std::memset(out, 0, sizeof(*out));

  __block NSString* systemName = nil;
  __block NSString* systemVersion = nil;
  __block NSString* localeIdentifier = nil;
  __block NSString* bundleIdentifier = nil;
  __block NSString* documentsDirectory = nil;
  std::string machine = current_machine();
  out->physical_memory_mb = static_cast<uint32_t>(NSProcessInfo.processInfo.physicalMemory / (1024ull * 1024ull));
  out->processor_count = static_cast<uint32_t>(NSProcessInfo.processInfo.processorCount);

  void (^collect)(void) = ^{
    UIDevice* device = UIDevice.currentDevice;
    systemName = device.systemName;
    systemVersion = device.systemVersion;
    localeIdentifier = NSLocale.currentLocale.localeIdentifier;
    bundleIdentifier = NSBundle.mainBundle.bundleIdentifier;
    NSArray<NSString*>* paths = NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES);
    documentsDirectory = paths.firstObject;
  };

  if (NSThread.isMainThread) {
    collect();
  } else {
    dispatch_sync(dispatch_get_main_queue(), collect);
  }

  copy_string(out->device_model, sizeof(out->device_model),
              [NSString stringWithUTF8String:machine.c_str()]);
  copy_string(out->system_name, sizeof(out->system_name), systemName);
  copy_string(out->system_version, sizeof(out->system_version), systemVersion);
  copy_string(out->locale, sizeof(out->locale), localeIdentifier);
  copy_string(out->bundle_identifier, sizeof(out->bundle_identifier), bundleIdentifier);
  copy_string(out->documents_directory, sizeof(out->documents_directory), documentsDirectory);
  return AT_OK;
}

AtStatus at_platform_clipboard_get(char** out) {
  if (out == nullptr) return AT_ERR_INVALID_ARGUMENT;
  *out = nullptr;
  __block NSString* value = nil;
  void (^collect)(void) = ^{
    value = UIPasteboard.generalPasteboard.string;
  };
  if (NSThread.isMainThread) {
    collect();
  } else {
    dispatch_sync(dispatch_get_main_queue(), collect);
  }
  const char* utf8 = value != nil ? value.UTF8String : "";
  if (utf8 == nullptr) utf8 = "";
  size_t length = std::strlen(utf8);
  char* buffer = static_cast<char*>(std::malloc(length + 1));
  if (buffer == nullptr) return AT_ERR_OUT_OF_MEMORY;
  std::memcpy(buffer, utf8, length + 1);
  *out = buffer;
  return AT_OK;
}

AtStatus at_platform_clipboard_set(const char* input, size_t length) {
  if (input == nullptr && length > 0) return AT_ERR_INVALID_ARGUMENT;
  NSString* value = [[NSString alloc] initWithBytes:input ?: "" length:length encoding:NSUTF8StringEncoding];
  if (value == nil) return AT_ERR_INVALID_UTF8;
  void (^apply)(void) = ^{
    UIPasteboard.generalPasteboard.string = value;
  };
  if (NSThread.isMainThread) {
    apply();
  } else {
    dispatch_sync(dispatch_get_main_queue(), apply);
  }
  return AT_OK;
}

}  // extern "C"

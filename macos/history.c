#include <moonbit.h>
#include <CoreFoundation/CoreFoundation.h>
#include <string.h>

#define RL_DOMAIN CFSTR("z23cc.RequestLab")
#define RL_HISTORY_KEY CFSTR("RecentRequestsV1")

MOONBIT_FFI_EXPORT moonbit_bytes_t rl_history_read(void) {
  CFPropertyListRef data = CFPreferencesCopyAppValue(RL_HISTORY_KEY, RL_DOMAIN);
  CFIndex size = data && CFGetTypeID(data) == CFDataGetTypeID() ? CFDataGetLength(data) : 0;
  if (size > 256 * 1024) size = 0;
  moonbit_bytes_t result = moonbit_make_bytes_raw((int32_t)size);
  if (size) memcpy(result, CFDataGetBytePtr(data), size);
  if (data) CFRelease(data);
  return result;
}

MOONBIT_FFI_EXPORT void rl_history_write(moonbit_bytes_t bytes) {
  CFIndex size = Moonbit_array_length(bytes);
  CFDataRef data = size ? CFDataCreate(NULL, bytes, size) : NULL;
  if (size && !data) return;
  CFPreferencesSetAppValue(RL_HISTORY_KEY, data, RL_DOMAIN);
  if (data) CFRelease(data);
}

MOONBIT_FFI_EXPORT void rl_history_flush(void) {
  CFPreferencesAppSynchronize(RL_DOMAIN);
}

#define RL_APPEARANCE_KEY CFSTR("AppearanceV1")

MOONBIT_FFI_EXPORT int32_t rl_appearance_read(void) {
  Boolean valid;
  CFIndex bits = CFPreferencesGetAppIntegerValue(RL_APPEARANCE_KEY, RL_DOMAIN, &valid);
  return valid && bits >= 0 && bits <= 3 ? (int32_t)bits : 0;
}

MOONBIT_FFI_EXPORT void rl_appearance_write(int32_t bits) {
  CFNumberRef value = CFNumberCreate(NULL, kCFNumberSInt32Type, &bits);
  if (!value) return;
  CFPreferencesSetAppValue(RL_APPEARANCE_KEY, value, RL_DOMAIN);
  CFRelease(value);
}

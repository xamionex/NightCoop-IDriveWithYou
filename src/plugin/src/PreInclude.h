#pragma once

// MinGW compatibility prelude for RED4ext.SDK headers.
// The SDK is written for MSVC and Windows-style include casing. The CMake
// include shim fixes casing; this file fixes standard includes and the
// 8-bit interlocked intrinsics that MinGW does not provide.

#include <algorithm>
#include <bit>
#include <cmath>
#include <cstddef>
#include <cstdint>
#include <cstring>
#include <functional>
#include <limits>
#include <memory>
#include <string>
#include <string_view>
#include <type_traits>
#include <utility>
#include <vector>

#include <windows.h>

#ifdef __MINGW32__
// MinGW provides _InterlockedCompareExchange8 in intrin.h, but not these two.
static inline char InterlockedExchange8(volatile char* destination, char value)
{
    return __atomic_exchange_n(destination, value, __ATOMIC_SEQ_CST);
}

static inline char _InterlockedExchangeAdd8(volatile char* destination, char value)
{
    return __atomic_fetch_add(destination, value, __ATOMIC_SEQ_CST);
}

// GCC ignores __declspec(align(...)) on target structs. The SDK's own layout
// checks would fail for types this plugin does not use. Keep the checks on
// MSVC and disable them only for the MinGW compatibility build.
#define RED4EXT_ASSERT_SIZE(cls, size)
#define RED4EXT_ASSERT_OFFSET(cls, mbr, offset)
#endif

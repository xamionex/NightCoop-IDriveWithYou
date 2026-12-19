#pragma once

#include "Plugin.h"

#include <atomic>
#include <cstdarg>
#include <cstdio>

namespace idwy::log
{
    inline std::atomic<bool> g_debugEnabled{false};

    inline void SetDebugEnabled(bool enabled)
    {
        g_debugEnabled.store(enabled, std::memory_order_relaxed);
    }

    inline bool DebugEnabled()
    {
        return g_debugEnabled.load(std::memory_order_relaxed);
    }

    namespace detail
    {
        using LogFn = void (*)(RED4ext::v1::PluginHandle, const char*);

        inline void Dispatch(LogFn fn, const char* message)
        {
            auto& ctx = Ctx();
            if (fn && ctx.sdk)
            {
                fn(ctx.handle, message);
            }
        }

        inline void DispatchF(LogFn fn, const char* format, va_list args)
        {
            if (!fn)
            {
                return;
            }

            char buffer[1024];
            vsnprintf(buffer, sizeof(buffer), format, args);
            Dispatch(fn, buffer);
        }
    }

    inline void Info(const char* message)
    {
        if (!DebugEnabled())
        {
            return;
        }

        auto& ctx = Ctx();
        if (ctx.sdk && ctx.sdk->logger)
        {
            detail::Dispatch(ctx.sdk->logger->Info, message);
        }
    }

    inline void Warn(const char* message)
    {
        if (!DebugEnabled())
        {
            return;
        }

        auto& ctx = Ctx();
        if (ctx.sdk && ctx.sdk->logger)
        {
            detail::Dispatch(ctx.sdk->logger->Warn, message);
        }
    }

    inline void Error(const char* message)
    {
        if (!DebugEnabled())
        {
            return;
        }

        auto& ctx = Ctx();
        if (ctx.sdk && ctx.sdk->logger)
        {
            detail::Dispatch(ctx.sdk->logger->Error, message);
        }
    }

    inline void Debug(const char* message)
    {
        if (!DebugEnabled())
        {
            return;
        }

        auto& ctx = Ctx();
        if (ctx.sdk && ctx.sdk->logger)
        {
            detail::Dispatch(ctx.sdk->logger->Info, message);
        }
    }

    inline void InfoF(const char* format, ...)
    {
        if (!DebugEnabled())
        {
            return;
        }

        auto& ctx = Ctx();
        if (!ctx.sdk || !ctx.sdk->logger)
        {
            return;
        }

        va_list args;
        va_start(args, format);
        detail::DispatchF(ctx.sdk->logger->Info, format, args);
        va_end(args);
    }

    inline void WarnF(const char* format, ...)
    {
        if (!DebugEnabled())
        {
            return;
        }

        auto& ctx = Ctx();
        if (!ctx.sdk || !ctx.sdk->logger)
        {
            return;
        }

        va_list args;
        va_start(args, format);
        detail::DispatchF(ctx.sdk->logger->Warn, format, args);
        va_end(args);
    }

    inline void ErrorF(const char* format, ...)
    {
        if (!DebugEnabled())
        {
            return;
        }

        auto& ctx = Ctx();
        if (!ctx.sdk || !ctx.sdk->logger)
        {
            return;
        }

        va_list args;
        va_start(args, format);
        detail::DispatchF(ctx.sdk->logger->Error, format, args);
        va_end(args);
    }

    inline void DebugF(const char* format, ...)
    {
        if (!DebugEnabled())
        {
            return;
        }

        auto& ctx = Ctx();
        if (!ctx.sdk || !ctx.sdk->logger)
        {
            return;
        }

        va_list args;
        va_start(args, format);
        detail::DispatchF(ctx.sdk->logger->Info, format, args);
        va_end(args);
    }
}

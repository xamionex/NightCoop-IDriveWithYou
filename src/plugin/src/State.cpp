#include "PreInclude.h"

#include "State.h"

#include <algorithm>
#include <atomic>
#include <chrono>
#include <cstdio>

namespace idwy::state
{
    namespace
    {
        std::atomic<void*> g_localVehicle{nullptr};

        std::atomic<float> g_rawThrottle{0.0f};
        std::atomic<float> g_rawBrake{0.0f};
        std::atomic<float> g_rawSteer{0.0f};

        std::atomic<uint64_t> g_lastRawMs{0};
        std::atomic<uint64_t> g_hookCount{0};
        std::atomic<uint64_t> g_applyCount{0};

        std::atomic<float> g_remoteThrottle{0.0f};
        std::atomic<float> g_remoteBrake{0.0f};
        std::atomic<float> g_remoteSteer{0.0f};
        std::atomic<bool> g_remoteActive{false};

        uint64_t NowMs()
        {
            using namespace std::chrono;
            return duration_cast<milliseconds>(steady_clock::now().time_since_epoch()).count();
        }

        float Clamp(float value, float low, float high)
        {
            return std::max(low, std::min(high, value));
        }
    }

    void SetLocalVehicle(void* vehicle)
    {
        g_localVehicle.store(vehicle, std::memory_order_release);
    }

    void* LocalVehicle()
    {
        return g_localVehicle.load(std::memory_order_acquire);
    }

    void OnRawInput(float throttle, float brake, float steer)
    {
        g_rawThrottle.store(Clamp(throttle, 0.0f, 1.0f), std::memory_order_relaxed);
        g_rawBrake.store(Clamp(brake, 0.0f, 1.0f), std::memory_order_relaxed);
        g_rawSteer.store(Clamp(steer, -1.0f, 1.0f), std::memory_order_relaxed);
        g_lastRawMs.store(NowMs(), std::memory_order_release);
        g_hookCount.fetch_add(1, std::memory_order_relaxed);
    }

    void OnAppliedInput()
    {
        g_applyCount.fetch_add(1, std::memory_order_relaxed);
    }

    Input RawInput()
    {
        Input input;
        input.throttle = g_rawThrottle.load(std::memory_order_relaxed);
        input.brake = g_rawBrake.load(std::memory_order_relaxed);
        input.steer = g_rawSteer.load(std::memory_order_relaxed);
        return input;
    }

    bool RawValid()
    {
        const uint64_t last = g_lastRawMs.load(std::memory_order_acquire);
        if (last == 0)
        {
            return false;
        }

        return NowMs() - last <= 500;
    }

    int64_t InputAgeMs()
    {
        const uint64_t last = g_lastRawMs.load(std::memory_order_acquire);
        if (last == 0)
        {
            return -1;
        }

        return static_cast<int64_t>(NowMs() - last);
    }

    void SetRemoteInput(const Input& input, bool active)
    {
        g_remoteThrottle.store(Clamp(input.throttle, 0.0f, 1.0f), std::memory_order_relaxed);
        g_remoteBrake.store(Clamp(input.brake, 0.0f, 1.0f), std::memory_order_relaxed);
        g_remoteSteer.store(Clamp(input.steer, -1.0f, 1.0f), std::memory_order_relaxed);
        g_remoteActive.store(active, std::memory_order_release);
    }

    bool RemoteActive()
    {
        return g_remoteActive.load(std::memory_order_acquire);
    }

    Input RemoteInput()
    {
        Input input;
        input.throttle = g_remoteThrottle.load(std::memory_order_relaxed);
        input.brake = g_remoteBrake.load(std::memory_order_relaxed);
        input.steer = g_remoteSteer.load(std::memory_order_relaxed);
        return input;
    }

    uint64_t HookCount()
    {
        return g_hookCount.load(std::memory_order_relaxed);
    }

    uint64_t ApplyCount()
    {
        return g_applyCount.load(std::memory_order_relaxed);
    }

    std::string Status()
    {
        const Input raw = RawInput();
        const Input remote = RemoteInput();

        char buffer[640];
        snprintf(buffer, sizeof(buffer),
                 "vehicle=%p hook=%llu apply=%llu ageMs=%lld raw=%.3f/%.3f/%.3f remote=%s %.3f/%.3f/%.3f",
                 LocalVehicle(),
                 static_cast<unsigned long long>(HookCount()),
                 static_cast<unsigned long long>(ApplyCount()),
                 static_cast<long long>(InputAgeMs()),
                 raw.throttle, raw.brake, raw.steer,
                 RemoteActive() ? "on" : "off",
                 remote.throttle, remote.brake, remote.steer);
        return std::string(buffer);
    }
}

#include "PreInclude.h"

#include "InputHook.h"

#include "Log.h"
#include "State.h"

#include <RED4ext/Relocation.hpp>
#include <RED4ext/Scripting/Natives/vehicleBaseObject.hpp>

#include <atomic>
#include <cstddef>
#include <cstdint>

namespace idwy::input_hook
{
    namespace
    {
        // vehicle::BaseObject::UpdateVehicleCameraInput(self).
        // RED4ext resolves this hash through its address database.
        constexpr uint32_t kUpdateVehicleCameraInputHash = 501486464u;

        // Game 2.5 offsets inside vehicle::BaseObject.
        // These are the processed driving inputs written by the game just before
        // the vehicle consumes them. They are not RTTI properties on 2.5.
        constexpr std::ptrdiff_t kThrottleOffset = 0x264;
        constexpr std::ptrdiff_t kBrakeOffset = 0x268;
        constexpr std::ptrdiff_t kForwardOffset = 0x270;
        constexpr std::ptrdiff_t kSteerOffset = 0x278;

        using UpdateVehicleCameraInputFn = void (*)(RED4ext::vehicle::BaseObject* vehicle);

        UpdateVehicleCameraInputFn g_original = nullptr;
        void* g_target = nullptr;
        std::atomic<bool> g_attached{false};
        std::atomic<uint64_t> g_fireCount{0};
        std::atomic<uint64_t> g_injectCount{0};
        std::atomic<bool> g_firstFireLogged{false};
        std::atomic<bool> g_firstInjectLogged{false};

        inline float* FloatAt(void* base, std::ptrdiff_t offset)
        {
            return reinterpret_cast<float*>(static_cast<char*>(base) + offset);
        }

        inline float Clamp(float value, float low, float high)
        {
            return value < low ? low : (value > high ? high : value);
        }

        void DetourUpdateVehicleCameraInput(RED4ext::vehicle::BaseObject* vehicle)
        {
            if (g_original)
            {
                g_original(vehicle);
            }

            if (!vehicle)
            {
                return;
            }

            void* local = state::LocalVehicle();
            if (!local || static_cast<void*>(vehicle) != local)
            {
                return;
            }

            const uint64_t fire = g_fireCount.fetch_add(1, std::memory_order_relaxed) + 1;
            if (fire == 1 && !g_firstFireLogged.exchange(true, std::memory_order_acq_rel))
            {
                log::InfoF("[idwy:hook] UpdateVehicleCameraInput fired for the local vehicle %p", static_cast<void*>(vehicle));
            }

            float* throttle = FloatAt(vehicle, kThrottleOffset);
            float* brake = FloatAt(vehicle, kBrakeOffset);
            float* forward = FloatAt(vehicle, kForwardOffset);
            float* steer = FloatAt(vehicle, kSteerOffset);

            state::OnRawInput(*throttle, *brake, *steer);

            if (!state::RemoteActive())
            {
                return;
            }

            const state::Input remote = state::RemoteInput();
            const float remoteThrottle = Clamp(remote.throttle, 0.0f, 1.0f);
            const float remoteBrake = Clamp(remote.brake, 0.0f, 1.0f);
            const float remoteSteer = Clamp(remote.steer, -1.0f, 1.0f);

            *throttle = remoteThrottle;
            *brake = remoteBrake;
            *forward = Clamp(remoteThrottle - remoteBrake, -1.0f, 1.0f);
            *steer = remoteSteer;

            state::OnAppliedInput();

            const uint64_t inject = g_injectCount.fetch_add(1, std::memory_order_relaxed) + 1;
            if (inject == 1 && !g_firstInjectLogged.exchange(true, std::memory_order_acq_rel))
            {
                log::InfoF("[idwy:hook] first remote input applied: throttle=%.3f brake=%.3f steer=%.3f",
                           remoteThrottle, remoteBrake, remoteSteer);
            }
        }
    }

    bool Attach(RED4ext::v1::PluginHandle handle, const RED4ext::v1::Sdk* sdk)
    {
        if (!sdk || !sdk->hooking || !sdk->hooking->Attach)
        {
            log::Error("[idwy:hook] RED4ext hooking API is unavailable");
            return false;
        }

        g_target = reinterpret_cast<void*>(RED4ext::UniversalRelocBase::Resolve(kUpdateVehicleCameraInputHash));
        log::InfoF("[idwy:hook] UpdateVehicleCameraInput hash=%u address=%p",
                   kUpdateVehicleCameraInputHash, g_target);

        if (!sdk->hooking->Attach(handle,
                                  g_target,
                                  reinterpret_cast<void*>(&DetourUpdateVehicleCameraInput),
                                  reinterpret_cast<void**>(&g_original)))
        {
            log::Error("[idwy:hook] Attach failed for UpdateVehicleCameraInput");
            g_target = nullptr;
            return false;
        }

        g_attached.store(true, std::memory_order_release);
        log::Info("[idwy:hook] detour installed for the local vehicle input");
        return true;
    }

    void Detach(RED4ext::v1::PluginHandle handle, const RED4ext::v1::Sdk* sdk)
    {
        if (!g_attached.exchange(false, std::memory_order_acq_rel))
        {
            return;
        }

        if (sdk && sdk->hooking && sdk->hooking->Detach && g_target)
        {
            sdk->hooking->Detach(handle, g_target);
            log::Info("[idwy:hook] detour detached");
        }

        g_target = nullptr;
        g_original = nullptr;
    }

    bool IsAttached()
    {
        return g_attached.load(std::memory_order_acquire);
    }
}

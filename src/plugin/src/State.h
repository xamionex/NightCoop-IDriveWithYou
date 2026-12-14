#pragma once

#include <cstdint>
#include <string>

namespace idwy::state
{
    struct Input
    {
        float throttle = 0.0f;
        float brake = 0.0f;
        float steer = 0.0f;
    };

    void SetLocalVehicle(void* vehicle);
    void* LocalVehicle();

    void OnRawInput(float throttle, float brake, float steer);
    void OnAppliedInput();

    Input RawInput();
    bool RawValid();
    int64_t InputAgeMs();

    void SetRemoteInput(const Input& input, bool active);
    bool RemoteActive();
    Input RemoteInput();

    uint64_t HookCount();
    uint64_t ApplyCount();

    std::string Status();
}

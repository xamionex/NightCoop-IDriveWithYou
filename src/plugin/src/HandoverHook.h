#pragma once

#include <cstdint>

namespace idwy::handover
{
    // Called from CET with the shared-seat local and active driver peers.
    // A remote active driver arms the NightCoop handover accept and blocks the
    // local mirror from automatically taking the wheel back.
    bool SetSharedDriver(int64_t localPeer, int64_t driverPeer);

    bool Attach();
    void Detach();
    bool IsAttached();

    int32_t AcceptPeer();
    bool BlockRetake();
}

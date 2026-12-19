#include "PreInclude.h"

#include "HandoverHook.h"

#include "Log.h"

#include <atomic>
#include <cstdint>
#include <cstring>
#include <limits>

namespace idwy::handover
{
    namespace
    {
        // NightCoop 0.2.3-beta (stock and EEX-patched) vehicle handover paths.
        // The refusal branch is reached when a peer takes the wheel of our own
        // car while our player sits at the wheel. The mirror take branch lets
        // a lower peer retake a mirror after the handover pause.
        constexpr uintptr_t kHandoverRefusalRva = 0x6ddc6e;
        constexpr uintptr_t kHandoverAllowRva = 0x6ddcb7;
        constexpr uintptr_t kHandoverContinueRva = 0x6ddc78;
        constexpr uintptr_t kMirrorTakeRva = 0x6a4f80;
        constexpr uintptr_t kMirrorContinueRva = 0x6a4f85;

        // mov rdx, r14; lea rcx, [rbp + 0x3e0] (the overwritten refusal prologue).
        constexpr uint8_t kRefusalOriginal[10] = {0x49, 0x8b, 0xd6, 0x48, 0x8d, 0x8d, 0xe0, 0x03, 0x00, 0x00};
        // push rbp; push rbx; push rsi; push rdi.
        constexpr uint8_t kMirrorOriginal[5] = {0x40, 0x55, 0x53, 0x56, 0x57};

        constexpr size_t kCaveSize = 0x1000;
        constexpr uintptr_t kStub2Offset = 0x100;

        alignas(8) std::atomic<int32_t> g_acceptPeer{-1};
        alignas(8) std::atomic<bool> g_blockRetake{false};

        bool g_attached = false;
        bool g_failed = false;
        uintptr_t g_base = 0;
        uintptr_t g_cave = 0;
        uint8_t g_savedRefusal[sizeof(kRefusalOriginal)]{};
        uint8_t g_savedMirror[5]{};

        void WriteAt(uint8_t*& cursor, const void* data, size_t size)
        {
            std::memcpy(cursor, data, size);
            cursor += size;
        }

        void WriteByte(uint8_t*& cursor, uint8_t value)
        {
            *cursor++ = value;
        }

        void WriteMovRax(uint8_t*& cursor, uint64_t value)
        {
            WriteByte(cursor, 0x48);
            WriteByte(cursor, 0xb8);
            WriteAt(cursor, &value, sizeof(value));
        }

        void WriteJmpRax(uint8_t*& cursor)
        {
            WriteByte(cursor, 0xff);
            WriteByte(cursor, 0xe0);
        }

        HMODULE NightCoopModule()
        {
            return GetModuleHandleW(L"NightCoop.dll");
        }

        size_t ModuleSize(HMODULE module)
        {
            auto* base = reinterpret_cast<uint8_t*>(module);
            auto* dos = reinterpret_cast<IMAGE_DOS_HEADER*>(base);
            if (dos->e_magic != IMAGE_DOS_SIGNATURE)
            {
                return 0;
            }
            auto* nt = reinterpret_cast<IMAGE_NT_HEADERS*>(base + dos->e_lfanew);
            if (nt->Signature != IMAGE_NT_SIGNATURE)
            {
                return 0;
            }
            return nt->OptionalHeader.SizeOfImage;
        }

        uintptr_t FindCave(uintptr_t anchor, size_t size)
        {
            SYSTEM_INFO info{};
            GetSystemInfo(&info);
            const uintptr_t granularity = info.dwAllocationGranularity ? info.dwAllocationGranularity : 0x10000;
            const uintptr_t limit = 0x60000000ULL;

            for (uintptr_t delta = granularity; delta < limit; delta += granularity)
            {
                const uintptr_t candidates[2] = {anchor + delta, anchor - delta};
                for (uintptr_t candidate : candidates)
                {
                    if (candidate < granularity)
                    {
                        continue;
                    }
                    const uintptr_t aligned = candidate & ~(granularity - 1);
                    void* memory = VirtualAlloc(reinterpret_cast<void*>(aligned),
                                                size,
                                                MEM_RESERVE | MEM_COMMIT,
                                                PAGE_EXECUTE_READWRITE);
                    if (!memory)
                    {
                        continue;
                    }
                    const auto address = reinterpret_cast<uintptr_t>(memory);
                    const int64_t distance = static_cast<int64_t>(address) - static_cast<int64_t>(anchor);
                    if (distance > std::numeric_limits<int32_t>::min() &&
                        distance < std::numeric_limits<int32_t>::max())
                    {
                        return address;
                    }
                    VirtualFree(memory, 0, MEM_RELEASE);
                }
            }
            return 0;
        }

        bool WriteCodeBytes(uintptr_t address, const uint8_t* bytes, size_t size)
        {
            DWORD oldProtect = 0;
            if (!VirtualProtect(reinterpret_cast<void*>(address), size, PAGE_EXECUTE_READWRITE, &oldProtect))
            {
                return false;
            }
            std::memcpy(reinterpret_cast<void*>(address), bytes, size);
            FlushInstructionCache(GetCurrentProcess(), reinterpret_cast<void*>(address), size);
            DWORD ignored = 0;
            VirtualProtect(reinterpret_cast<void*>(address), size, oldProtect, &ignored);
            return true;
        }
    }

    bool SetSharedDriver(int64_t localPeer, int64_t driverPeer)
    {
        Attach();

        const bool remote = localPeer >= 0 && driverPeer >= 0 && driverPeer != localPeer;
        const int32_t nextAccept = remote ? static_cast<int32_t>(driverPeer) : -1;
        const bool nextBlock = remote;

        const int32_t previousAccept = g_acceptPeer.exchange(nextAccept, std::memory_order_release);
        const bool previousBlock = g_blockRetake.exchange(nextBlock, std::memory_order_release);

        if (nextAccept != previousAccept || nextBlock != previousBlock)
        {
            if (g_attached)
            {
                log::InfoF("[idwy:hook] shared driver local=%lld driver=%lld accept_peer=%d block_retake=%d",
                           static_cast<long long>(localPeer),
                           static_cast<long long>(driverPeer),
                           nextAccept,
                           nextBlock ? 1 : 0);
            }
            else
            {
                log::WarnF("[idwy:hook] shared driver local=%lld driver=%lld stored without NightCoop hooks",
                           static_cast<long long>(localPeer),
                           static_cast<long long>(driverPeer));
            }
        }

        return g_attached;
    }

    bool Attach()
    {
        if (g_attached)
        {
            return true;
        }
        if (g_failed)
        {
            return false;
        }

        HMODULE module = NightCoopModule();
        if (!module)
        {
            return false;
        }

        g_base = reinterpret_cast<uintptr_t>(module);
        const auto* refusalSite = reinterpret_cast<const uint8_t*>(g_base + kHandoverRefusalRva);
        const auto* mirrorSite = reinterpret_cast<const uint8_t*>(g_base + kMirrorTakeRva);

        if (std::memcmp(refusalSite, kRefusalOriginal, sizeof(kRefusalOriginal)) != 0 ||
            std::memcmp(mirrorSite, kMirrorOriginal, sizeof(kMirrorOriginal)) != 0)
        {
            g_failed = true;
            log::ErrorF("[idwy:hook] NightCoop handover sites do not match 0.2.3-beta; handover bridge disabled "
                        "(refusal=%02x %02x %02x %02x, mirror=%02x %02x %02x %02x)",
                        refusalSite[0], refusalSite[1], refusalSite[2], refusalSite[3],
                        mirrorSite[0], mirrorSite[1], mirrorSite[2], mirrorSite[3]);
            return false;
        }

        const size_t imageSize = ModuleSize(module);
        uintptr_t cave = 0;
        if (imageSize > 0)
        {
            const uintptr_t afterImage = g_base + imageSize + 0x10000;
            cave = FindCave(afterImage, kCaveSize);
        }
        if (!cave)
        {
            cave = FindCave(g_base + kHandoverRefusalRva, kCaveSize);
        }
        if (!cave)
        {
            g_failed = true;
            log::Error("[idwy:hook] no executable cave near NightCoop for the handover bridge");
            return false;
        }

        const uintptr_t stub1 = cave;
        const uintptr_t stub2 = cave + kStub2Offset;
        auto* code = reinterpret_cast<uint8_t*>(cave);

        // Stub 1 at the VehicleHandover refusal branch:
        //   if (accept_peer == sender_peer) goto allow;
        //   else execute the overwritten refusal prologue and continue.
        uint8_t* p1 = code;
        WriteMovRax(p1, reinterpret_cast<uint64_t>(&g_acceptPeer));
        WriteByte(p1, 0x44); // cmp dword ptr [rax], r15d (the sending peer)
        WriteByte(p1, 0x39);
        WriteByte(p1, 0x38);
        WriteByte(p1, 0x0f); // je allow (patched below)
        WriteByte(p1, 0x84);
        const size_t jeDisplacementOffset = static_cast<size_t>(p1 - code);
        WriteByte(p1, 0); WriteByte(p1, 0); WriteByte(p1, 0); WriteByte(p1, 0);
        WriteAt(p1, kRefusalOriginal, sizeof(kRefusalOriginal));
        WriteMovRax(p1, static_cast<uint64_t>(g_base + kHandoverContinueRva));
        WriteJmpRax(p1);
        const size_t allowOffset = static_cast<size_t>(p1 - code);
        WriteMovRax(p1, static_cast<uint64_t>(g_base + kHandoverAllowRva));
        WriteJmpRax(p1);
        const int32_t jeRel = static_cast<int32_t>(allowOffset) - static_cast<int32_t>(jeDisplacementOffset + 4);
        std::memcpy(code + jeDisplacementOffset, &jeRel, sizeof(jeRel));

        // Stub 2 at the mirror take-wheel entry:
        //   if (block_retake) return;
        //   else execute the overwritten prologue and continue.
        uint8_t* p2 = code + kStub2Offset;
        WriteMovRax(p2, reinterpret_cast<uint64_t>(&g_blockRetake));
        WriteByte(p2, 0x80); // cmp byte ptr [rax], 0
        WriteByte(p2, 0x38);
        WriteByte(p2, 0x00);
        WriteByte(p2, 0x74); // je orig (+1 skips ret)
        WriteByte(p2, 0x01);
        WriteByte(p2, 0xc3); // ret
        WriteAt(p2, kMirrorOriginal, sizeof(kMirrorOriginal));
        WriteMovRax(p2, static_cast<uint64_t>(g_base + kMirrorContinueRva));
        WriteJmpRax(p2);

        std::memcpy(g_savedRefusal, refusalSite, sizeof(g_savedRefusal));
        std::memcpy(g_savedMirror, mirrorSite, sizeof(g_savedMirror));

        uint8_t refusalPatch[sizeof(kRefusalOriginal)]{0xe9, 0, 0, 0, 0, 0x90, 0x90, 0x90, 0x90, 0x90};
        const uintptr_t refusalAddress = g_base + kHandoverRefusalRva;
        const int64_t refusalDelta = static_cast<int64_t>(stub1) - static_cast<int64_t>(refusalAddress + 5);
        if (refusalDelta < std::numeric_limits<int32_t>::min() || refusalDelta > std::numeric_limits<int32_t>::max())
        {
            g_failed = true;
            VirtualFree(reinterpret_cast<void*>(cave), 0, MEM_RELEASE);
            log::Error("[idwy:hook] handover refusal stub is out of rel32 range");
            return false;
        }
        const int32_t refusalRel = static_cast<int32_t>(refusalDelta);
        std::memcpy(refusalPatch + 1, &refusalRel, sizeof(refusalRel));

        uint8_t mirrorPatch[5]{0xe9, 0, 0, 0, 0};
        const uintptr_t mirrorAddress = g_base + kMirrorTakeRva;
        const int64_t mirrorDelta = static_cast<int64_t>(stub2) - static_cast<int64_t>(mirrorAddress + 5);
        if (mirrorDelta < std::numeric_limits<int32_t>::min() || mirrorDelta > std::numeric_limits<int32_t>::max())
        {
            g_failed = true;
            VirtualFree(reinterpret_cast<void*>(cave), 0, MEM_RELEASE);
            log::Error("[idwy:hook] mirror take stub is out of rel32 range");
            return false;
        }
        const int32_t mirrorRel = static_cast<int32_t>(mirrorDelta);
        std::memcpy(mirrorPatch + 1, &mirrorRel, sizeof(mirrorRel));

        if (!WriteCodeBytes(refusalAddress, refusalPatch, sizeof(refusalPatch)) ||
            !WriteCodeBytes(mirrorAddress, mirrorPatch, sizeof(mirrorPatch)))
        {
            WriteCodeBytes(refusalAddress, g_savedRefusal, sizeof(g_savedRefusal));
            WriteCodeBytes(mirrorAddress, g_savedMirror, sizeof(g_savedMirror));
            g_failed = true;
            VirtualFree(reinterpret_cast<void*>(cave), 0, MEM_RELEASE);
            log::Error("[idwy:hook] VirtualProtect failed while installing the handover bridge");
            return false;
        }

        g_cave = cave;
        g_attached = true;
        log::InfoF("[idwy:hook] NightCoop handover bridge installed (refusal=%p mirror=%p cave=%p)",
                   reinterpret_cast<void*>(refusalAddress),
                   reinterpret_cast<void*>(mirrorAddress),
                   reinterpret_cast<void*>(cave));
        return true;
    }

    void Detach()
    {
        if (!g_attached)
        {
            return;
        }
        g_attached = false;
        g_acceptPeer.store(-1, std::memory_order_release);
        g_blockRetake.store(false, std::memory_order_release);

        WriteCodeBytes(g_base + kHandoverRefusalRva, g_savedRefusal, sizeof(g_savedRefusal));
        WriteCodeBytes(g_base + kMirrorTakeRva, g_savedMirror, sizeof(g_savedMirror));
        if (g_cave)
        {
            VirtualFree(reinterpret_cast<void*>(g_cave), 0, MEM_RELEASE);
            g_cave = 0;
        }
        log::Info("[idwy:hook] NightCoop handover bridge detached");
    }

    bool IsAttached()
    {
        return g_attached;
    }

    int32_t AcceptPeer()
    {
        return g_acceptPeer.load(std::memory_order_acquire);
    }

    bool BlockRetake()
    {
        return g_blockRetake.load(std::memory_order_acquire);
    }
}

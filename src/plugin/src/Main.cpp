#include "PreInclude.h"

#include "HandoverHook.h"
#include "InputHook.h"
#include "Log.h"
#include "Natives.h"
#include "Plugin.h"
#include "State.h"

#include <RED4ext/RED4ext.hpp>

namespace idwy
{
    Context& Ctx()
    {
        static Context context;
        return context;
    }

    void OnLoad(RED4ext::v1::PluginHandle handle, const RED4ext::v1::Sdk* sdk)
    {
        auto& context = Ctx();
        context.handle = handle;
        context.sdk = sdk;

        log::InfoF("[idwy] loaded v%s", kVersionString);
        log::Info("[idwy] this build targets Cyberpunk 2077 2.51 and NightCoop 0.2.3-beta");

        natives::Register();
        input_hook::Attach(handle, sdk);
        handover::Attach();

        log::InfoF("[idwy] ready: hook=%s handover=%s",
                   input_hook::IsAttached() ? "installed" : "not-installed",
                   handover::IsAttached() ? "installed" : "not-installed");
    }

    void OnUnload()
    {
        log::Info("[idwy] unloading");

        auto& context = Ctx();
        handover::Detach();
        input_hook::Detach(context.handle, context.sdk);
        state::SetRemoteInput(state::Input{}, false);
        state::SetLocalVehicle(nullptr);

        context.handle = {};
        context.sdk = nullptr;
    }
}

RED4EXT_C_EXPORT bool RED4EXT_CALL Main(RED4ext::v1::PluginHandle handle,
                                        RED4ext::v1::EMainReason reason,
                                        const RED4ext::v1::Sdk* sdk)
{
    switch (reason)
    {
    case RED4ext::v1::EMainReason::Load:
        idwy::OnLoad(handle, sdk);
        break;

    case RED4ext::v1::EMainReason::Unload:
        idwy::OnUnload();
        break;
    }

    return true;
}

RED4EXT_C_EXPORT void RED4EXT_CALL Query(RED4ext::v1::PluginInfo* info)
{
    info->name = idwy::kPluginName;
    info->author = idwy::kPluginAuthor;
    info->version = RED4EXT_V1_SEMVER(idwy::kVersionMajor, idwy::kVersionMinor, idwy::kVersionPatch);
    info->runtime = RED4EXT_V1_RUNTIME_VERSION_2_50;
    info->sdk = RED4EXT_V1_SDK_VERSION_CURRENT;
}

RED4EXT_C_EXPORT uint32_t RED4EXT_CALL Supports()
{
    return RED4EXT_API_VERSION_1;
}

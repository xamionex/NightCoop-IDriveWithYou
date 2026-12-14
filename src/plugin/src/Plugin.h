#pragma once

#include <RED4ext/Api/v1/PluginHandle.hpp>
#include <RED4ext/Api/v1/Sdk.hpp>

namespace idwy
{
    inline constexpr const wchar_t* kPluginName = L"NightCoopIDriveWithYou";
    inline constexpr const wchar_t* kPluginAuthor = L"EulaliaWorks";
    inline constexpr int kVersionMajor = 0;
    inline constexpr int kVersionMinor = 3;
    inline constexpr int kVersionPatch = 4;
    inline constexpr const char* kVersionString = "0.3.4";

    struct Context
    {
        RED4ext::v1::PluginHandle handle{};
        const RED4ext::v1::Sdk* sdk{};
    };

    Context& Ctx();

    void OnLoad(RED4ext::v1::PluginHandle handle, const RED4ext::v1::Sdk* sdk);
    void OnUnload();
}

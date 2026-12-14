#pragma once

#include <RED4ext/Api/v1/PluginHandle.hpp>
#include <RED4ext/Api/v1/Sdk.hpp>

namespace idwy::input_hook
{
    bool Attach(RED4ext::v1::PluginHandle handle, const RED4ext::v1::Sdk* sdk);
    void Detach(RED4ext::v1::PluginHandle handle, const RED4ext::v1::Sdk* sdk);
    bool IsAttached();
}

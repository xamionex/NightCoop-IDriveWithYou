#include "PreInclude.h"

#include "Natives.h"

#include "InputHook.h"
#include "Log.h"
#include "Plugin.h"
#include "State.h"

#include <RED4ext/CName.hpp>
#include <RED4ext/Handle.hpp>
#include <RED4ext/ISerializable.hpp>
#include <RED4ext/RED4ext.hpp>
#include <RED4ext/RTTISystem.hpp>
#include <RED4ext/RTTITypes.hpp>
#include <RED4ext/Scripting/Utils.hpp>

#include <cstdint>
#include <initializer_list>
#include <utility>

namespace idwy::natives
{
    namespace
    {
        using Frame = RED4ext::CStackFrame;
        using Context = RED4ext::IScriptable;
        using FuncFlags = RED4ext::CBaseFunction::Flags;

        void SetLocalVehicle(Context*, Frame* frame, bool* out, int64_t)
        {
            RED4ext::WeakHandle<RED4ext::ISerializable> vehicle;
            RED4ext::GetParameter(frame, &vehicle);
            frame->code++;

            state::SetLocalVehicle(vehicle.instance);
            if (out)
            {
                *out = vehicle.instance != nullptr;
            }
        }

        void ClearLocalVehicle(Context*, Frame* frame, bool* out, int64_t)
        {
            frame->code++;
            state::SetLocalVehicle(nullptr);
            state::SetRemoteInput(state::Input{}, false);
            if (out)
            {
                *out = true;
            }
        }

        void SetRemoteInput(Context*, Frame* frame, bool* out, int64_t)
        {
            state::Input input;
            bool active = false;
            RED4ext::GetParameter(frame, &input.throttle);
            RED4ext::GetParameter(frame, &input.brake);
            RED4ext::GetParameter(frame, &input.steer);
            RED4ext::GetParameter(frame, &active);
            frame->code++;

            state::SetRemoteInput(input, active);
            if (out)
            {
                *out = true;
            }
        }

        void GetLocalThrottle(Context*, Frame* frame, float* out, int64_t)
        {
            frame->code++;
            if (out)
            {
                *out = state::RawInput().throttle;
            }
        }

        void GetLocalBrake(Context*, Frame* frame, float* out, int64_t)
        {
            frame->code++;
            if (out)
            {
                *out = state::RawInput().brake;
            }
        }

        void GetLocalSteer(Context*, Frame* frame, float* out, int64_t)
        {
            frame->code++;
            if (out)
            {
                *out = state::RawInput().steer;
            }
        }

        void GetInputValid(Context*, Frame* frame, bool* out, int64_t)
        {
            frame->code++;
            if (out)
            {
                *out = state::RawValid();
            }
        }

        void GetInputAgeMs(Context*, Frame* frame, int64_t* out, int64_t)
        {
            frame->code++;
            if (out)
            {
                *out = state::InputAgeMs();
            }
        }

        void GetHookCount(Context*, Frame* frame, int64_t* out, int64_t)
        {
            frame->code++;
            if (out)
            {
                *out = static_cast<int64_t>(state::HookCount());
            }
        }

        void GetApplyCount(Context*, Frame* frame, int64_t* out, int64_t)
        {
            frame->code++;
            if (out)
            {
                *out = static_cast<int64_t>(state::ApplyCount());
            }
        }

        void IsHookInstalled(Context*, Frame* frame, bool* out, int64_t)
        {
            frame->code++;
            if (out)
            {
                *out = input_hook::IsAttached();
            }
        }

        void GetStatus(Context*, Frame* frame, RED4ext::CString* out, int64_t)
        {
            frame->code++;
            if (out)
            {
                *out = RED4ext::CString(state::Status().c_str());
            }
        }

        void GetVersion(Context*, Frame* frame, RED4ext::CString* out, int64_t)
        {
            frame->code++;
            if (out)
            {
                *out = RED4ext::CString(kVersionString);
            }
        }

        void SetDebugLogging(Context*, Frame* frame, bool* out, int64_t)
        {
            bool enabled = false;
            RED4ext::GetParameter(frame, &enabled);
            frame->code++;
            log::SetDebugEnabled(enabled);
            if (out)
            {
                *out = true;
            }
        }

        void LogMessage(Context*, Frame* frame, bool* out, int64_t)
        {
            RED4ext::CString text;
            RED4ext::GetParameter(frame, &text);
            frame->code++;
            log::Info(text.c_str());
            if (out)
            {
                *out = true;
            }
        }

        void RegisterGlobal(RED4ext::CRTTISystem* rtti,
                            const char* name,
                            RED4ext::ScriptingFunction_t<void*> function,
                            const char* returnType,
                            std::initializer_list<std::pair<const char*, const char*>> parameters)
        {
            auto* func = RED4ext::CGlobalFunction::Create(name, name, function);
            func->flags = FuncFlags{
                .isNative = true,
                .isStatic = true,
            };

            if (returnType && *returnType)
            {
                func->SetReturnType(returnType);
            }

            for (const auto& parameter : parameters)
            {
                func->AddParam(parameter.first, parameter.second);
            }

            rtti->RegisterFunction(func);
        }

        void RegisterTypes()
        {
        }

        void PostRegisterTypes()
        {
            auto* rtti = RED4ext::CRTTISystem::Get();
            if (!rtti)
            {
                log::Error("[idwy:natives] CRTTISystem is unavailable");
                return;
            }

            RegisterGlobal(rtti, "IDWY_SetLocalVehicle",
                           reinterpret_cast<RED4ext::ScriptingFunction_t<void*>>(&SetLocalVehicle),
                           "Bool", { { "whandle:vehicleBaseObject", "vehicle" } });
            RegisterGlobal(rtti, "IDWY_ClearLocalVehicle",
                           reinterpret_cast<RED4ext::ScriptingFunction_t<void*>>(&ClearLocalVehicle),
                           "Bool", {});
            RegisterGlobal(rtti, "IDWY_SetRemoteInput",
                           reinterpret_cast<RED4ext::ScriptingFunction_t<void*>>(&SetRemoteInput),
                           "Bool", { { "Float", "throttle" }, { "Float", "brake" }, { "Float", "steer" }, { "Bool", "active" } });
            RegisterGlobal(rtti, "IDWY_GetLocalThrottle",
                           reinterpret_cast<RED4ext::ScriptingFunction_t<void*>>(&GetLocalThrottle),
                           "Float", {});
            RegisterGlobal(rtti, "IDWY_GetLocalBrake",
                           reinterpret_cast<RED4ext::ScriptingFunction_t<void*>>(&GetLocalBrake),
                           "Float", {});
            RegisterGlobal(rtti, "IDWY_GetLocalSteer",
                           reinterpret_cast<RED4ext::ScriptingFunction_t<void*>>(&GetLocalSteer),
                           "Float", {});
            RegisterGlobal(rtti, "IDWY_GetInputValid",
                           reinterpret_cast<RED4ext::ScriptingFunction_t<void*>>(&GetInputValid),
                           "Bool", {});
            RegisterGlobal(rtti, "IDWY_GetInputAgeMs",
                           reinterpret_cast<RED4ext::ScriptingFunction_t<void*>>(&GetInputAgeMs),
                           "Int64", {});
            RegisterGlobal(rtti, "IDWY_GetHookCount",
                           reinterpret_cast<RED4ext::ScriptingFunction_t<void*>>(&GetHookCount),
                           "Int64", {});
            RegisterGlobal(rtti, "IDWY_GetApplyCount",
                           reinterpret_cast<RED4ext::ScriptingFunction_t<void*>>(&GetApplyCount),
                           "Int64", {});
            RegisterGlobal(rtti, "IDWY_IsHookInstalled",
                           reinterpret_cast<RED4ext::ScriptingFunction_t<void*>>(&IsHookInstalled),
                           "Bool", {});
            RegisterGlobal(rtti, "IDWY_GetStatus",
                           reinterpret_cast<RED4ext::ScriptingFunction_t<void*>>(&GetStatus),
                           "String", {});
            RegisterGlobal(rtti, "IDWY_GetVersion",
                           reinterpret_cast<RED4ext::ScriptingFunction_t<void*>>(&GetVersion),
                           "String", {});
            RegisterGlobal(rtti, "IDWY_SetDebugLogging",
                           reinterpret_cast<RED4ext::ScriptingFunction_t<void*>>(&SetDebugLogging),
                           "Bool", { { "Bool", "enabled" } });
            RegisterGlobal(rtti, "IDWY_Log",
                           reinterpret_cast<RED4ext::ScriptingFunction_t<void*>>(&LogMessage),
                           "Bool", { { "String", "text" } });

            log::Info("[idwy:natives] native functions registered");
        }
    }

    void Register()
    {
        auto* rtti = RED4ext::CRTTISystem::Get();
        if (!rtti)
        {
            log::Error("[idwy:natives] CRTTISystem is unavailable");
            return;
        }

        rtti->AddRegisterCallback(RegisterTypes);
        rtti->AddPostRegisterCallback(PostRegisterTypes);
    }
}

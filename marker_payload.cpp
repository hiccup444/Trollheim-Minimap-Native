#include <LuaMadeSimple/LuaMadeSimple.hpp>
#include <cmath>
#include <cstddef>
#include <cstdint>
#include <string>
#include <windows.h>

// UE4SS's FName routine uses the game's name pool and number formatting.
namespace RC::Unreal {
class FName {
public:
    __declspec(dllimport) const std::wstring ToString() const;
};
}

struct FInstancedStruct;
class UScriptStruct;
extern "C" const void* markerPayloadMemory(const FInstancedStruct*, const UScriptStruct*);

extern "C" __declspec(dllexport) int ReadMarkerPayload(lua_State* state) {
    RC::LuaMadeSimple::Lua lua(state);
    auto* value = reinterpret_cast<const FInstancedStruct*>(lua.get_integer());
    auto* area = reinterpret_cast<const UScriptStruct*>(lua.get_integer());
    const auto radiusOffset = lua.get_integer();
    const auto radiusBytes = lua.get_integer();
    auto* quest = reinterpret_cast<const UScriptStruct*>(lua.get_integer());
    const auto nameOffset = lua.get_integer();

    if (const void* memory = markerPayloadMemory(value, area)) {
        if (radiusOffset < 0 || (radiusBytes != sizeof(float) && radiusBytes != sizeof(double))) return 0;
        const auto* field = static_cast<const std::byte*>(memory) + radiusOffset;
        const double radius = radiusBytes == sizeof(float)
            ? static_cast<double>(*reinterpret_cast<const float*>(field))
            : *reinterpret_cast<const double*>(field);
        if (!std::isfinite(radius) || radius <= 0) return 0;
        lua.set_number(radius);
        return 1;
    }

    if (const void* memory = markerPayloadMemory(value, quest)) {
        if (nameOffset < 0) return 0;
        const auto* name = reinterpret_cast<const RC::Unreal::FName*>(static_cast<const std::byte*>(memory) + nameOffset);
        const auto text = name->ToString();
        if (text.empty() || text == L"None") return 0;
        const int length = static_cast<int>(text.size());
        const int bytes = WideCharToMultiByte(CP_UTF8,0,text.data(),length,nullptr,0,nullptr,nullptr);
        if (!bytes) return 0;
        std::string utf8(bytes,'\0');
        WideCharToMultiByte(CP_UTF8,0,text.data(),length,utf8.data(),bytes,nullptr,nullptr);
        lua.set_string(utf8);
        return 1;
    }
    return 0;
}

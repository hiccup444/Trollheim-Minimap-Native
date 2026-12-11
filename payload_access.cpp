#include "StructUtils/InstancedStruct.h"

static_assert(!UE_WITH_OBJECT_HANDLE_LATE_RESOLVE && !UE_WITH_OBJECT_HANDLE_TRACKING,
              "Use the packaged game's non-editor build definitions");

// Leave resolution of the fields inside each payload to the game's reflected schema.
extern "C" const void* markerPayloadMemory(const FInstancedStruct* value, const UScriptStruct* type) {
    if (!value || !type || value->GetScriptStruct() != type) return nullptr;
    return value->GetMemory();
}

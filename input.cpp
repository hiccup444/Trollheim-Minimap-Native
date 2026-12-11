#define WIN32_LEAN_AND_MEAN
#include <windows.h>
#include <Xinput.h>
#include <algorithm>
#include <cstdlib>

namespace {
XINPUT_STATE pads[XUSER_MAX_COUNT]{};
bool present[XUSER_MAX_COUNT]{};
ULONGLONG nextProbe[XUSER_MAX_COUNT]{};
ULONGLONG sampledAt{};
WORD buttons{};
int stickX{}, stickY{};
bool leftTrigger{}, rightTrigger{};
bool foreground{};

void sample() {
    const auto now = GetTickCount64();
    if (now - sampledAt < 8) return;
    sampledAt = now;
    DWORD pid{};
    GetWindowThreadProcessId(GetForegroundWindow(), &pid);
    foreground = pid == GetCurrentProcessId();
    buttons = 0;
    stickX = stickY = 0;
    leftTrigger = rightTrigger = false;
    if (!foreground) return;
    for (DWORD i=0; i<XUSER_MAX_COUNT; ++i) {
        if (!present[i] && now < nextProbe[i]) continue;
        present[i] = XInputGetState(i, &pads[i]) == ERROR_SUCCESS;
        nextProbe[i] = now + 1800;
        if (!present[i]) continue;
        const auto& p = pads[i].Gamepad;
        buttons |= p.wButtons;
        if (std::abs(p.sThumbLX) > std::abs(stickX)) stickX = p.sThumbLX;
        if (std::abs(p.sThumbLY) > std::abs(stickY)) stickY = p.sThumbLY;
        leftTrigger |= p.bLeftTrigger > 160;
        rightTrigger |= p.bRightTrigger > 160;
    }
}
bool key(int vk) { return (GetAsyncKeyState(vk) & 0x8000) != 0; }
bool pad(WORD mask) { return (buttons & mask) == mask; }
}
// Each Lua caller supplies true as its single argument. Returning that argument
// or no results keeps this input-only DLL independent of the embedded Lua ABI.
#define INPUT_QUERY(name, expr) extern "C" __declspec(dllexport) int name(void*) { sample(); return (foreground && (expr)) ? 1 : 0; }
INPUT_QUERY(Focused, true)
INPUT_QUERY(Toggle, key(VK_F6) || pad(XINPUT_GAMEPAD_LEFT_THUMB | XINPUT_GAMEPAD_RIGHT_THUMB))
INPUT_QUERY(MapChord, (key(VK_LBUTTON) && key(VK_RBUTTON)) || (leftTrigger && rightTrigger))
INPUT_QUERY(Up, key(VK_UP) || key('W') || pad(XINPUT_GAMEPAD_DPAD_UP) || stickY > 17000)
INPUT_QUERY(Down, key(VK_DOWN) || key('S') || pad(XINPUT_GAMEPAD_DPAD_DOWN) || stickY < -17000)
INPUT_QUERY(Left, key(VK_LEFT) || key('A') || pad(XINPUT_GAMEPAD_DPAD_LEFT) || stickX < -17000)
INPUT_QUERY(Right, key(VK_RIGHT) || key('D') || pad(XINPUT_GAMEPAD_DPAD_RIGHT) || stickX > 17000)
INPUT_QUERY(PrevPage, key(VK_PRIOR) || pad(XINPUT_GAMEPAD_LEFT_SHOULDER))
INPUT_QUERY(NextPage, key(VK_NEXT) || pad(XINPUT_GAMEPAD_RIGHT_SHOULDER))
INPUT_QUERY(Apply, key(VK_RETURN) || key(VK_SPACE) || key('E') || key(VK_LBUTTON) || pad(XINPUT_GAMEPAD_A))
INPUT_QUERY(Cancel, key(VK_ESCAPE) || key('C') || key(VK_RBUTTON) || pad(XINPUT_GAMEPAD_B))


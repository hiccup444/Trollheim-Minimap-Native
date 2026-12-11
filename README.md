# Sniccup's Trollheim Minimap 1.2.2

I use two Windows DLLs in the Trollheim: Gnomes minimap. This repository contains their C++ source and the Lua scripts extracted from the 1.2.2 Nexus ZIP.

| File in the mod | Source | Purpose |
| --- | --- | --- |
| MapInput.dll | [input.cpp](input.cpp) | Checks the foreground process and reads the keyboard, mouse buttons and XInput controls used by the settings menu. The Lua entry point loads the individual button queries in [main.lua](Scripts/main.lua). |
| MarkerPayload.dll | [marker_payload.cpp](marker_payload.cpp), [payload_access.cpp](payload_access.cpp) | Reads an area radius or tracked quest name from a world-map marker. The [Lua adapter](Scripts/marker_payload.lua) checks the reflected types and passes the field offsets to the DLL. |

[SHA256SUMS](SHA256SUMS) identifies the uploaded ZIP and both DLLs inside it. These are the hashes of the distributed files. A local rebuild can produce different bytes.

## Build on Windows x64

1. Install Visual Studio 2022 with Desktop development with C++, the x64 MSVC v143 toolset **14.43.34808** and Windows SDK **10.0.26100.0**. Install Python 3 and Unreal Engine 5.7.4 with engine source and the Win64 game target. In a fresh Command Prompt, select the release toolchain as shown below. Adjust the Visual Studio installation path if you use another edition.

   ```bat
   call "%ProgramFiles%\Microsoft Visual Studio\2022\Community\VC\Auxiliary\Build\vcvars64.bat" 10.0.26100.0 -vcvars_ver=14.43.34808
   echo MSVC %VCToolsVersion%  Windows SDK %WindowsSDKVersion%
   ```

   Check that the output shows both versions above, then use that prompt for the build.
2. In Unreal Editor, create a blank C++ project. Build its **Development Editor / Win64** target once in Visual Studio. In the project's `Intermediate\Build\Win64\x64` folder, find `SharedDefinitions.UnrealEd.Project.ValApi.ValExpApi.Cpp20.h`. The build script uses this local UnrealBuildTool header and sets the non-editor switches for the packaged game. For example, from the project folder run `dir /s /b Intermediate\SharedDefinitions.UnrealEd.Project.ValApi.ValExpApi.Cpp20.h`.
3. Get the UE4SS 4.0.0 headers and fmt 11.2.0 headers. Clone each dependency from an x64 developer prompt.

   ```bat
   git clone --depth 1 --branch v4.0.0 https://github.com/UE4SS-RE/RE-UE4SS.git C:\src\RE-UE4SS
   git clone --depth 1 --branch 11.2.0 https://github.com/fmtlib/fmt.git C:\src\fmt
   ```

4. Extract the [Trollheim UE4SS package](https://www.nexusmods.com/trollheimgnomes/mods/3) and locate its `Binaries\Win64\ue4ss\UE4SS.dll`. The script uses Visual Studio's `dumpbin` and `lib` tools to create the matching import library locally.
5. From this repository, run the following in the x64 developer prompt. Set the paths to your engine installation, generated definitions header, UE4SS source, extracted DLL and fmt headers.

   ```bat
   python build.py ^
     --engine "C:\Program Files\Epic Games\UE_5.7\Engine" ^
     --definitions "C:\path\to\SharedDefinitions.UnrealEd.Project.ValApi.ValExpApi.Cpp20.h" ^
     --ue4ss "C:\src\RE-UE4SS" ^
     --dll "C:\path\to\Binaries\Win64\ue4ss\UE4SS.dll" ^
     --fmt "C:\src\fmt\include"
   ```

Both DLLs are written to `build`. To inspect their exported functions, run `dumpbin /exports build\MapInput.dll` and `dumpbin /exports build\MarkerPayload.dll`.

To build just the input helper, open an x64 developer prompt in this repository and run:

```bat
cl /nologo /O2 /MT /LD input.cpp /link Xinput9_1_0.lib User32.lib /OUT:MapInput.dll
```

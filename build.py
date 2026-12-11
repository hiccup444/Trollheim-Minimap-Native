"""Build both minimap helpers from an x64 Visual Studio developer prompt."""
import argparse
from pathlib import Path
import re
import subprocess

parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("--engine", required=True, type=Path, help="Unreal Engine's Engine folder")
parser.add_argument("--definitions", required=True, type=Path, help="UBT shared definitions header")
parser.add_argument("--ue4ss", required=True, type=Path, help="RE-UE4SS source root")
parser.add_argument("--dll", required=True, type=Path, help="UE4SS.dll from the game's UE4SS package")
parser.add_argument("--fmt", required=True, type=Path, help="fmt include folder")
args = parser.parse_args()
src = Path(__file__).resolve().parent
out = src / "build"
out.mkdir(exist_ok=True)

def compile(*flags):
    subprocess.run(["cl", "/nologo", *map(str, flags)], cwd=out, check=True)

compile("/O2", "/MT", "/LD", src / "input.cpp", "/link",
        "Xinput9_1_0.lib", "User32.lib", "/OUT:MapInput.dll")

header = args.definitions.read_text(encoding="utf-8-sig")
for macro in ("UE_EDITOR", "WITH_EDITOR", "WITH_EDITORONLY_DATA"):
    header = re.sub(rf"^#define {macro}\b[^\n]*", "", header, flags=re.MULTILINE)
    header += f"\n#define {macro} 0\n"
(out / "game-defines.h").write_text(header, encoding="utf-8")

engine = args.engine.resolve()
includes = [engine / "Source"]
for module in ("Core", "CoreUObject", "TraceLog", "AutoRTFM", "CorePreciseFP", "ImageCore"):
    includes.append(engine / "Source/Runtime" / module / "Public")
    includes.append(engine / "Intermediate/Build/Win64/UnrealGame/Inc" / module / "UHT")
includes.append(engine / "Source/ThirdParty/GuidelinesSupportLibrary/GSL-1144/include")
includes.append(engine / "Source/ThirdParty/AtomicQueue")
compile("/c", "/MD", "/std:c++20", "/EHsc", "/O2", "/Gw", "/Gy", "/external:W0", "/external:env:INCLUDE", "/Zc:inline",
        "/Zc:__cplusplus", "/Zc:preprocessor", "/utf-8", f"/FI{out / 'game-defines.h'}",
        *[f"/I{p}" for p in includes], src / "payload_access.cpp")

ue4ss = args.ue4ss.resolve()
exports = subprocess.check_output(["dumpbin", "/nologo", "/exports", args.dll.resolve()], text=True)
symbols = re.findall(r"^\s*\d+\s+[0-9A-F]+\s+[0-9A-F]+\s+(\S+)", exports, re.MULTILINE)
if not symbols:
    raise SystemExit("No named exports found in UE4SS.dll")
(out / "UE4SS.def").write_text("LIBRARY UE4SS.dll\nEXPORTS\n" + "\n".join(symbols) + "\n",
                                encoding="ascii")
subprocess.run(["lib", "/nologo", "/machine:x64", "/def:UE4SS.def", "/out:UE4SS.lib"],
               cwd=out, check=True)
includes = [ue4ss / "UE4SS/include", args.fmt.resolve(), *(ue4ss / "deps/first").glob("*/include")]
compile("/utf-8", "/std:c++latest", "/MD", "/EHsc", "/O2", "/LD",
        *[f"/I{p}" for p in includes], src / "marker_payload.cpp", "payload_access.obj",
        "UE4SS.lib", "/link", "/OPT:REF", "/OUT:MarkerPayload.dll")



# Assimp external build

Pins Assimp 6.0.6 with a verified SHA-256 archive. Legacy wrapper files live in
`_collection/`; the former upstream checkout is preserved in the sibling
`operating_system/external_build/.legacy/` directory.

In a Visual Studio developer command prompt:
```
cmake --preset windows-release
cmake --build --preset windows-release
```
Use windows-debug for Debug. The assimp_build target builds and installs the SDK;
assimp and assimp::assimp expose the imported DLL, import library, and zlib dependency.
ASSIMP_JOBS sets nested Ninja parallelism.

Build/install port/base/zlib for the matching architecture/configuration/CRT first.
Consumers list `externalize_build base/zlib` then `externalize_build graphics3d/assimp`
in `_port.txt`. No private zlib copy is compiled. Tests, tools, Draco, USD and VRML
are disabled; other import/export formats remain enabled.

Sources and symbols use the sibling operating_system/external_build tree:
assimp/ holds verified sources; .build/assimp/<toolchain>/<arch>/<config>/formula/build
holds generated files. The SDK stages into storage-windows/<arch>/<config>:
include/, library/assimp.lib, binary/assimp.dll and Debug binary/assimp.pdb.
Debug uses /MDd /Zi and /DEBUG; Release uses /MD /O2. Upstream sources are unchanged.
XP presets require 32-bit MinGW using MSVCRT; XP/ReactOS execution is unverified.

## Validation (2026-12-09)

MSVC 19.52 x64 Debug and Release presets built, installed and staged successfully.
Native smoke tests linked the staged import libraries and loaded the staged DLLs.
OBJ triangle import passed in both profiles. Assimp links staged zlib.dll.
Debug DLL/PDB GUID and age match; a recorded permanent source path resolves.
Import libraries name the normalized DLL. Concurrent source preparation and repeat
reuse were checked. GPU and GPU OpenGL consumers rebuilt in Release x64 using
`_port.txt`. Other architectures and XP/ReactOS runtime remain unverified.

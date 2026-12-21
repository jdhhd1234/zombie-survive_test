# Usage:
#   .\build.ps1                 C++ debug build for the Windows editor
#   .\build.ps1 web             C++ debug build + web export to build\web
#   .\build.ps1 web -Release    Same with release settings
#   .\build.ps1 web -Serve      Build, then serve http://localhost:8060
param(
    [ValidateSet('windows', 'web')][string]$Platform = 'windows',
    [switch]$Release,
    [switch]$Serve,
    [string]$Emsdk = "$env:USERPROFILE\emsdk",
    [string]$Godot = "$env:USERPROFILE\Desktop\Godot_v4.7.2-stable_win64.exe\Godot_v4.7.2-stable_win64_console.exe"
)
$ErrorActionPreference = 'Stop'
$GodotCppVersion = '10.0.1-stable'
# Must match the Emscripten version the Godot web templates print at startup.
$EmscriptenVersion = '4.0.20'
$root = $PSScriptRoot

if ($Release) { $mode = 'release' } else { $mode = 'debug' }

if (-not (Test-Path "$root\native\godot-cpp\SConstruct")) {
    git clone --depth 1 --branch $GodotCppVersion https://github.com/godotengine/godot-cpp "$root\native\godot-cpp"
    if ($LASTEXITCODE) { throw 'godot-cpp clone failed' }
}

if ($Platform -eq 'web') {
    if (-not (Test-Path "$Emsdk\upstream\emscripten\emcc.bat")) { throw "Emscripten not found in $Emsdk" }
    $found = (Get-Content "$Emsdk\upstream\emscripten\emscripten-version.txt" -Raw).Trim().Trim('"')
    if ($found -ne $EmscriptenVersion) { throw "Emscripten $EmscriptenVersion required, found $found" }
    $env:EM_CONFIG = "$Emsdk\.emscripten"
    $env:PATH = "$Emsdk\upstream\emscripten;$env:PATH"
}

python -m SCons -C "$root\native" "platform=$Platform" "target=template_$mode" "compiledb=yes" "-j$env:NUMBER_OF_PROCESSORS"
if ($LASTEXITCODE) { throw 'C++ build failed' }

if ($Platform -eq 'web') {
    # Start clean so files from the other build mode are not deployed.
    if (Test-Path "$root\build\web") { Remove-Item -Recurse -Force "$root\build\web" }
    New-Item -ItemType Directory -Force "$root\build\web" | Out-Null
    & $Godot --headless --path $root "--export-$mode" Web "$root\build\web\index.html"
    if ($LASTEXITCODE) { throw 'Web export failed' }
    if ($Serve) { python -m http.server 8060 --bind 127.0.0.1 --directory "$root\build\web" }
}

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

# Windows PowerShell 5.1 turns a native program's stderr output into an error
# record, and 'Stop' then aborts the script even when the program succeeded
# (git progress, linker notes). Run native commands with 'Continue' and judge
# them by exit code only.
function Invoke-Native {
    param(
        [Parameter(Mandatory)][scriptblock]$Command,
        [Parameter(Mandatory)][string]$FailMessage
    )
    $ErrorActionPreference = 'Continue'
    & $Command 2>&1 | ForEach-Object { "$_" }
    if ($LASTEXITCODE) { throw "$FailMessage (exit code $LASTEXITCODE)" }
}

if ($Release) { $mode = 'release' } else { $mode = 'debug' }

if (-not (Test-Path "$root\native\godot-cpp\SConstruct")) {
    Invoke-Native -FailMessage 'godot-cpp clone failed' {
        git clone --depth 1 --branch $GodotCppVersion https://github.com/godotengine/godot-cpp "$root\native\godot-cpp"
    }
}

if ($Platform -eq 'web') {
    if (-not (Test-Path "$Emsdk\upstream\emscripten\emcc.bat")) { throw "Emscripten not found in $Emsdk" }
    $found = (Get-Content "$Emsdk\upstream\emscripten\emscripten-version.txt" -Raw).Trim().Trim('"')
    if ($found -ne $EmscriptenVersion) { throw "Emscripten $EmscriptenVersion required, found $found" }
    $env:EM_CONFIG = "$Emsdk\.emscripten"
    $env:PATH = "$Emsdk\upstream\emscripten;$env:PATH"
}

Invoke-Native -FailMessage 'C++ build failed' {
    python -m SCons -C "$root\native" "platform=$Platform" "target=template_$mode" "compiledb=yes" "-j$env:NUMBER_OF_PROCESSORS"
}

if ($Platform -eq 'web') {
    # Start clean so files from the other build mode are not deployed.
    if (Test-Path "$root\build\web") { Remove-Item -Recurse -Force "$root\build\web" }
    New-Item -ItemType Directory -Force "$root\build\web" | Out-Null
    Invoke-Native -FailMessage 'Web export failed' {
        & $Godot --headless --path $root "--export-$mode" Web "$root\build\web\index.html"
    }
    # The licenses require these notices to travel with every copy.
    Copy-Item "$root\LICENSE" "$root\build\web\LICENSE.txt"
    Copy-Item "$root\THIRD_PARTY_NOTICES.md" "$root\build\web\THIRD_PARTY_NOTICES.txt"
    Copy-Item "$root\licenses\GODOT_ENGINE.txt", "$root\assets\fonts\OFL.txt" "$root\build\web"
    if ($Serve) { python -m http.server 8060 --bind 127.0.0.1 --directory "$root\build\web" }
}

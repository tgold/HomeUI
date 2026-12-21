param(
    [string]$QtWasm = "build-web/qt",
    [string]$QtHost = "D:/dev/Qt/6.12.0/msvc2022_64",
    [string]$Emsdk = "build-web/emsdk",
    [switch]$PackageOnly
)
$ErrorActionPreference = 'Stop'
Push-Location "$PSScriptRoot/.."
try {
    if (!$PackageOnly) {
        $env:EMSDK_QUIET = '1'
        $sdk = (Resolve-Path "$Emsdk/emsdk_env.bat").Path
        $qt = (Resolve-Path "$QtWasm/bin/qt-cmake.bat").Path
        $hostQt = (Resolve-Path $QtHost).Path
        cmd.exe /d /c "call `"$sdk`" && call `"$qt`" -S . -B build-web/out -G Ninja `"-DQT_HOST_PATH=$hostQt`" -DCMAKE_BUILD_TYPE=Release -DHOMEUI_NO_QML_CACHEGEN=ON && cmake --build build-web/out -j 6"
        if ($LASTEXITCODE) { throw "Web build failed" }
    }
    $bundle = "build-web/package"
    New-Item -ItemType Directory -Force "$bundle/public" | Out-Null
    $assets = 'homeui.html','homeui.js','homeui.wasm','qtloader.js','qtlogo.svg'
    foreach ($asset in $assets) {
        Copy-Item "build-web/out/$asset" "$bundle/public/"
    }
    $files = 'Dockerfile','compose.yaml','server.mjs','.dockerignore'
    foreach ($file in $files) { Copy-Item "web/$file" "$bundle/" }
    $paths = $files + ($assets | ForEach-Object { "public/$_" })
    tar.exe -czf build-web/homeui-web.tar.gz -C $bundle @paths
    if ($LASTEXITCODE) { throw "Packaging failed" }
} finally { Pop-Location }

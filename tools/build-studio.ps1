# Builds the Rust/Qt Studio. Qt 6.10+ must be installed; override the path with $env:DINGSCARE_QT.
$ErrorActionPreference = "Stop"
$qt = if ($env:DINGSCARE_QT) { $env:DINGSCARE_QT } else { "C:\Qt\6.10.3\msvc2022_64" }

if (-not (Test-Path (Join-Path $qt "bin\qmake.exe"))) {
    throw "Qt not found at $qt. Install Qt 6.10+ or set DINGSCARE_QT."
}

$env:PATH = "$qt\bin;" + $env:PATH
$env:QMAKE = Join-Path $qt "bin\qmake.exe"

# Render assets/DingScareStudio.ico from the repo-root logo.png; build.rs embeds it.
$studio = Join-Path $PSScriptRoot "dingscare-studio"
$logo = Join-Path (Split-Path $PSScriptRoot -Parent) "logo.png"
$icon = Join-Path $studio "assets\DingScareStudio.ico"
if (Test-Path $logo) {
    New-Item -ItemType Directory -Force -Path (Split-Path $icon) | Out-Null
    $python = (Get-Command python3, python -ErrorAction SilentlyContinue | Select-Object -First 1).Source
    if (-not $python) { throw "python3 is needed to render $icon from logo.png" }
    & $python -c "import sys; from PIL import Image; Image.open(sys.argv[1]).save(sys.argv[2], sizes=[(16,16),(24,24),(32,32),(48,48),(64,64),(128,128),(256,256)])" $logo $icon
    if ($LASTEXITCODE -ne 0) { throw "Pillow is needed to render $icon from logo.png" }
    Write-Host "Icon: $icon"
} else {
    Write-Warning "logo.png not found at $logo; the exe builds without an icon"
}

cargo build --release --manifest-path (Join-Path $studio "Cargo.toml")
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
$exe = Join-Path $PSScriptRoot "dingscare-studio\target\release\dingscare_studio.exe"
& (Join-Path $qt "bin\windeployqt.exe") --release --no-translations --qmldir (Join-Path $PSScriptRoot "dingscare-studio\src") $exe
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
Write-Host "Built and packaged $exe"


# Package the Qt runtime into one self-extracting executable.
$studio = Join-Path $PSScriptRoot "dingscare-studio"
$release = Join-Path $studio "target\release"

# App-local VC++ runtime so the packaged app does not need a redistributable install.
foreach ($dll in @("msvcp140.dll", "msvcp140_1.dll", "msvcp140_2.dll", "vcruntime140.dll", "vcruntime140_1.dll", "concrt140.dll")) {
    $source = Join-Path $env:WINDIR "System32\$dll"
    if (Test-Path $source) { Copy-Item $source $release -Force }
}
$stage = Join-Path $studio "target\studio-payload"
$payload = Join-Path $studio "payload.zip"
Remove-Item -Recurse -Force $stage -ErrorAction SilentlyContinue
New-Item -ItemType Directory -Path $stage | Out-Null
Copy-Item (Join-Path $release "dingscare_studio.exe") $stage
Get-ChildItem $release -Filter *.dll | Copy-Item -Destination $stage
foreach ($dir in @("platforms", "imageformats", "iconengines", "styles", "tls", "networkinformation", "generic", "qml")) {
    $source = Join-Path $release $dir
    if (Test-Path $source) { Copy-Item -Recurse $source (Join-Path $stage $dir) }
}
Add-Type -AssemblyName System.IO.Compression.FileSystem
Remove-Item -Force $payload -ErrorAction SilentlyContinue
[System.IO.Compression.ZipFile]::CreateFromDirectory($stage, $payload, [System.IO.Compression.CompressionLevel]::Optimal, $false)
cargo build --release --manifest-path (Join-Path $studio "packer\Cargo.toml")
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
$single = Join-Path $studio "target\DingScareStudio.exe"
Copy-Item (Join-Path $studio "packer\target\release\dingscare_studio_packer.exe") $single -Force
Write-Host "Single-file portable build: $single"

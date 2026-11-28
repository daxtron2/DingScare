param(
    [string]$Out = "",
    [int]$DelayMs = 500,
    [double]$Scale = 1.0,
    [string]$Size = "",
    [string]$Tab = "",
    [string]$Dialog = "",
    [int]$Tabs = 0,
    [switch]$Space,
    [string]$Click = "",
    [switch]$Desktop,
    [switch]$NoBuild
)

$ErrorActionPreference = "Stop"

$repo = Split-Path $PSScriptRoot -Parent
$studio = Join-Path $repo "tools\dingscare-studio"
$exe = Join-Path $studio "target\release\dingscare_studio.exe"

if (-not $Out) {
    $Out = Join-Path $studio "target\screenshot.png"
}
$Out = [System.IO.Path]::GetFullPath($Out)

# cargo and cxx-qt need qmake even when Qt is not on PATH.
if (-not $env:QMAKE) {
    $candidates = @()
    if (Test-Path "C:\Qt") {
        $candidates = @(Get-ChildItem "C:\Qt" -Directory |
            Sort-Object Name -Descending |
            ForEach-Object { Get-ChildItem $_.FullName -Directory } |
            ForEach-Object { Join-Path $_.FullName "bin\qmake.exe" } |
            Where-Object { Test-Path $_ })
    }
    if ($candidates.Count -eq 0) {
        throw "qmake.exe not found. Set QMAKE to your Qt installation's qmake."
    }
    $env:QMAKE = $candidates | Select-Object -First 1
}

$needsBuild = -not (Test-Path $exe)
if (-not $needsBuild -and -not $NoBuild) {
    $stamp = (Get-Item $exe).LastWriteTimeUtc
    $inputs = @()
    $inputs += Get-ChildItem (Join-Path $studio "src") -Recurse -File
    foreach ($file in @("Cargo.toml", "build.rs")) {
        $path = Join-Path $studio $file
        if (Test-Path $path) { $inputs += Get-Item $path }
    }
    $needsBuild = @($inputs | Where-Object { $_.LastWriteTimeUtc -gt $stamp }).Count -gt 0
}

if ($needsBuild) {
    Push-Location $studio
    try {
        & cargo build --release
        if ($LASTEXITCODE -ne 0) { throw "cargo build failed with exit code $LASTEXITCODE" }
    } finally {
        Pop-Location
    }
}

$arguments = @(
    "--screenshot", $Out,
    "--screenshot-delay-ms", "$DelayMs",
    "--screenshot-scale", "$Scale"
)
if ($Size) {
    $arguments += @("--screenshot-size", $Size)
}
if ($Tab) {
    $arguments += @("--screenshot-tab", $Tab)
}
if ($Dialog) {
    $arguments += @("--screenshot-dialog", $Dialog)
}
if ($Tabs -gt 0) {
    $arguments += @("--screenshot-tabs", "$Tabs")
}
if ($Space) {
    $arguments += "--screenshot-space"
}
if ($Click) {
    # `-Click 95,79` binds as "95 79"; the binary wants one "X,Y" argument.
    $clickValue = $Click -replace '\s+', ','
    $arguments += @("--screenshot-click", $clickValue)
}
if (-not $Desktop) {
    $env:QT_QPA_PLATFORM = "offscreen"
} else {
    Remove-Item Env:QT_QPA_PLATFORM -ErrorAction SilentlyContinue
}

& $exe @arguments
if ($LASTEXITCODE -ne 0) {
    throw "screenshot failed with exit code $LASTEXITCODE"
}
if (-not (Test-Path $Out)) {
    throw "no PNG written to $Out"
}
if ((Get-Item $Out).Length -le 0) {
    throw "PNG at $Out is empty"
}

Write-Output $Out

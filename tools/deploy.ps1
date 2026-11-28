<#
.SYNOPSIS
Copies the DingScare addon into the live World of Warcraft: Forever AddOns folder.

.DESCRIPTION
Copies the repo's DingScare folder into <WoW>\_forever_\Interface\AddOns\DingScare.
The copy is non-destructive: files that no longer exist in the repo are left in place,
because the author may keep media in the live folder. Use -Purge to mirror instead
and delete those extras.

Only the Forever flavor is considered. Partial installs without Wow.exe are skipped
while a complete install is available.

Both DingScare and, when present, DingScare_UserMedia are copied. Use -SkipUserMedia to leave a user-owned pack untouched.

.PARAMETER AddOnsPath
Full path to the live Interface\AddOns folder, for example
D:\Blizzard\World of Warcraft\_forever_\Interface\AddOns.

.PARAMETER Purge
Delete files in the destination that do not exist in the repo. Off by default.

.PARAMETER SkipUserMedia
Do not copy DingScare_UserMedia, leaving the live user pack untouched.

.NOTES
DINGSCARE_ADDONS_PATH sets the Interface\AddOns folder directly.
DINGSCARE_WOW_ROOT sets the install root that contains _forever_.
An unusable DINGSCARE_ADDONS_PATH is an error, not a silent fallback.

.EXAMPLE
pwsh -File tools/deploy.ps1

.EXAMPLE
pwsh -File tools/deploy.ps1 -AddOnsPath "D:\Blizzard\World of Warcraft\_forever_\Interface\AddOns" -Purge
#>

[CmdletBinding()]
param(
	[string]$AddOnsPath,
	[switch]$Purge,
	[switch]$SkipUserMedia
)

$ErrorActionPreference = "Stop"

$repoRoot = Split-Path -Parent $PSScriptRoot
$source = Join-Path $repoRoot "DingScare"
$toc = Join-Path $source "DingScare.toc"

if (-not (Test-Path -LiteralPath $toc -PathType Leaf)) {
	throw "DingScare.toc not found at $toc. Run this script from the repo's tools folder."
}

function Test-ForeverAddOns([string]$root) {
	$flavor = Join-Path $root "_forever_"
	$addOns = Join-Path $flavor "Interface\AddOns"
	if (-not (Test-Path -LiteralPath $addOns -PathType Container)) {
		return $null
	}
	return [pscustomobject]@{
		AddOns = (Resolve-Path -LiteralPath $addOns).Path
		Complete = (Test-Path -LiteralPath (Join-Path $flavor "Wow.exe") -PathType Leaf)
	}
}

function Find-AddOnsPath {
	$direct = $env:DINGSCARE_ADDONS_PATH
	if ($direct) {
		if (-not (Test-Path -LiteralPath $direct -PathType Container)) {
			throw "DINGSCARE_ADDONS_PATH is not a folder: $direct"
		}
		return (Resolve-Path -LiteralPath $direct).Path
	}

	$candidates = @()
	if ($env:DINGSCARE_WOW_ROOT) {
		$candidates += $env:DINGSCARE_WOW_ROOT
	}
	foreach ($root in @(
		"D:\Blizzard\World of Warcraft",
		"C:\Program Files (x86)\World of Warcraft",
		"C:\Program Files\World of Warcraft",
		"D:\World of Warcraft",
		"C:\World of Warcraft"
	)) {
		$candidates += $root
	}

	$fallback = $null
	foreach ($root in $candidates) {
		if (-not $root) {
			continue
		}
		if (-not (Test-Path -LiteralPath $root -PathType Container)) {
			continue
		}
		$found = Test-ForeverAddOns $root
		if ($null -eq $found) {
			continue
		}
		if ($found.Complete) {
			return $found.AddOns
		}
		if (-not $fallback) {
			$fallback = $found.AddOns
		}
	}
	return $fallback
}

if ($AddOnsPath) {
	if (-not (Test-Path -LiteralPath $AddOnsPath -PathType Container)) {
		throw "AddOns folder not found: $AddOnsPath"
	}
	$AddOnsPath = (Resolve-Path -LiteralPath $AddOnsPath).Path
}
else {
	$AddOnsPath = Find-AddOnsPath
	if (-not $AddOnsPath) {
		throw "Could not find the Forever AddOns folder. Pass -AddOnsPath or set DINGSCARE_ADDONS_PATH."
	}
}

$folders = @("DingScare")
$userMedia = Join-Path $repoRoot "DingScare_UserMedia"
if (-not $SkipUserMedia -and (Test-Path -LiteralPath (Join-Path $userMedia "DingScare_UserMedia.toc") -PathType Leaf)) {
	$folders += "DingScare_UserMedia"
}

$started = Get-Date
$totalFiles = 0
$totalBytes = 0

foreach ($folder in $folders) {
	$folderSource = Join-Path $repoRoot $folder
	$destination = Join-Path $AddOnsPath $folder
	Write-Host "Source:      $folderSource"
	Write-Host "Destination: $destination"

	$arguments = @($folderSource, $destination, "/NFL", "/NDL", "/NJH", "/NJS", "/NP")
	if ($Purge) {
		$arguments += "/MIR"
		Write-Host "Mode:        mirror, stale files are deleted (-Purge)"
	}
	else {
		$arguments += "/E"
		Write-Host "Mode:        copy, stale files are kept"
	}

	& robocopy @arguments | Out-Null
	$code = $LASTEXITCODE
	if ($code -ge 8) {
		throw "robocopy failed with exit code $code for $folder"
	}

	$files = @(Get-ChildItem -LiteralPath $destination -Recurse -File)
	$bytes = 0
	if ($files.Count -gt 0) {
		$bytes = ($files | Measure-Object -Property Length -Sum).Sum
	}
	$totalFiles += $files.Count
	$totalBytes += $bytes
	Write-Host ("Copied {0} files ({1:N1} KB) for {2}." -f $files.Count, ($bytes / 1KB), $folder)
	Write-Host ""
}

$elapsed = ((Get-Date) - $started).TotalSeconds
Write-Host ("Total: {0} files ({1:N1} KB) in {2:N1}s." -f $totalFiles, ($totalBytes / 1KB), $elapsed)
Write-Host "Run /reload in game to pick up the new build."

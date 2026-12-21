#requires -Version 5.1
<#
.SYNOPSIS
  Builds the Windows (and optionally Android) release assets for blockblockgo.

.DESCRIPTION
  Reads the version from scripts/core/branding.gd, verifies that the project and
  export presets agree, builds release exports, packages them with the names the
  in-game updater expects, and writes SHA256SUMS.txt.

  Nothing is uploaded and no signing material is read unless -Android is used
  and Godot's Android export settings are already configured.

.EXAMPLE
  .\tools\build_release.ps1

.EXAMPLE
  .\tools\build_release.ps1 -Android
#>
param(
	[switch]$Android,
	[string]$Godot = "godot"
)

$ErrorActionPreference = "Continue"
$root = Split-Path -Parent $PSScriptRoot
Set-Location $root

$godotCmd = Get-Command $Godot -ErrorAction SilentlyContinue
if (-not $godotCmd -and -not (Test-Path $Godot)) {
	throw "Godot executable not found: $Godot (pass -Godot <path\to\Godot...console.exe> or put godot on PATH)"
}
if ($godotCmd) {
	$Godot = $godotCmd.Source
}

$branding = Get-Content "scripts\core\branding.gd" -Raw
if ($branding -notmatch 'const VERSION := "([0-9]+\.[0-9]+\.[0-9]+)"') {
	throw "Could not read VERSION from scripts\core\branding.gd"
}
$version = $Matches[1]
Write-Host "blockblockgo $version" -ForegroundColor Cyan

$project = Get-Content "project.godot" -Raw
if ($project -notmatch 'config/version="([^"]+)"') {
	throw "project.godot has no config/version"
}
if ($Matches[1] -ne $version) {
	throw "project.godot is $($Matches[1]) but branding.gd is $version"
}

$presets = Get-Content "export_presets.cfg" -Raw
if ($presets -notmatch 'version/name="([^"]+)"') {
	throw "Android preset has no version/name"
}
if ($Matches[1] -ne $version) {
	Write-Warning "Android preset version/name is $($Matches[1]); expected $version"
}

$out = Join-Path $root "build\release"
New-Item -ItemType Directory -Force -Path $out | Out-Null
New-Item -ItemType Directory -Force -Path "build\windows" | Out-Null

Write-Host "Exporting Windows release…"
& $Godot --headless --path $root --export-release "Windows Desktop" "build/windows/blockblockgo.exe"
if ($LASTEXITCODE -ne 0) { throw "Windows export failed" }

$zip = Join-Path $out "blockblockgo-$version-windows.zip"
if (Test-Path $zip) { Remove-Item $zip -Force }
Compress-Archive -Path "build\windows\blockblockgo.exe" -DestinationPath $zip
Write-Host "  $zip"

if ($Android) {
	Write-Host "Exporting Android release…"
	New-Item -ItemType Directory -Force -Path "build\android" | Out-Null
	& $Godot --headless --path $root --export-release "Android" "build/android/blockblockgo.apk"
	if ($LASTEXITCODE -ne 0) { throw "Android export failed (SDK/keystore configured?)" }
	Copy-Item "build\android\blockblockgo.apk" (Join-Path $out "blockblockgo-$version-android.apk") -Force
	Write-Host "  $(Join-Path $out "blockblockgo-$version-android.apk")"
}

$sums = Join-Path $out "SHA256SUMS.txt"
Get-ChildItem $out -File | Where-Object { $_.Name -ne "SHA256SUMS.txt" } | ForEach-Object {
	$hash = (Get-FileHash $_.FullName -Algorithm SHA256).Hash.ToLower()
	"$hash  $($_.Name)"
} | Set-Content $sums -Encoding ASCII

Write-Host ""
Write-Host "Assets in $out" -ForegroundColor Green
Get-Content $sums
Write-Host ""
Write-Host "Publish with:"
Write-Host "  gh release create v$version build\release\* --title `"blockblockgo v$version`" --notes-file RELEASE_NOTES.md" -ForegroundColor Yellow

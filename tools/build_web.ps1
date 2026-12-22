#requires -Version 5.1
<#
.SYNOPSIS
  Exports the browser (Web) build of blockblockgo into build\web.

.DESCRIPTION
  Godot's .NET/Mono editor cannot export to Web, even for a pure GDScript
  project. Pass the standard (non-.NET) Godot editor/console executable of the
  same version (for example Godot_v4.7.2-stable_win64_console.exe) with -Godot.
  The Web export preset is single-threaded, so the build runs on static hosts
  like GitHub Pages without special cross-origin isolation headers.

  Output: build\web\index.html plus index.js, index.wasm, index.pck, icons and
  version.txt. Nothing is uploaded.

.EXAMPLE
  .\tools\build_web.ps1 -Godot "C:\Godot\Godot_v4.7.2-stable_win64_console.exe"
#>
param(
	[string]$Godot = "godot"
)

$ErrorActionPreference = "Stop"
$root = Split-Path -Parent $PSScriptRoot
Set-Location $root

$godotCmd = Get-Command $Godot -ErrorAction SilentlyContinue
if (-not $godotCmd -and -not (Test-Path $Godot)) {
	throw "Godot executable not found: $Godot (pass -Godot <path\to\standard Godot console.exe>)"
}
if ($godotCmd) {
	$Godot = $godotCmd.Source
}

$branding = Get-Content "scripts\core\branding.gd" -Raw
if ($branding -notmatch 'const VERSION := "([0-9]+\.[0-9]+\.[0-9]+)"') {
	throw "Could not read VERSION from scripts\core\branding.gd"
}
$version = $Matches[1]
Write-Host "blockblockgo $version (web)" -ForegroundColor Cyan

$project = Get-Content "project.godot" -Raw
if ($project -notmatch 'config/version="([^"]+)"') {
	throw "project.godot has no config/version"
}
if ($Matches[1] -ne $version) {
	throw "project.godot is $($Matches[1]) but branding.gd is $version"
}

$presets = Get-Content "export_presets.cfg" -Raw
if ($presets -notmatch 'name="Web"') {
	throw "export_presets.cfg has no Web preset"
}

$outDir = Join-Path $root "build\web"
if (Test-Path $outDir) {
	Remove-Item $outDir -Recurse -Force
}
New-Item -ItemType Directory -Force -Path $outDir | Out-Null

Write-Host "Exporting Web release..."
# Godot prints harmless Unicode warnings to stderr; capture the streams so
# PowerShell 5.1 does not treat them as terminating errors, and check the exit
# code plus the output files instead.
$outLog = Join-Path $env:TEMP "blockblockgo_web_export.out.txt"
$errLog = Join-Path $env:TEMP "blockblockgo_web_export.err.txt"
$exportArgs = @(
	"--headless",
	"--path", "`"$root`"",
	"--export-release", "`"Web`"",
	"`"build/web/index.html`""
)
$proc = Start-Process -FilePath $Godot -ArgumentList $exportArgs -Wait -PassThru -NoNewWindow `
	-RedirectStandardOutput $outLog -RedirectStandardError $errLog
if ($proc.ExitCode -ne 0) {
	if (Test-Path $errLog) {
		Get-Content $errLog -Tail 20 | ForEach-Object { Write-Host "  $_" }
	}
	throw "Web export failed (exit $($proc.ExitCode)). Use the standard (non-.NET) Godot editor for Web: the .NET/Mono editor cannot export to Web."
}

foreach ($file in @("index.html", "index.js", "index.wasm", "index.pck")) {
	if (-not (Test-Path (Join-Path $outDir $file))) {
		throw "Web export did not produce $file"
	}
}

# Lets deployment checks confirm which version is live at the hosted URL.
[System.IO.File]::WriteAllText((Join-Path $outDir "version.txt"), "$version`n")

Write-Host ""
Write-Host "Web build in $outDir" -ForegroundColor Green
Get-ChildItem $outDir | Sort-Object Name | ForEach-Object {
	"{0,10}  {1}" -f $_.Length, $_.Name
}
Write-Host ""
Write-Host "Publish by pushing the contents of build\web to the gh-pages branch"
Write-Host "(see docs\PUBLISHING.md, 'Web version on GitHub Pages')." -ForegroundColor Yellow

<#
    deploy.ps1 - Copy Parse Partout into the Forever AddOns folder.

    The repo keeps "## Version: @project-version@" for the packager; the deployed
    copy gets "dev", or the -Version given, and "## X-Dev: 1": a deployed copy
    keeps the dev tools (the Versions drawer for any rank) whatever its version.
    The repo copy is never modified.

    The glass material is the embedded LibGlass-1.0. The packager fetches it
    into Libs\LibGlass-1.0 (.pkgmeta externals); for a dev copy this script
    hands that job to the LibGlass checkout's own deploy.ps1, which checks the
    checkout, copies only the shipped files and prints its commit. The checkout
    is $env:LIBGLASS, else ..\LibGlass. (GlassMail's deploy, without a probe.)

    Usage:
        pwsh Tools/deploy.ps1               # Parse Partout
        pwsh Tools/deploy.ps1 -Probe        # ...and PartoutProbe
        pwsh Tools/deploy.ps1 -ProbeOnly    # just PartoutProbe
        pwsh Tools/deploy.ps1 -Version 0.2.0   # a test version, for the version check
        pwsh Tools/deploy.ps1 -AddOnsPath "D:\...\_forever_\Interface\AddOns"

    PartoutProbe is a ForeverProbe module, so -Probe and -ProbeOnly deploy the
    ForeverProbe checkout first ($env:FOREVERPROBE, else ..\ForeverProbe).
#>

param(
    [string]$AddOnsPath = "C:\Program Files (x86)\World of Warcraft\_forever_\Interface\AddOns",
    [switch]$Probe,
    [switch]$ProbeOnly,
    [string]$Version = "dev"
)

$ErrorActionPreference = "Stop"
$RepoRoot = Split-Path -Parent $PSScriptRoot
if (-not (Test-Path $AddOnsPath)) { Write-Error "AddOns path not found: $AddOnsPath"; exit 1 }
# What Version.lua parses: an optional v, numbers, an optional -alphaN/-betaN.
if ($Version -ne "dev" -and $Version -notmatch '^v?\d+(\.\d+)*(-(alpha|beta)\d+)?$') {
    Write-Error "-Version must look like 0.2.0, v0.2.0 or 0.2.0-beta1 (got '$Version')"; exit 1
}

. (Join-Path $PSScriptRoot "LibGlassPin.ps1")
$LibGlass = if ($env:LIBGLASS) { $env:LIBGLASS } else { Join-Path (Split-Path -Parent $RepoRoot) "LibGlass" }
$ForeverProbe = if ($env:FOREVERPROBE) { $env:FOREVERPROBE } else { Join-Path (Split-Path -Parent $RepoRoot) "ForeverProbe" }

function Deploy-Probe {
    # The host first: PartoutProbe has ## Dependencies: ForeverProbe, so without
    # it the client loads no PartoutProbe at all.
    if (-not (Test-Path -LiteralPath (Join-Path $ForeverProbe "Tools\deploy.ps1"))) {
        Write-Error "ForeverProbe checkout not found at $ForeverProbe (clone github.com/Spotnick2/ForeverProbe there, or set `$env:FOREVERPROBE)"
        exit 1
    }
    & pwsh -NoProfile -File (Join-Path $ForeverProbe "Tools\deploy.ps1") -AddOnsPath $AddOnsPath
    if ($LASTEXITCODE -ne 0) { Write-Error "ForeverProbe deploy refused; PartoutProbe was not touched"; exit 1 }
    $dest = Join-Path $AddOnsPath "PartoutProbe"
    Write-Host "Deploying PartoutProbe -> $dest" -ForegroundColor Cyan
    New-Item -ItemType Directory -Force -Path $dest | Out-Null
    Get-ChildItem -LiteralPath (Join-Path $RepoRoot "Tools\PartoutProbe") -File | ForEach-Object {
        Copy-Item -LiteralPath $_.FullName -Destination (Join-Path $dest $_.Name) -Force
        Write-Host "  $($_.Name)"
    }
}

if ($ProbeOnly) {
    Deploy-Probe
    Write-Host ""
    Write-Host "In game:  /reload, then /fp partout (commands) or /fp steps partout owner" -ForegroundColor Green
    exit 0
}

$dest = Join-Path $AddOnsPath "ParsePartout"
if (-not (Test-Path -LiteralPath (Join-Path $LibGlass "Tools\deploy.ps1"))) {
    Write-Error "LibGlass checkout not found at $LibGlass (clone github.com/Spotnick2/LibGlass there, or set `$env:LIBGLASS)"
    exit 1
}
Write-LibGlassPinStatus $RepoRoot $LibGlass "this deploy tests a library the release won't ship"
# The library first: its deploy checks the checkout and may refuse, and a
# refusal must leave the deployed addon as it was.
& pwsh -NoProfile -File (Join-Path $LibGlass "Tools\deploy.ps1") -Addon ParsePartout -AddOnsPath $AddOnsPath
if ($LASTEXITCODE -ne 0) { Write-Error "LibGlass deploy refused; ParsePartout was not touched"; exit 1 }

Write-Host "Deploying ParsePartout -> $dest" -ForegroundColor Cyan
New-Item -ItemType Directory -Force -Path $dest | Out-Null
# The TOC is the list of what ships (subfolders included).
$lua = @(Get-Content -LiteralPath (Join-Path $RepoRoot "ParsePartout.toc") | ForEach-Object { $_.Trim() } |
    Where-Object { $_ -notmatch "^#" -and $_ -match "[.]lua$" })
# Our own textures ship too (Media\*.tga).
$media = @(Get-ChildItem -LiteralPath (Join-Path $RepoRoot "Media") -Filter *.tga -File -ErrorAction SilentlyContinue |
    ForEach-Object { "Media\" + $_.Name })
$files = @("ParsePartout.toc", "LICENSE") + $lua + $media
foreach ($f in $files) {
    $src = Join-Path $RepoRoot $f
    $to = Join-Path $dest $f
    New-Item -ItemType Directory -Force -Path (Split-Path -Parent $to) | Out-Null
    if ($f -like "*.toc") {
        $toc = (Get-Content -LiteralPath $src -Raw) -replace '## Version: @project-version@', "## Version: $Version"
        $toc = $toc -replace '(## Version: [^\r\n]*)(\r?\n)', '$1$2## X-Dev: 1$2'
        Set-Content -LiteralPath $to -Value $toc -NoNewline
    } else {
        Copy-Item -LiteralPath $src -Destination $to -Force
    }
    Write-Host "  $f"
}
# A file removed from the repo must not linger where the client finds it.
$keep = $files | ForEach-Object { $_.Replace("/", "\") }
Get-ChildItem -LiteralPath $dest -File -Recurse | Where-Object { $_.FullName -notlike (Join-Path $dest "Libs\*") } |
    ForEach-Object {
        $rel = $_.FullName.Substring($dest.Length + 1)
        if ($keep -notcontains $rel) {
            Write-Host "  removing stale $rel" -ForegroundColor DarkYellow
            Remove-Item -LiteralPath $_.FullName -Force
        }
    }

if ($Probe) { Deploy-Probe }

Write-Host ""
Write-Host "Deployed as version $Version (X-Dev: 1)." -ForegroundColor Cyan
Write-Host "/reload is enough, a brand-new addon folder included; restart the client only for new textures." -ForegroundColor Yellow
Write-Host "In game:  /console scriptErrors 1   then   /pp   (/pp aide for the commands)" -ForegroundColor Green
if ($Probe) { Write-Host "Probe:    /fp partout (commands), /fp steps partout owner (the procedure)" -ForegroundColor Green }

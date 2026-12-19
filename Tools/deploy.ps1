<#
    deploy.ps1 - Copy Parse Partout into the Forever AddOns folder.

    The repo keeps "## Version: @project-version@" for the packager; the deployed
    copy gets "dev", or the -Version given, and "## X-Dev: 1": a deployed copy
    keeps the dev tools (the Versions drawer for any rank) whatever its version.
    The repo copy is never modified.

    The glass material is the embedded LibGlass-1.0. The packager fetches it
    into Libs\LibGlass-1.0 (.pkgmeta externals); for a dev copy this script
    hands that job to the LibGlass checkout's own deploy.ps1, which checks the
    checkout, copies only the shipped files and prints its commit.
    (GlassMail's deploy, without a probe.)

    The recipe data is the embedded LibForeverRecipes-1.0 (#8), fetched the same
    way by the packager. For a dev copy this script copies what its XML loads,
    the XML and its LICENSE from the checkout.

    Which checkouts (#101): each library at its .pkgmeta pin, what the release
    ships. The shared Use-LibAt.ps1 -Pin -KeepSet -PassThru makes clean cached
    copies at the pins (References\Tools; wow-dev-tools#79, #131), prints each
    one's commit and returns their paths, setting no variable (#103). A
    variable already set wins: $env:LIBGLASS, $env:LIBFOREVERRECIPES,
    so Use-LibAt.ps1 -Lib LibGlass -PR <n> -Deploy deploys that pull request.
    If a pin can't be resolved (no network for a pin not cached yet), nothing
    is deployed. -SiblingLibs skips the pins, to try local library work: each
    library is then its variable, else the sibling checkout (..\LibGlass,
    ..\LibForeverRecipes), on whatever branch it is.

    Usage:
        pwsh Tools/deploy.ps1               # Parse Partout
        pwsh Tools/deploy.ps1 -SiblingLibs  # ...with ..\LibGlass and ..\LibForeverRecipes as they are
        pwsh Tools/deploy.ps1 -Probe        # ...and PartoutProbe
        pwsh Tools/deploy.ps1 -ProbeOnly    # just PartoutProbe
        pwsh Tools/deploy.ps1 -Version 0.2.0   # a test version, for the version check
        pwsh Tools/deploy.ps1 -AddOnsPath "D:\...\_forever_\Interface\AddOns"
        pwsh Tools/deploy.ps1 -ProbeOnly -Pack <dir>\ParsePartout_Armory   # ...and an Armory pack (#36)
        pwsh Tools/deploy.ps1 -RemovePack   # take the Armory pack out of AddOns, nothing else

    The plugins are their own load-on-demand addons: Plugins\CoreLead goes to
    AddOns\ParsePartout_CoreLead (#107, docs/CORE-INVITE.md section 2) and
    Plugins\ItemNames to AddOns\ParsePartout_ItemNames (#151, docs/ITEM-NAMES.md)
    and Plugins\Raid to AddOns\ParsePartout_Raid (#194, docs/RAID-HELPERS.md),
    what the packager's move-folders does, each TOC stamped like ours, its
    files the ones its TOC lists. Plugins\ never goes into AddOns\ParsePartout.

    -Pack copies a built Armory pack folder (docs/ARMORY.md; today the probe's
    dummy, Tools\PartoutProbe\dummy_pack.py) to AddOns\ParsePartout_Armory,
    whole, removing what the folder no longer has. It refuses a folder whose
    TOC isn't ParsePartout_Armory.toc. -RemovePack deletes that AddOns folder:
    the pack is a separate addon, so Remove-Probe.ps1 doesn't take it out.

    PartoutProbe is a ForeverProbe module: -Probe and -ProbeOnly hand it to the
    ForeverProbe checkout's deploy.ps1 -Module ($env:FOREVERPROBE, else
    ..\ForeverProbe), which deploys the host, then checks the module (its TOC's
    dependency, its files, luac -p), lints its globals, stamps its TOC
    (X-FP-Commit, X-FP-Deployed) and copies only the files it lists. A refusal
    copies nothing, the host included.
#>

param(
    [string]$AddOnsPath = "C:\Program Files (x86)\World of Warcraft\_forever_\Interface\AddOns",
    [switch]$Probe,
    [switch]$ProbeOnly,
    [string]$Pack,
    [switch]$RemovePack,
    [switch]$SiblingLibs,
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

# The libraries at their .pkgmeta pins (#101), before any library path is read.
# -PassThru (#103) returns the copies, a set variable's path included, and sets
# nothing: the caller's session is left as it was, even for a deploy run with &.
$LibGlass = $null
$LibRecipes = $null
if (-not ($SiblingLibs -or $ProbeOnly -or $RemovePack)) {
    $useLibAt = "C:\Projects\WoW\References\Tools\Use-LibAt.ps1"
    Write-Host "Libraries at their .pkgmeta pins (-SiblingLibs for the sibling checkouts):" -ForegroundColor Cyan
    $libs = $null
    try {
        $libs = & $useLibAt -Repo $RepoRoot -Pin -KeepSet -PassThru
        if ($LASTEXITCODE -ne 0 -or $libs -isnot [System.Collections.IDictionary]) { $libs = $null }
    } catch {
        Write-Host $_.Exception.Message -ForegroundColor Red
    }
    if ($libs) { $LibGlass = $libs["LIBGLASS"]; $LibRecipes = $libs["LIBFOREVERRECIPES"] }
    if (-not ($LibGlass -and $LibRecipes)) {
        Write-Error "the libraries' pins could not be resolved by $useLibAt; nothing was deployed (-SiblingLibs deploys the sibling checkouts)"
        exit 1
    }
}

if (-not $LibGlass) { $LibGlass = if ($env:LIBGLASS) { $env:LIBGLASS } else { Join-Path (Split-Path -Parent $RepoRoot) "LibGlass" } }
if (-not $LibRecipes) { $LibRecipes = if ($env:LIBFOREVERRECIPES) { $env:LIBFOREVERRECIPES } else { Join-Path (Split-Path -Parent $RepoRoot) "LibForeverRecipes" } }
$ForeverProbe = if ($env:FOREVERPROBE) { $env:FOREVERPROBE } else { Join-Path (Split-Path -Parent $RepoRoot) "ForeverProbe" }

function Deploy-Probe {
    # The host and the module in one call (ForeverProbe #47): PartoutProbe has
    # ## Dependencies: ForeverProbe, so without the host the client loads no
    # PartoutProbe at all.
    $fpDeploy = Join-Path $ForeverProbe "Tools\deploy.ps1"
    if (-not (Test-Path -LiteralPath $fpDeploy)) {
        Write-Error "ForeverProbe checkout not found at $ForeverProbe (clone github.com/Spotnick2/ForeverProbe there, or set `$env:FOREVERPROBE)"
        exit 1
    }
    # A checkout from before ForeverProbe #47 takes -Module as a stray argument,
    # deploys only the host and exits 0: refuse it (Codex, #39; the shared
    # References\Tools\Deploy-Probe.ps1 has the same guard).
    $fpParams = (Get-Command -Name $fpDeploy -ErrorAction SilentlyContinue).Parameters
    if (-not $fpParams -or -not $fpParams.ContainsKey('Module')) {
        Write-Error "$fpDeploy has no -Module (ForeverProbe #47): pull $ForeverProbe"
        exit 1
    }
    & pwsh -NoProfile -File $fpDeploy -AddOnsPath $AddOnsPath -Module (Join-Path $RepoRoot "Tools\PartoutProbe")
    if ($LASTEXITCODE -ne 0) { Write-Error "probe deploy refused"; exit 1 }
}

# The Armory pack (#36): a separate addon, copied whole from a built folder.
$PackName = "ParsePartout_Armory"
$PackTo = Join-Path (Resolve-Path -LiteralPath $AddOnsPath).ProviderPath.TrimEnd('\') $PackName
# Checked before anything is deployed: a source that is (or is inside, or holds)
# the installed pack would be deleted before it is copied.
if ($Pack) {
    if (-not (Test-Path -LiteralPath (Join-Path $Pack "$PackName.toc"))) {
        Write-Error "-Pack: no $PackName.toc in $Pack"; exit 1
    }
    $from = (Resolve-Path -LiteralPath $Pack).ProviderPath.TrimEnd('\')
    $a, $b = "$from\".ToLowerInvariant(), "$PackTo\".ToLowerInvariant()
    if ($a.StartsWith($b) -or $b.StartsWith($a)) {
        Write-Error "-Pack: $from overlaps the installed pack $PackTo; build the pack elsewhere"; exit 1
    }
}
function Deploy-Pack {
    if (-not $Pack) { return }
    $to = $PackTo
    Write-Host "Deploying $PackName -> $to" -ForegroundColor Cyan
    if (Test-Path -LiteralPath $to) { Remove-Item -LiteralPath $to -Recurse -Force }
    Copy-Item -LiteralPath $Pack -Destination $to -Recurse -Force
    Get-ChildItem -LiteralPath $to -File -Recurse | ForEach-Object { Write-Host "  $($_.FullName.Substring($to.Length + 1))" }
}

if ($RemovePack) {
    $to = $PackTo
    if (Test-Path -LiteralPath $to) {
        Remove-Item -LiteralPath $to -Recurse -Force
        Write-Host "Removed $to" -ForegroundColor Cyan
    } else {
        Write-Host "No $PackName in $AddOnsPath" -ForegroundColor DarkYellow
    }
    exit 0
}

if ($ProbeOnly) {
    Deploy-Probe
    Deploy-Pack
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

# LibForeverRecipes-1.0 (#8): what its XML loads, the XML and LICENSE, and
# nothing else, into Libs\LibForeverRecipes-1.0 (emptied first). Every file
# is checked here, before LibGlass's deploy (the first change to AddOns), so
# a missing checkout or file leaves the installed addon as it was.
function Get-RecipesFiles {
    $xml = Join-Path $LibRecipes "LibForeverRecipes-1.0.xml"
    if (-not (Test-Path -LiteralPath $xml -PathType Leaf)) {
        Write-Error "LibForeverRecipes checkout not found at $LibRecipes (clone github.com/Spotnick2/LibForeverRecipes there, or set `$env:LIBFOREVERRECIPES); nothing was deployed"
        exit 1
    }
    $text = (Get-Content -LiteralPath $xml -Raw) -replace '(?s)<!--.*?-->', ''
    $scripts = @([regex]::Matches($text, '<Script\s+file="([^"]+)"') | ForEach-Object { $_.Groups[1].Value })
    if ($scripts.Count -eq 0) { Write-Error "LibForeverRecipes-1.0.xml at $LibRecipes loads no script; nothing was deployed"; exit 1 }
    $files = @("LibForeverRecipes-1.0.xml", "LICENSE") + $scripts
    foreach ($f in $files) {
        if (-not (Test-Path -LiteralPath (Join-Path $LibRecipes $f) -PathType Leaf)) {
            Write-Error "LibForeverRecipes at $LibRecipes is missing $f; nothing was deployed"; exit 1
        }
    }
    return $files
}
function Deploy-Recipes($files) {
    $to = Join-Path $dest "Libs\LibForeverRecipes-1.0"
    if (Test-Path -LiteralPath $to) { Remove-Item -LiteralPath $to -Recurse -Force }
    foreach ($f in $files) {
        $out = Join-Path $to $f
        New-Item -ItemType Directory -Force -Path (Split-Path -Parent $out) | Out-Null
        Copy-Item -LiteralPath (Join-Path $LibRecipes $f) -Destination $out -Force
    }
    $head = (git -C $LibRecipes rev-parse --short HEAD 2>$null)
    Write-Host "  Libs\LibForeverRecipes-1.0 ($($files.Count - 2) scripts, $head)"
}
$recipesFiles = Get-RecipesFiles
Write-LibGlassPinStatus $RepoRoot $LibRecipes "this deploy tests a library the release won't ship" "Libs/LibForeverRecipes-1.0"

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
# Bindings.xml isn't in the TOC: the client finds it in the folder by name (#239).
$files = @("ParsePartout.toc", "Bindings.xml", "LICENSE") + $lua + $media

# Copies $files from $from to $to (a TOC stamped with the version and X-Dev),
# then removes what $to holds that $files doesn't (outside $to\Libs): a file
# removed from the repo must not linger where the client finds it.
function Copy-AddOn($from, $to, $files) {
    New-Item -ItemType Directory -Force -Path $to | Out-Null
    foreach ($f in $files) {
        $src = Join-Path $from $f
        $out = Join-Path $to $f
        New-Item -ItemType Directory -Force -Path (Split-Path -Parent $out) | Out-Null
        if ($f -like "*.toc") {
            $toc = (Get-Content -LiteralPath $src -Raw) -replace '## Version: @project-version@', "## Version: $Version"
            $toc = $toc -replace '(## Version: [^\r\n]*)(\r?\n)', '$1$2## X-Dev: 1$2'
            Set-Content -LiteralPath $out -Value $toc -NoNewline
        } else {
            Copy-Item -LiteralPath $src -Destination $out -Force
        }
        Write-Host "  $f"
    }
    $keep = $files | ForEach-Object { $_.Replace("/", "\") }
    Get-ChildItem -LiteralPath $to -File -Recurse | Where-Object { $_.FullName -notlike (Join-Path $to "Libs\*") } |
        ForEach-Object {
            $rel = $_.FullName.Substring($to.Length + 1)
            if ($keep -notcontains $rel) {
                Write-Host "  removing stale $rel" -ForegroundColor DarkYellow
                Remove-Item -LiteralPath $_.FullName -Force
            }
        }
}
Copy-AddOn $RepoRoot $dest $files

# The load-on-demand plugins, each its TOC and the Lua it lists, nothing else:
# the core leads' (#107), the item names (#151, docs/ITEM-NAMES.md section 5)
# and the raid and dungeon helpers (#194, docs/RAID-HELPERS.md section 3).
$plugins = @(
    @{ Source = "Plugins\CoreLead";  Name = "ParsePartout_CoreLead" },
    @{ Source = "Plugins\ItemNames"; Name = "ParsePartout_ItemNames" },
    @{ Source = "Plugins\Raid";      Name = "ParsePartout_Raid" }
)
foreach ($plugin in $plugins) {
    $pluginName = $plugin.Name
    $pluginSrc = Join-Path $RepoRoot $plugin.Source
    $pluginLua = @(Get-Content -LiteralPath (Join-Path $pluginSrc "$pluginName.toc") | ForEach-Object { $_.Trim() } |
        Where-Object { $_ -notmatch "^#" -and $_ -match "[.]lua$" })
    Write-Host "Deploying $pluginName -> $(Join-Path $AddOnsPath $pluginName)" -ForegroundColor Cyan
    Copy-AddOn $pluginSrc (Join-Path $AddOnsPath $pluginName) (@("$pluginName.toc") + $pluginLua)
}

Deploy-Recipes $recipesFiles

if ($Probe) { Deploy-Probe }
Deploy-Pack

Write-Host ""
Write-Host "Deployed as version $Version (X-Dev: 1)." -ForegroundColor Cyan
Write-Host "Then /reload: it loads everything a deploy brings, new textures and TOC changes included." -ForegroundColor Yellow
Write-Host "In game:  /console scriptErrors 1   then   /pp   (/pp aide for the commands)" -ForegroundColor Green
if ($Probe) { Write-Host "Probe:    /fp partout (commands), /fp steps partout owner (the procedure)" -ForegroundColor Green }

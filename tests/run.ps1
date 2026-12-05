<#
    run.ps1 - Syntax-check the addon and run every tests\test_*.lua under
    Lua 5.1, through WowTestKit's runner at the commit tests\kit.pin names
    (its README).

    Usage:
        pwsh tests/run.ps1
        pwsh tests/run.ps1 -Lua "C:\path\to\lua5.1.exe"
        pwsh tests/run.ps1 -KitDev        # the ..\WowTestKit working copy instead of the pin
#>

param(
    [string]$Lua = "C:\Program Files (x86)\Lua\5.1\lua.exe",
    [switch]$KitDev
)

$ErrorActionPreference = "Stop"
$RepoRoot = Split-Path -Parent $PSScriptRoot

# The tests load the LibGlass checkout as it is; CI loads the .pkgmeta pin.
$libGlass = if ($env:LIBGLASS) { $env:LIBGLASS } else { Join-Path (Split-Path -Parent $RepoRoot) "LibGlass" }
. (Join-Path $RepoRoot "Tools\LibGlassPin.ps1")
if (Test-Path -LiteralPath $libGlass) { Write-LibGlassPinStatus $RepoRoot $libGlass "CI tests the pin" }
$libRecipes = if ($env:LIBFOREVERRECIPES) { $env:LIBFOREVERRECIPES } else { Join-Path (Split-Path -Parent $RepoRoot) "LibForeverRecipes" }
if (Test-Path -LiteralPath $libRecipes) { Write-LibGlassPinStatus $RepoRoot $libRecipes "CI tests the pin" "Libs/LibForeverRecipes-1.0" }

. (Join-Path $PSScriptRoot "kit.ps1")
$kit = Get-WowTestKit -RepoRoot $RepoRoot -KitDev:$KitDev

# The TOC's files are syntax-checked by the kit (the TOC is the list, so a new
# file cannot go unchecked); the probe's are ours. The embedded library is
# checked in its own repo.
$probe = @(Get-Content (Join-Path $RepoRoot "Tools\PartoutProbe\PartoutProbe.toc") | ForEach-Object { $_.Trim() } |
    Where-Object { $_ -notmatch "^#" -and $_ -match "[.]lua$" } | ForEach-Object { "Tools\PartoutProbe\$_" })
& (Join-Path $kit "scripts\run.ps1") -RepoRoot $RepoRoot -Toc "ParsePartout.toc" -Extra $probe -Lua $Lua
$luaExit = $LASTEXITCODE

# The Armory pack's builder (#36): Python, when it is here (with Pillow).
$python = Get-Command python -ErrorAction SilentlyContinue
if ($python) {
    $env:PARSEPARTOUT_LUA = $Lua
    & $python.Source -m unittest discover -s (Join-Path $RepoRoot "Tools\tests")
    if ($LASTEXITCODE -ne 0 -and $luaExit -eq 0) { $luaExit = $LASTEXITCODE }
} else {
    Write-Host "Python not found: the pack builder's tests (Tools\tests) are skipped" -ForegroundColor Yellow
}
exit $luaExit

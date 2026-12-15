# Copies GoldMaster into WoW: Forever. Run: powershell -ExecutionPolicy Bypass -File tools\install.ps1
param([string]$WowDir = "C:\SPEL\World of Warcraft\_forever_")
$src = Join-Path $PSScriptRoot "..\GoldMaster"
$dst = Join-Path $WowDir "Interface\AddOns\GoldMaster"
if (-not (Test-Path (Join-Path $WowDir "Interface\AddOns"))) { Write-Error "No Interface\AddOns folder in $WowDir"; exit 1 }
if (Test-Path $dst) { Remove-Item -Recurse -Force $dst }
Copy-Item -Recurse $src $dst
Write-Host "GoldMaster installed in $dst. Type /reload in game (or restart the game)."

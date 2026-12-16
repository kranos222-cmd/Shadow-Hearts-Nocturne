# Build a private Android Covenant module from the original Nocturne preparation pipeline.
param(
 [Parameter(Mandatory=$true)][string]$Disc1,
 [Parameter(Mandatory=$true)][string]$Disc2,
 [Parameter(Mandatory=$true)][string]$Ndk,
 [Parameter(Mandatory=$true)][string]$WindowsRoot
)
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot -Parent
$work = Join-Path $root 'build/android-covenant-private'
$gen = Join-Path $work 'generated'
$game = Join-Path $work 'game'
New-Item -ItemType Directory -Force $gen,$game | Out-Null
$ee = Join-Path $WindowsRoot 'build/tools/eerecomp.exe'
$vu = Join-Path $WindowsRoot 'build/tools/vurecomp.exe'
if (!(Test-Path $ee)) { throw 'Run the original Nocturne Windows Covenant setup first to build the original translator tools.' }
function Run([string]$exe, [string[]]$arguments) {
 & $exe @arguments
 if ($LASTEXITCODE -ne 0) { throw "$exe failed: $LASTEXITCODE" }
}
$old = Join-Path $WindowsRoot 'games/sh2-covenant'
foreach ($name in @('entries.txt','vu0','vu1')) {
 $from = Join-Path $old $name
 if (Test-Path $from) { Copy-Item $from $game -Recurse -Force }
}
Run 'python' @((Join-Path $root 'scripts/sh2_prepare_overlays.py'),$game,$Disc1,$Disc2)
$elf = Join-Path $game 'disc/SLUS_210.41'
if (!(Test-Path $elf)) { throw 'Expected USA Covenant disc 1 (SLUS_210.41).' }
Run $ee @($elf,'--entries',(Join-Path $game 'entries.txt'),'--overlays',(Join-Path $game 'overlays'),'--out',$gen)
foreach ($name in @('vu0','vu1')) { New-Item -ItemType Directory -Force (Join-Path $game $name) | Out-Null }
if (@(Get-ChildItem (Join-Path $game 'vu0'),(Join-Path $game 'vu1') -Filter '*.bin').Count -gt 0) {
 Run $vu @((Join-Path $game 'vu1'),$gen,'--vu0-dir',(Join-Path $game 'vu0'))
}
$clang = Join-Path $Ndk 'toolchains/llvm/prebuilt/windows-x86_64/bin/clang++.exe'
$obj = Join-Path $work 'objects'
New-Item -ItemType Directory -Force $obj | Out-Null
$objects = @()
$files = @(Get-ChildItem $gen -Filter '*.cpp') + @(Get-Item (Join-Path $root 'host/ps2_game_dll.cpp'))
foreach ($file in $files) {
 $o = Join-Path $obj ($file.BaseName + '.o')
 Run $clang @('--target=aarch64-linux-android33','-std=c++20','-O2','-fPIC','-DPS2_LIVE_EE=1',"-I$gen","-I$root/runtime/include",'-c',$file.FullName,'-o',$o)
 $objects += $o
}
$rsp = Join-Path $work 'objects.rsp'
$objects | ForEach-Object { '"' + ($_ -replace '\\','/') + '"' } | Set-Content -Encoding ascii $rsp
$out = Join-Path $work 'game.so'
Run $clang @('--target=aarch64-linux-android33','-shared','-Wl,--no-undefined','-o',$out,"@$rsp")
Write-Host "Private Android module: $out"
Write-Host 'Do not upload the generated module or game-derived files.'

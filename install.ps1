# Installs or removes the MatrixTwin ControlCAN.dll in a CANpro install.
#
#   powershell -ExecutionPolicy Bypass -File install.ps1
#   powershell -ExecutionPolicy Bypass -File install.ps1 -CanProDir "C:\Program Files (x86)\CANPro"
#   powershell -ExecutionPolicy Bypass -File install.ps1 -Uninstall
#
# The original ZLG driver is moved, never deleted: first to ControlCAN.hardware.dll
# (the shim calls it for the real adapter), and back on -Uninstall.
param(
    [string]$CanProDir = "D:\Program Files (x86)\CANPro",
    [switch]$Uninstall,
    [switch]$Verify
)

$ErrorActionPreference = "Stop"
$root = Split-Path -Parent $MyInvocation.MyCommand.Path
$bin = Join-Path $root "bin"
$vendorInRepo = Join-Path $root "vendor\ControlCAN.hardware.dll"

$exe = Join-Path $CanProDir "CANPro.exe"
if (-not (Test-Path $exe)) {
    throw "CANPro.exe not found in '$CanProDir'. Pass -CanProDir explicitly."
}

function Stop-CanPro {
    $running = Get-Process CANPro -ErrorAction SilentlyContinue
    if ($running) {
        Write-Host "closing CANpro..."
        $running | ForEach-Object { Stop-Process -Id $_.Id -Force }
        Start-Sleep -Seconds 2
    }
}

function Copy-WithRetry($source, $target) {
    for ($i = 0; $i -lt 10; $i++) {
        try {
            Copy-Item $source $target -Force
            return
        } catch [System.IO.IOException] {
            Start-Sleep -Milliseconds 500
        }
    }
    throw "cannot write '$target' - is CANpro still running?"
}

$shim = Join-Path $bin "ControlCAN.dll"
$target = Join-Path $CanProDir "ControlCAN.dll"
$vendor = Join-Path $CanProDir "ControlCAN.hardware.dll"
$cantype = Join-Path $CanProDir "cantype.ini"
$cantypeBackup = Join-Path $CanProDir "cantype.ini.orig"

if ($Uninstall) {
    Stop-CanPro
    if (Test-Path $vendor) {
        Move-Item $vendor $target -Force
        Write-Host "vendor driver restored as ControlCAN.dll"
    } else {
        Write-Host "no ControlCAN.hardware.dll - nothing to restore"
    }
    if (Test-Path $cantypeBackup) {
        Move-Item $cantypeBackup $cantype -Force
        Write-Host "cantype.ini restored"
    }
    foreach ($f in @("ControlCAN.ini", "address.txt", "shim_probe.exe")) {
        $p = Join-Path $CanProDir $f
        if (Test-Path $p) { Remove-Item $p -Force }
    }
    Write-Host "uninstalled."
    return
}

Stop-CanPro

if (-not (Test-Path $vendor)) {
    $same = (Get-FileHash $target -Algorithm SHA256).Hash -eq (Get-FileHash $shim -Algorithm SHA256).Hash
    if ($same) {
        Write-Host "ControlCAN.dll is already the shim, vendor driver missing."
        Write-Host "Restoring it from 'vendor' in this repo."
        if (-not (Test-Path $vendorInRepo)) { throw "vendor/ControlCAN.hardware.dll is missing" }
        Copy-WithRetry $vendorInRepo $vendor
    } else {
        Move-Item $target $vendor -Force
        Write-Host "shop driver saved as ControlCAN.hardware.dll"
    }
}

Copy-WithRetry $shim $target
# Both settings files are edited by hand on site: never overwrite them.
foreach ($f in @("ControlCAN.ini", "address.txt")) {
    $dest = Join-Path $CanProDir $f
    if (-not (Test-Path $dest)) {
        Copy-WithRetry (Join-Path $bin $f) $dest
        Write-Host "$f created"
    } else {
        Write-Host "$f kept as is"
    }
}
Copy-WithRetry (Join-Path $bin "shim_probe.exe") (Join-Path $CanProDir "shim_probe.exe")
if (-not (Test-Path $cantypeBackup)) {
    Copy-Item $cantype $cantypeBackup -Force
}
Copy-WithRetry (Join-Path $bin "cantype.ini") $cantype

$ini = Join-Path $CanProDir "ControlCAN.ini"
$address = (Select-String -Path $ini -Pattern '^address=').Line
$addressFile = Join-Path $CanProDir "address.txt"
$override = (Get-Content $addressFile | Where-Object { $_ -match '^\s*[^;#]' } | Select-Object -First 1)
Write-Host ""
Write-Host "installed into $CanProDir"
Write-Host "  ControlCAN.dll           shim (vendor driver in ControlCAN.hardware.dll)"
Write-Host "  ControlCAN.ini           $address"
Write-Host "  address.txt              $(if ($override) { "overrides it: $override" } else { "empty, so the ini value is used" })"
Write-Host "  cantype.ini              Virtual bus (socketcand) / CANAnalyst-II (USB)"
Write-Host ""
Write-Host "Start CANpro > Start System > Open Device, Index 0, 250kbps."
Write-Host "Change the address in address.txt, then Stop System / Start System again."
Write-Host "Undo: install.ps1 -Uninstall"

if ($Verify) {
    Write-Host ""
    & (Join-Path $CanProDir "shim_probe.exe") $target
}

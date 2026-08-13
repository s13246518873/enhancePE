<#
.SYNOPSIS
    RS Group PE Deployment Tool – Create Bootable USB (USB only)
.DESCRIPTION
    V3.8 – Fixed USB selection validation, stable disk detection.
.NOTES
    Requires administrator privileges.
#>

# 用户配置
$Script:ESD_Source = "\\127.0.0.1\test\Win11_25h2_26200.9168_CN_JP_TW_EN_TH.esd"

# 基础设置
$ErrorActionPreference = "SilentlyContinue"
$Script:ZipUrl = "https://gitee.com/martinshen1990/enhanced-pe-for-rs/repository/archive/master.zip"
$Script:MinSizeMB = 100
$Script:DriverSubDirs = @(
    "Dell_Pro_13_Plus_PB13250",
    "Dell_Pro_14_Plus_PB14250",
    "Latitude_7320",
    "Latitude_7330",
    "Latitude_7340",
    "Latitude_7350"
)

function Show-Header {
    Clear-Host
    Write-Host ""
    Write-Host "===============================================================================" -ForegroundColor Cyan
    Write-Host "RS Group PE Creator V3.8 (USB Only)"
    Write-Host "===============================================================================" -ForegroundColor Cyan
    Write-Host ""
}

function Test-Admin {
    $currentUser = [Security.Principal.WindowsIdentity]::GetCurrent()
    $principal = New-Object Security.Principal.WindowsPrincipal($currentUser)
    return $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
}

function Get-FreeDriveLetters {
    $used = Get-PSDrive -PSProvider FileSystem | ForEach-Object { $_.Name }
    $letters = @()
    for ($i = 68; $i -le 90; $i++) {
        $c = [char]$i
        if ($used -notcontains $c) {
            $letters += "$c`:"
            if ($letters.Count -eq 2) { break }
        }
    }
    if ($letters.Count -lt 2) { throw "Not enough free drive letters (need two)." }
    return $letters
}

function Get-UsbDisks {
    try { @(Get-Disk | Where-Object { $_.BusType -eq "USB" -and $_.Size -gt 1GB }) } catch { @() }
}

function Invoke-DiskPart {
    param([string]$ScriptContent)
    $dpFile = "$env:TEMP\diskpart_$(Get-Random).txt"
    $ScriptContent | Out-File -FilePath $dpFile -Encoding ASCII
    try {
        $process = Start-Process -FilePath "diskpart.exe" -ArgumentList "/s $dpFile" -Wait -PassThru -NoNewWindow
        return $process.ExitCode
    } finally {
        Remove-Item -Path $dpFile -Force -ErrorAction SilentlyContinue
    }
}

function Download-PE {
    param([string]$Url, [string]$OutFile, [int]$MinSizeMB)
    Write-Host "Downloading ZIP package (progress shown)..." -ForegroundColor Yellow
    & curl.exe -L -o "$OutFile" "$Url"
    if ($LASTEXITCODE -ne 0) {
        Write-Host "curl download failed, error code $LASTEXITCODE" -ForegroundColor Red
        return $false
    }
    if (Test-Path $OutFile) {
        $size = (Get-Item $OutFile).Length / 1MB
        if ($size -lt $MinSizeMB) {
            Write-Host "Downloaded file is too small ($([math]::Round($size,2)) MB)" -ForegroundColor Red
            Remove-Item $OutFile -Force
            return $false
        }
        Write-Host "Download complete, size $([math]::Round($size,2)) MB" -ForegroundColor Green
        return $true
    }
    return $false
}

function Merge-BootWim {
    param([string]$SourceRoot)
    $7zExe = Join-Path $SourceRoot "bin\7z.exe"
    $sourcesDir = Join-Path $SourceRoot "sources"
    $firstPart = Join-Path $sourcesDir "boot.7z.001"
    if (-not (Test-Path $firstPart)) {
        Write-Host "Split files not found, already merged." -ForegroundColor Yellow
        return $true
    }
    Write-Host "Merging boot.wim using 7z..." -ForegroundColor Cyan
    $arguments = "x `"$firstPart`" -o`"$sourcesDir`" -y"
    $process = Start-Process -FilePath $7zExe -ArgumentList $arguments -Wait -PassThru -NoNewWindow
    if ($process.ExitCode -ne 0) {
        Write-Host "7z merge failed." -ForegroundColor Red
        return $false
    }
    Remove-Item -Path (Join-Path $sourcesDir "boot.7z.*") -Force
    Write-Host "boot.wim merged." -ForegroundColor Green
    return $true
}

function Create-DriverDirs {
    param([string]$BasePath)
    $drvRoot = Join-Path $BasePath "Drivers"
    New-Item -ItemType Directory -Path $drvRoot -Force | Out-Null
    foreach ($sub in $Script:DriverSubDirs) {
        New-Item -ItemType Directory -Path (Join-Path $drvRoot $sub) -Force | Out-Null
    }
    Write-Host "Driver directories created: $drvRoot" -ForegroundColor Green
    return $drvRoot
}

function Copy-PEToUSB {
    param([string]$SourceRoot, [string]$DestDrive)
    Write-Host "Copying PE files using Robocopy..." -ForegroundColor Cyan
    $src = $SourceRoot.TrimEnd('\') + '\'
    $dst = $DestDrive.TrimEnd('\') + '\'
    & robocopy $src $dst /E /COPY:DAT /XD Drivers /R:0 /W:0 /NDL
    if ($LASTEXITCODE -ge 8) {
        Write-Host "Robocopy failed, exit code $LASTEXITCODE" -ForegroundColor Red
        return $false
    }
    Write-Host "PE files copied." -ForegroundColor Green
    return $true
}

function Copy-ESDFromSMB {
    param($SourcePath, $DestDrive, $MinFreeGB = 8)
    Write-Host "Checking ESD source..." -ForegroundColor Cyan
    if (-not (Test-Path $SourcePath)) {
        Write-Host "ESD not found, skipping." -ForegroundColor Yellow
        return $true
    }
    $fileInfo = Get-Item $SourcePath
    $fileSizeGB = [math]::Round($fileInfo.Length / 1GB, 2)
    Write-Host "ESD size: $fileSizeGB GB" -ForegroundColor Gray
    $drive = Get-PSDrive -Name $DestDrive[0]
    $freeGB = [math]::Round($drive.Free / 1GB, 2)
    Write-Host "E-Data free: $freeGB GB" -ForegroundColor Gray
    if ($freeGB -lt $MinFreeGB) {
        Write-Host "ERROR: Insufficient free space (need $MinFreeGB GB)." -ForegroundColor Red
        return $false
    }
    $isoFolder = Join-Path $DestDrive "ISO"
    New-Item -ItemType Directory -Path $isoFolder -Force | Out-Null
    $destFile = Join-Path $isoFolder (Split-Path $SourcePath -Leaf)
    Write-Host "Copying ESD using Robocopy..." -ForegroundColor Cyan
    $sourceDir = Split-Path $SourcePath -Parent
    $fileName = Split-Path $SourcePath -Leaf
    & robocopy $sourceDir $isoFolder $fileName /R:0 /W:0 /NDL
    if ($LASTEXITCODE -ge 8) {
        Write-Host "Robocopy failed." -ForegroundColor Red
        return $false
    }
    Write-Host "ESD copied." -ForegroundColor Green
    return $true
}

# ============================================================
# MAIN
# ============================================================
Show-Header

if (-not (Test-Admin)) {
    Write-Host "ERROR: Administrator rights required." -ForegroundColor Red
    Read-Host "Press Enter to exit"
    exit
}

Write-Host "This tool creates a bootable USB with RS Group PE." -ForegroundColor White
Write-Host "WARNING: ALL DATA ON USB WILL BE ERASED." -ForegroundColor Yellow
Read-Host "Press Enter to continue"

# 1. Select USB
Show-Header
Write-Host "Available USB disks" -ForegroundColor Cyan
$usbDisks = @(Get-UsbDisks)   # 强制转为数组
if ($usbDisks.Count -eq 0) {
    Write-Host "No USB disk found (>=1GB)." -ForegroundColor Red
    Read-Host "Press Enter"
    exit
}
$diskCount = $usbDisks.Count
$i=1
foreach ($d in $usbDisks) {
    $sizeGB = [math]::Round($d.Size/1GB,2)
    Write-Host "$i. Disk $($d.Number) - $($d.FriendlyName) ($sizeGB GB)"
    $i++
}
Write-Host ""
$choice = Read-Host "Select number (1-$diskCount)"

# 输入验证
$valid = $false
$choiceNum = -1
if (-not [string]::IsNullOrWhiteSpace($choice)) {
    $valid = [int]::TryParse($choice, [ref]$choiceNum)
}
if (-not $valid -or $choiceNum -lt 1 -or $choiceNum -gt $diskCount) {
    Write-Host "Invalid selection. Please enter a number between 1 and $diskCount." -ForegroundColor Red
    Read-Host "Press Enter to exit"
    exit
}
$SelectedDisk = $usbDisks[$choiceNum - 1]
$DiskSerial = $SelectedDisk.SerialNumber
if (-not $DiskSerial) { $DiskSerial = $SelectedDisk.UniqueId }
if (-not $DiskSerial) {
    Write-Host "Cannot get unique identifier for this disk. Please try another USB." -ForegroundColor Red
    Read-Host "Press Enter"
    exit
}
$InitialNumber = $SelectedDisk.Number

# 2. Confirmation
Show-Header
Write-Host "Target: $($SelectedDisk.FriendlyName) (currently number $InitialNumber)" -ForegroundColor Yellow
Write-Host "Size: $([math]::Round($SelectedDisk.Size/1GB,2)) GB" -ForegroundColor Yellow
Write-Host ""
Write-Host "############################################################" -ForegroundColor Red
Write-Host "# ALL DATA WILL BE PERMANENTLY LOST!                     #" -ForegroundColor Red
Write-Host "############################################################" -ForegroundColor Red
Write-Host ""
Write-Host "Type CONFIRM to proceed"
$confirm = Read-Host ">"
if ($confirm -ne "CONFIRM") { Write-Host "Cancelled." -ForegroundColor Yellow; exit }

# 3. Get drive letters
try {
    $letters = Get-FreeDriveLetters
    $letter1 = $letters[0]
    $letter2 = $letters[1]
} catch {
    Write-Host "Error: $_" -ForegroundColor Red
    Read-Host "Press Enter"
    exit
}

# 4. Partitioning with rescan and serial tracking (no offline/online)
Show-Header
Write-Host "Partitioning USB drive..." -ForegroundColor Cyan

# 执行 rescan
Write-Host "Refreshing disk list..." -ForegroundColor Gray
$rescanFile = "$env:TEMP\rescan.txt"
"rescan" | Out-File -FilePath $rescanFile -Encoding ASCII
& diskpart /s $rescanFile
Remove-Item $rescanFile -Force -ErrorAction SilentlyContinue

# 通过序列号重新获取磁盘
$diskObj = Get-Disk | Where-Object { $_.SerialNumber -eq $DiskSerial -or $_.UniqueId -eq $DiskSerial } | Select-Object -First 1
if (-not $diskObj) {
    Write-Host "ERROR: Cannot find the selected USB disk (serial $DiskSerial)." -ForegroundColor Red
    Write-Host "Please re-plug the USB and restart the script." -ForegroundColor Yellow
    Read-Host "Press Enter to exit"
    exit
}
$CurrentDiskNumber = $diskObj.Number
Write-Host "Disk re-identified as number $CurrentDiskNumber" -ForegroundColor Green

# diskpart 脚本（移除了 offline/online）
$diskPartScript = @"
select disk $CurrentDiskNumber
clean
convert mbr

create partition primary size=1024
select partition 1
format quick fs=fat32 label="E-PEBoot"
assign letter=$($letter1[0])

create partition primary
select partition 2
format quick fs=ntfs label="E-Data"
assign letter=$($letter2[0])

exit
"@

$exitCode = Invoke-DiskPart -ScriptContent $diskPartScript
if ($exitCode -ne 0) {
    Write-Host "diskpart failed with error code $exitCode" -ForegroundColor Red
    Write-Host "Possible reasons:" -ForegroundColor Yellow
    Write-Host " - Disk write-protected or locked." -ForegroundColor Yellow
    Write-Host " - Disk number changed again (try re-plugging)." -ForegroundColor Yellow
    Write-Host " - Another process is using the disk (close explorer windows)." -ForegroundColor Yellow
    Read-Host "Press Enter to exit"
    exit
}
Write-Host "Partitioning completed." -ForegroundColor Green
Start-Sleep 2

# Verify
if (-not (Test-Path "$letter1\")) {
    & mountvol $letter1 /s
    Start-Sleep 1
}
if (-not (Test-Path "$letter1\")) {
    Write-Host "Error: Cannot access E-PEBoot partition." -ForegroundColor Red
    Read-Host "Press Enter"
    exit
}

# 5. Download PE
Show-Header
Write-Host "Preparing PE files..." -ForegroundColor Cyan
$zipPath = "$env:TEMP\pe_download.zip"
$extractFolder = "$env:TEMP\pe_extract"
if (Test-Path $extractFolder) { Remove-Item $extractFolder -Recurse -Force }
New-Item -ItemType Directory -Path $extractFolder -Force | Out-Null

$downloaded = $false
for ($try=1; $try -le 3; $try++) {
    Write-Host "Attempt $try/3 ..." -ForegroundColor Yellow
    if (Test-Path $zipPath) { Remove-Item $zipPath -Force }
    if (Download-PE -Url $Script:ZipUrl -OutFile $zipPath -MinSizeMB $Script:MinSizeMB) {
        $downloaded = $true
        break
    }
    Start-Sleep 5
}
if (-not $downloaded) {
    Write-Host "Download failed. Manual download required." -ForegroundColor Red
    Write-Host "URL: $($Script:ZipUrl)" -ForegroundColor Cyan
    Read-Host "Press Enter to exit"
    exit
}

# Extract
try {
    Expand-Archive -Path $zipPath -DestinationPath $extractFolder -Force
} catch {
    Write-Host "Extraction failed." -ForegroundColor Red
    Read-Host "Press Enter"
    exit
}
Remove-Item $zipPath -Force
$items = Get-ChildItem -Path $extractFolder
if ($items.Count -eq 1 -and $items[0].PSIsContainer) { $SourceRoot = $items[0].FullName } else { $SourceRoot = $extractFolder }

# 6. Merge boot.wim
Show-Header
Write-Host "Processing PE files..." -ForegroundColor Cyan
if (-not (Merge-BootWim -SourceRoot $SourceRoot)) {
    Write-Host "Merge failed." -ForegroundColor Red
    Read-Host "Press Enter"
    exit
}

# 7. Copy PE
Write-Host "Copying PE files to $letter1 ..." -ForegroundColor Cyan
if (-not (Copy-PEToUSB -SourceRoot $SourceRoot -DestDrive $letter1)) {
    Write-Host "Copy failed." -ForegroundColor Red
    Read-Host "Press Enter"
    exit
}

# 8. Drivers
Write-Host "Creating driver directories on $letter2 ..." -ForegroundColor Cyan
$drvPath = Create-DriverDirs -BasePath $letter2

# 9. ESD
if ($Script:ESD_Source) {
    Write-Host ""
    if (-not (Copy-ESDFromSMB -SourcePath $Script:ESD_Source -DestDrive $letter2 -MinFreeGB 8)) {
        Write-Host "ESD copy failed." -ForegroundColor Red
        Read-Host "Press Enter to exit"
        exit
    }
}

# Finish
Show-Header
Write-Host "===============================================================================" -ForegroundColor Green
Write-Host "SUCCESS! PE USB created." -ForegroundColor Green
Write-Host "===============================================================================" -ForegroundColor Green
Write-Host ""
Write-Host "E-PEBoot partition: $letter1 (FAT32)"
Write-Host "E-Data partition: $letter2 (NTFS)  -- Drivers & ISO folder"
Write-Host ""
Write-Host "You can now boot from this USB." -ForegroundColor White
Remove-Item -Path $extractFolder -Recurse -Force -ErrorAction SilentlyContinue
Read-Host "Press Enter to exit"
<#
.SYNOPSIS
    RS Group PE Deployment Tool – Create Bootable USB (USB only)
.DESCRIPTION
    First partitions USB, then downloads PE and copies ESD.
    Uses robust diskpart with pre-check.
.NOTES
    Version 3.3 – Partition before download; improved diskpart reliability.
    Requires administrator privileges.
#>

# ============================================================
# 用户配置区域（请根据实际情况修改）
# ============================================================
$Script:ESD_Source = "\\127.0.0.1\test\Win11_25h2_26200.9168_CN_JP_TW_EN_TH.esd"
# 若共享需要用户名密码，可取消注释下面两行并填写
# $Script:ESD_User = "domain\username"
# $Script:ESD_Pass = "password"

# ============================================================
# 基础设置
# ============================================================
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

# ============================================================
# Helper Functions
# ============================================================

function Show-Header {
    Clear-Host
    Write-Host ""
    Write-Host "===============================================================================" -ForegroundColor Cyan
    Write-Host "RS Group PE Creator V3.3 (USB Only)"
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
    if ($letters.Count -lt 2) {
        throw "Not enough free drive letters (need two)."
    }
    return $letters
}

function Get-UsbDisks {
    try {
        @(Get-Disk | Where-Object { $_.BusType -eq "USB" -and $_.Size -gt 1GB })
    } catch {
        @()
    }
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
    Write-Host "Downloading ZIP package, please wait..." -ForegroundColor Yellow
    $process = Start-Process -FilePath "curl.exe" -ArgumentList "-L -o `"$OutFile`" `"$Url`"" -Wait -PassThru -NoNewWindow
    if ($process.ExitCode -ne 0) {
        Write-Host "curl download failed, error code $($process.ExitCode)" -ForegroundColor Red
        return $false
    }
    if (Test-Path $OutFile) {
        $size = (Get-Item $OutFile).Length / 1MB
        if ($size -lt $MinSizeMB) {
            Write-Host "Downloaded file is too small ($([math]::Round($size,2)) MB), possibly incomplete." -ForegroundColor Red
            Remove-Item $OutFile -Force -ErrorAction SilentlyContinue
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
        Write-Host "Split files not found, might have been merged already." -ForegroundColor Yellow
        return $true
    }
    Write-Host "Merging boot.wim (using 7z)..." -ForegroundColor Cyan
    $arguments = "x `"$firstPart`" -o`"$sourcesDir`" -y"
    $process = Start-Process -FilePath $7zExe -ArgumentList $arguments -Wait -PassThru -NoNewWindow
    if ($process.ExitCode -ne 0) {
        Write-Host "7z merge failed, error code $($process.ExitCode)" -ForegroundColor Red
        return $false
    }
    Remove-Item -Path (Join-Path $sourcesDir "boot.7z.*") -Force -ErrorAction SilentlyContinue
    Write-Host "boot.wim merged, split files cleaned." -ForegroundColor Green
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
    $exclude = "Drivers"
    Get-ChildItem -Path $SourceRoot -Force | ForEach-Object {
        if ($_.Name -eq $exclude) {
            Write-Host "Skipping $exclude to WINPE partition." -ForegroundColor Yellow
            return
        }
        $dest = Join-Path $DestDrive $_.Name
        if ($_.PSIsContainer) {
            Copy-Item -Path $_.FullName -Destination $dest -Recurse -Force -ErrorAction SilentlyContinue
        } else {
            Copy-Item -Path $_.FullName -Destination $dest -Force -ErrorAction SilentlyContinue
        }
    }
}

function Copy-ESDFromSMB {
    param(
        [string]$SourcePath,
        [string]$DestDrive,
        [int]$MinFreeGB = 8
    )
    Write-Host "Checking for ESD file on SMB share..." -ForegroundColor Cyan
    if (-not (Test-Path $SourcePath)) {
        Write-Host "ESD source not found: $SourcePath" -ForegroundColor Yellow
        Write-Host "Skipping ESD copy." -ForegroundColor Yellow
        return $true
    }
    $fileInfo = Get-Item $SourcePath -ErrorAction SilentlyContinue
    if (-not $fileInfo) {
        Write-Host "Cannot access ESD file details." -ForegroundColor Red
        return $false
    }
    $fileSizeGB = [math]::Round($fileInfo.Length / 1GB, 2)
    Write-Host "ESD file size: $fileSizeGB GB" -ForegroundColor Gray

    $drive = Get-PSDrive -Name $DestDrive[0] -ErrorAction SilentlyContinue
    if (-not $drive) {
        Write-Host "E-Data drive ($DestDrive) not found." -ForegroundColor Red
        return $false
    }
    $freeGB = [math]::Round($drive.Free / 1GB, 2)
    Write-Host "E-Data free space: $freeGB GB" -ForegroundColor Gray

    if ($freeGB -lt $MinFreeGB) {
        Write-Host "ERROR: Insufficient free space on E-Data partition." -ForegroundColor Red
        Write-Host "Required: at least $MinFreeGB GB, available: $freeGB GB" -ForegroundColor Red
        return $false
    }

    $isoFolder = Join-Path $DestDrive "ISO"
    New-Item -ItemType Directory -Path $isoFolder -Force | Out-Null
    $destFile = Join-Path $isoFolder (Split-Path $SourcePath -Leaf)
    Write-Host "Copying ESD to $destFile ..." -ForegroundColor Cyan
    Write-Host "Using Robocopy to show progress..." -ForegroundColor Gray

    $sourceDir = Split-Path $SourcePath -Parent
    $fileName = Split-Path $SourcePath -Leaf

    & robocopy $sourceDir $isoFolder $fileName /R:0 /W:0

    if ($LASTEXITCODE -ge 8) {
        Write-Host "Robocopy failed with exit code $LASTEXITCODE" -ForegroundColor Red
        return $false
    } else {
        Write-Host "ESD file copied successfully." -ForegroundColor Green
        return $true
    }
}

# ============================================================
# Main Execution
# ============================================================
Show-Header

if (-not (Test-Admin)) {
    Write-Host "ERROR: This script requires administrator privileges." -ForegroundColor Red
    Write-Host "Please right‑click PowerShell and select 'Run as administrator'." -ForegroundColor Yellow
    Read-Host "Press Enter to exit"
    exit
}

Write-Host "This tool will download RS Group Enhanced PE and create a bootable USB drive." -ForegroundColor White
Write-Host ""
Write-Host "WARNING: ALL DATA ON THE TARGET USB WILL BE PERMANENTLY ERASED." -ForegroundColor Yellow
Write-Host ""
Read-Host "Press Enter to continue"

# ============================================================
# 1. Select USB Disk
# ============================================================
Show-Header
Write-Host "Available USB disks" -ForegroundColor Cyan
Write-Host ""
$usbDisks = Get-UsbDisks
if (-not $usbDisks) {
    Write-Host "No USB disk found (capacity > 1GB)." -ForegroundColor Red
    Read-Host "Press Enter to exit"
    exit
}
$diskCount = @($usbDisks).Count
$i = 1
foreach ($d in $usbDisks) {
    $sizeGB = [math]::Round($d.Size / 1GB, 2)
    Write-Host "$i. Disk $($d.Number) - $($d.FriendlyName) ($sizeGB GB)"
    $i++
}
Write-Host ""
$choice = Read-Host "Select the USB disk number (1-$diskCount)"
$choiceNum = [int]$choice - 1
if ($choiceNum -lt 0 -or $choiceNum -ge $diskCount) {
    Write-Host "Invalid choice." -ForegroundColor Red
    Read-Host "Press Enter to exit"
    exit
}
$TargetDisk = $usbDisks[$choiceNum]
$DiskID = $TargetDisk.Number

# ============================================================
# 2. Confirmation
# ============================================================
Show-Header
Write-Host "Target disk: $($TargetDisk.FriendlyName) (Number $DiskID)" -ForegroundColor Yellow
Write-Host "Size: $([math]::Round($TargetDisk.Size/1GB,2)) GB" -ForegroundColor Yellow
Write-Host ""
Write-Host "############################################################" -ForegroundColor Red
Write-Host "# WARNING: ALL PARTITIONS WILL BE DELETED, DATA LOST! #" -ForegroundColor Red
Write-Host "############################################################" -ForegroundColor Red
Write-Host ""
Write-Host "Type " -NoNewline
Write-Host "CONFIRM" -ForegroundColor Red -NoNewline
Write-Host " to proceed"
$confirm = Read-Host ">"
if ($confirm -ne "CONFIRM") {
    Write-Host "Operation cancelled." -ForegroundColor Yellow
    exit
}

# ============================================================
# 3. Get free drive letters
# ============================================================
try {
    $letters = Get-FreeDriveLetters
    $letter1 = $letters[0]
    $letter2 = $letters[1]
} catch {
    Write-Host "Error: $_" -ForegroundColor Red
    Read-Host "Press Enter to exit"
    exit
}

# ============================================================
# 4. Partitioning (with pre-check)
# ============================================================
Show-Header
Write-Host "Partitioning and formatting USB drive..." -ForegroundColor Cyan
Write-Host ""

# Verify disk existence again
$diskCheck = Get-Disk -Number $DiskID -ErrorAction SilentlyContinue
if (-not $diskCheck) {
    Write-Host "ERROR: Disk number $DiskID no longer exists. Please re-insert USB and restart." -ForegroundColor Red
    Read-Host "Press Enter to exit"
    exit
}

$diskPartScript = @"
select disk $DiskID
clean
convert mbr

create partition primary size=1024
select partition 1
format quick fs=fat32 label="WINPE"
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
    Write-Host " - The USB disk is locked or write-protected." -ForegroundColor Yellow
    Write-Host " - The disk number has changed (try re-plugging)." -ForegroundColor Yellow
    Write-Host " - The disk is in use by another process (close any explorer windows)." -ForegroundColor Yellow
    Read-Host "Press Enter to exit"
    exit
}

Write-Host "Partitioning completed." -ForegroundColor Green
Start-Sleep -Seconds 2

# Verify WINPE partition
if (-not (Test-Path "$letter1\")) {
    & mountvol $letter1 /s
    Start-Sleep 1
}
if (-not (Test-Path "$letter1\")) {
    Write-Host "Error: Cannot access WINPE partition ($letter1)." -ForegroundColor Red
    Read-Host "Press Enter to exit"
    exit
}

# ============================================================
# 5. Download PE (ZIP)
# ============================================================
Show-Header
Write-Host "Preparing PE files..." -ForegroundColor Cyan
Write-Host ""

$zipPath = "$env:TEMP\pe_download.zip"
$extractFolder = "$env:TEMP\pe_extract"
if (Test-Path $extractFolder) { Remove-Item -Path $extractFolder -Recurse -Force }
New-Item -ItemType Directory -Path $extractFolder -Force | Out-Null

$downloaded = $false
$maxRetries = 3
for ($try = 1; $try -le $maxRetries; $try++) {
    Write-Host "Attempt $try / $maxRetries ..." -ForegroundColor Yellow
    if (Test-Path $zipPath) { Remove-Item $zipPath -Force -ErrorAction SilentlyContinue }
    if (Download-PE -Url $Script:ZipUrl -OutFile $zipPath -MinSizeMB $Script:MinSizeMB) {
        $downloaded = $true
        break
    }
    if ($try -lt $maxRetries) {
        Write-Host "Download failed, retrying in 5 seconds..." -ForegroundColor Yellow
        Start-Sleep -Seconds 5
    }
}

if (-not $downloaded) {
    Write-Host "Automatic download failed after multiple attempts." -ForegroundColor Red
    Write-Host "Please manually download the ZIP from the link below, extract it, and copy all files to the WINPE partition (FAT32) root." -ForegroundColor Yellow
    Write-Host $Script:ZipUrl -ForegroundColor Cyan
    Read-Host "Press Enter to exit"
    exit
}

# Extract
try {
    Expand-Archive -Path $zipPath -DestinationPath $extractFolder -Force
} catch {
    Write-Host "Extraction failed: $_" -ForegroundColor Red
    Remove-Item $zipPath -Force -ErrorAction SilentlyContinue
    Read-Host "Press Enter to exit"
    exit
}
Remove-Item $zipPath -Force -ErrorAction SilentlyContinue

$items = Get-ChildItem -Path $extractFolder
if ($items.Count -eq 1 -and $items[0].PSIsContainer) {
    $SourceRoot = $items[0].FullName
} else {
    $SourceRoot = $extractFolder
}

# ============================================================
# 6. Merge boot.wim
# ============================================================
Show-Header
Write-Host "Processing PE files..." -ForegroundColor Cyan
$ok = Merge-BootWim -SourceRoot $SourceRoot
if (-not $ok) {
    Write-Host "Failed to merge boot.wim, please check file integrity." -ForegroundColor Red
    Read-Host "Press Enter to exit"
    exit
}

# ============================================================
# 7. Copy PE files (excluding Drivers)
# ============================================================
Write-Host "Copying PE files to $letter1 ..." -ForegroundColor Cyan
Copy-PEToUSB -SourceRoot $SourceRoot -DestDrive $letter1

# ============================================================
# 8. Create Driver directories on E-Data
# ============================================================
Write-Host "Creating driver directories on $letter2 ..." -ForegroundColor Cyan
$drvPath = Create-DriverDirs -BasePath $letter2

Write-Host "File copy completed." -ForegroundColor Green

# ============================================================
# 9. Copy ESD from SMB (if configured)
# ============================================================
if ($Script:ESD_Source) {
    Write-Host ""
    $copyOk = Copy-ESDFromSMB -SourcePath $Script:ESD_Source -DestDrive $letter2 -MinFreeGB 8
    if (-not $copyOk) {
        Write-Host "ESD copy failed. Please ensure E-Data partition has at least 8 GB free space and the source is accessible." -ForegroundColor Red
        Read-Host "Press Enter to exit"
        exit
    }
}

# ============================================================
# Finish
# ============================================================
Show-Header
Write-Host "===============================================================================" -ForegroundColor Green
Write-Host "PE Bootable USB created successfully!" -ForegroundColor Green
Write-Host "===============================================================================" -ForegroundColor Green
Write-Host ""
Write-Host "WINPE partition: $letter1 (FAT32)"
Write-Host "E-Data partition: $letter2 (NTFS)  -- Driver directories and ISO folder are here"
Write-Host ""
Write-Host "You can now boot your device from this USB." -ForegroundColor White

# Cleanup temporary files
Remove-Item -Path $extractFolder -Recurse -Force -ErrorAction SilentlyContinue
Write-Host ""
Read-Host "Press Enter to exit"
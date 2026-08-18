<#
.SYNOPSIS
    RS Group PE Deployment Tool – Create Bootable USB (USB only)
.DESCRIPTION
    V4.7 – Final stable version with Dev Mode, robust error handling and verified syntax.
.NOTES
    Requires administrator privileges.
#>

# ============================================================
# 用户配置（生产环境）
# ============================================================
$Script:ESD_Source = "\\127.0.0.1\test\Win11_25h2_26200.9168_CN_JP_TW_EN_TH.esd"
$Script:ZipUrl = "https://gitee.com/martinshen1990/enhanced-pe-for-rs/repository/archive/master.zip"

# ============================================================
# 开发模式开关（$true = 测试环境，$false = 生产环境）
# ============================================================
$DevMode = $true   # 改为 $true 启用测试模式

# 测试环境配置（仅在 $DevMode = $true 时生效）
$DevConfig = @{
    ESD = "\\127.0.0.1\ebootproject\dev\Win11_25h2_26200.9168_CN_JP_TW_EN_TH.esd"
    Zip = "\\127.0.0.1\ebootproject\dev\enhanced-pe-for-rs-master.zip"
    DriverMap = @{
        "Latitude_7320"              = "\\127.0.0.1\ebootproject\dev\Latitude-7320-Detachable-TCNRY_Win11_1.0_A10.exe"
        "Latitude_7320_Detachable"   = "\\127.0.0.1\ebootproject\dev\Latitude-7320-Detachable-TCNRY_Win11_1.0_A10.exe"
        "Dell_Prototype_QBM1250"     = "\\127.0.0.1\ebootproject\dev\win11_dellprolaptopse17pb13250arl_a15.zip"
        "Dell_Pro_13_Plus_PB13250"   = "\\127.0.0.1\ebootproject\dev\win11_dellprolaptopse17pb13250arl_a15.zip"
        "Dell_Pro_14_Plus_PB14250"   = "\\127.0.0.1\ebootproject\dev\win11_dellprolaptopse17pb13250arl_a15.zip"
        "Latitude_7340"              = "\\127.0.0.1\ebootproject\dev\win11_dellprolaptopse17pb13250arl_a15.zip"
        "Latitude_7350"              = "\\127.0.0.1\ebootproject\dev\win11_dellprolaptopse17pb13250arl_a15.zip"
        "Latitude_7450"              = "\\127.0.0.1\ebootproject\dev\win11_dellprolaptopse17pb13250arl_a15.zip"
    }
}

# 若启用开发模式，覆盖生产配置
if ($DevMode) {
    $Script:ESD_Source = $DevConfig.ESD
    $Script:ZipUrl = $DevConfig.Zip
    Write-Host "开发模式已启用，所有源将使用测试路径。" -ForegroundColor Cyan
}

# ============================================================
# 基础设置
# ============================================================
$ErrorActionPreference = "SilentlyContinue"
$Script:MinSizeMB = 100

function Show-Header {
    Clear-Host
    Write-Host ""
    Write-Host "===============================================================================" -ForegroundColor Cyan
    Write-Host "RS Group PE Creator V4.7 (USB Only)"
    if ($DevMode) { Write-Host "*** 开发模式 (Dev Mode) 已启用 ***" -ForegroundColor Yellow }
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

# ----- 下载 PE 包（支持 HTTP/HTTPS/UNC/本地路径） -----
function Download-PE {
    param([string]$Source, [string]$OutFile, [int]$MinSizeMB)
    Write-Host "Preparing PE package from $Source ..." -ForegroundColor Yellow
    if ($Source -match '^\\\\' -or $Source -match '^[A-Za-z]:\\') {
        Copy-Item -Path $Source -Destination $OutFile -Force -ErrorAction Stop
        if ($LASTEXITCODE -ne 0) {
            Write-Host "Copy failed." -ForegroundColor Red
            return $false
        }
    } else {
        & curl.exe -L -o "$OutFile" "$Source"
        if ($LASTEXITCODE -ne 0) {
            Write-Host "curl download failed, error code $LASTEXITCODE" -ForegroundColor Red
            return $false
        }
    }
    if (Test-Path $OutFile) {
        $size = (Get-Item $OutFile).Length / 1MB
        if ($size -lt $MinSizeMB) {
            Write-Host "File is too small $([math]::Round($size,2)) MB" -ForegroundColor Red
            Remove-Item $OutFile -Force
            return $false
        }
        Write-Host "File ready, size $([math]::Round($size,2)) MB" -ForegroundColor Green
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

function Get-YesNo {
    param([string]$Prompt)
    do {
        $resp = Read-Host "$Prompt (Y/N)"
        if ($resp -match '^[Yy]') { return $true }
        if ($resp -match '^[Nn]') { return $false }
        Write-Host "Please enter Y or N." -ForegroundColor Yellow
    } while ($true)
}

# ----- 加载 DriverMap.json （优先从源或E-PEBoot，否则扫描所有盘符） -----
function Get-DriverMap {
    param(
        [string]$SourceRoot,
        [string]$PeBootDrive
    )
    $candidates = @()
    if ($SourceRoot) {
        $candidates += Join-Path $SourceRoot "DriverMap.json"
    }
    if ($PeBootDrive) {
        $candidates += Join-Path $PeBootDrive "DriverMap.json"
    }
    $drives = Get-PSDrive -PSProvider FileSystem | Where-Object { $_.Root -match '[A-Z]:\\' }
    foreach ($d in $drives) {
        $candidates += Join-Path $d.Root "EBoot\DriverMap.json"
    }

    foreach ($path in $candidates) {
        if (Test-Path $path) {
            try {
                $json = Get-Content $path -Raw | ConvertFrom-Json
                Write-Host "Loaded DriverMap from $path" -ForegroundColor Green
                return $json
            } catch {
                Write-Host "Failed to parse $path : $_" -ForegroundColor Red
            }
        }
    }
    Write-Host "DriverMap.json not found in any expected location. Skipping driver features." -ForegroundColor Yellow
    return $null
}

# ----- 确保 aria2c 存在（下载到 E-PEBoot\bin） -----
function Ensure-Aria2 {
    param([string]$PeBootDrive, [string]$SevenZipExe)
    $aria2Path = Join-Path $PeBootDrive "bin\aria2c.exe"
    if (Test-Path $aria2Path) {
        Write-Host "aria2c already exists at $aria2Path" -ForegroundColor Green
        return $aria2Path
    }
    Write-Host "aria2c not found. Downloading from GitHub..." -ForegroundColor Cyan
    $aria2Url = "https://github.com/aria2/aria2/releases/download/release-1.37.0/aria2-1.37.0-win-64bit-build1.zip"
    $zipFile = "$env:TEMP\aria2.zip"
    & curl.exe -L -o "$zipFile" "$aria2Url"
    if ($LASTEXITCODE -ne 0) {
        Write-Host "Failed to download aria2." -ForegroundColor Red
        return $null
    }
    $extractDir = "$env:TEMP\aria2_extract"
    if (Test-Path $extractDir) { Remove-Item $extractDir -Recurse -Force }
    New-Item -ItemType Directory -Path $extractDir -Force | Out-Null
    & $SevenZipExe x "`"$zipFile`" -o`"$extractDir`" -y"
    if ($LASTEXITCODE -ne 0) {
        Write-Host "Failed to extract aria2 zip." -ForegroundColor Red
        Remove-Item $zipFile -Force -ErrorAction SilentlyContinue
        return $null
    }
    $exeFile = Get-ChildItem -Path $extractDir -Recurse -Filter "aria2c.exe" | Select-Object -First 1
    if (-not $exeFile) {
        Write-Host "aria2c.exe not found in extracted files." -ForegroundColor Red
        Remove-Item $zipFile -Force -ErrorAction SilentlyContinue
        Remove-Item $extractDir -Recurse -Force -ErrorAction SilentlyContinue
        return $null
    }
    Copy-Item -Path $exeFile.FullName -Destination $aria2Path -Force
    if (Test-Path $aria2Path) {
        Write-Host "aria2c installed to $aria2Path" -ForegroundColor Green
        Remove-Item $zipFile -Force -ErrorAction SilentlyContinue
        Remove-Item $extractDir -Recurse -Force -ErrorAction SilentlyContinue
        return $aria2Path
    } else {
        Write-Host "Failed to copy aria2c.exe." -ForegroundColor Red
        return $null
    }
}

# ----- 使用 aria2c 下载驱动（带详细错误输出） -----
function Download-DriverWithAria2 {
    param([string]$Url, [string]$OutputFile, [string]$Aria2Path)
    if (-not (Test-Path $Aria2Path)) {
        Write-Host "ERROR: aria2c not found at $Aria2Path" -ForegroundColor Red
        Read-Host "按 Enter 继续"
        return $false
    }
    Write-Host "Downloading using aria2c (multi-thread, progress shown)..." -ForegroundColor Yellow
    $argList = @(
        "--enable-color=false",
        "--summary-interval=1",
        "--console-log-level=error",
        "-x", "8",
        "-s", "8",
        "-c",
        "-o", "$OutputFile",
        "$Url"
    )
    Write-Host "Command: `"$Aria2Path`" $($argList -join ' ')" -ForegroundColor Gray
    $process = Start-Process -FilePath $Aria2Path -ArgumentList $argList -Wait -NoNewWindow -PassThru
    $exitCode = $process.ExitCode
    Write-Host "aria2c exit code: $exitCode" -ForegroundColor Magenta
    
    if ($exitCode -ne 0) {
        Write-Host "aria2c download failed. Detailed error output:" -ForegroundColor Red
        $errorOutput = & $Aria2Path $argList 2>&1
        Write-Host $errorOutput -ForegroundColor Red
        Read-Host "Press Enter to continue (or Ctrl+C to abort)"
        return $false
    }
    if (Test-Path $OutputFile) {
        Write-Host "Download completed: $OutputFile" -ForegroundColor Green
        return $true
    }
    Write-Host "Output file not found after download." -ForegroundColor Red
    return $false
}

# ----- 解压驱动 -----
function Extract-Driver {
    param([string]$FilePath, [string]$DestFolder, [string]$SevenZipExe)
    $ext = [System.IO.Path]::GetExtension($FilePath).ToLower()
    if ($ext -eq ".zip") {
        if (-not (Test-Path $SevenZipExe)) {
            Write-Host "7z.exe not found at $SevenZipExe" -ForegroundColor Red
            return $false
        }
        Write-Host "Extracting ZIP driver to $DestFolder ..." -ForegroundColor Cyan
        & $SevenZipExe x "`"$FilePath`" -o`"$DestFolder`" -y"
        if ($LASTEXITCODE -ne 0) {
            Write-Host "7z extraction failed." -ForegroundColor Red
            return $false
        }
        return $true
    } elseif ($ext -eq ".exe") {
        Write-Host "Extracting EXE driver (silent) to $DestFolder ..." -ForegroundColor Cyan
        & $FilePath /s /drivers="`"$DestFolder`""
        if ($LASTEXITCODE -ne 0) {
            Write-Host "EXE extraction may have failed (exit code $LASTEXITCODE), but continuing." -ForegroundColor Yellow
        }
        return $true
    } else {
        Write-Host "Unsupported file extension: $ext" -ForegroundColor Red
        return $false
    }
}

# ----- 根据 JSON 创建所有驱动文件夹 -----
function Create-DriverDirsFromMap {
    param([string]$BaseDrvRoot, [array]$DriverMap)
    if (-not $DriverMap) { return }
    foreach ($entry in $DriverMap) {
        $folder = $entry.folder
        if ($folder) {
            $fullPath = Join-Path $BaseDrvRoot $folder
            New-Item -ItemType Directory -Path $fullPath -Force | Out-Null
            Write-Host "Created folder: $fullPath" -ForegroundColor Gray
        }
    }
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
$usbDisks = @(Get-UsbDisks)
if ($usbDisks.Count -eq 0) {
    Write-Host "No USB disk found (>=1GB)." -ForegroundColor Red
    Read-Host "Press Enter"
    exit
}
$diskCount = $usbDisks.Count
$i=1
foreach ($d in $usbDisks) {
    $sizeGB = [math]::Round($d.Size/1GB,2)
    Write-Host "$i. Disk $($d.Number) - $($d.FriendlyName) ($($sizeGB) GB)"
    $i++
}
Write-Host ""
$choice = Read-Host "Select number (1-$diskCount)"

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

# 4. Partitioning with rescan and serial tracking
Show-Header
Write-Host "Partitioning USB drive..." -ForegroundColor Cyan

Write-Host "Refreshing disk list..." -ForegroundColor Gray
$rescanFile = "$env:TEMP\rescan.txt"
"rescan" | Out-File -FilePath $rescanFile -Encoding ASCII
& diskpart /s $rescanFile
Remove-Item $rescanFile -Force -ErrorAction SilentlyContinue

$diskObj = Get-Disk | Where-Object { $_.SerialNumber -eq $DiskSerial -or $_.UniqueId -eq $DiskSerial } | Select-Object -First 1
if (-not $diskObj) {
    Write-Host "ERROR: Cannot find the selected USB disk (serial $DiskSerial)." -ForegroundColor Red
    Write-Host "Please re-plug the USB and restart the script." -ForegroundColor Yellow
    Read-Host "Press Enter to exit"
    exit
}
$CurrentDiskNumber = $diskObj.Number
Write-Host "Disk re-identified as number $CurrentDiskNumber" -ForegroundColor Green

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
    if (Download-PE -Source $Script:ZipUrl -OutFile $zipPath -MinSizeMB $Script:MinSizeMB) {
        $downloaded = $true
        break
    }
    Start-Sleep 5
}
if (-not $downloaded) {
    Write-Host "Download failed. Manual download required." -ForegroundColor Red
    Write-Host "Source: $($Script:ZipUrl)" -ForegroundColor Cyan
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

# 7. Copy PE to USB
Write-Host "Copying PE files to $letter1 ..." -ForegroundColor Cyan
if (-not (Copy-PEToUSB -SourceRoot $SourceRoot -DestDrive $letter1)) {
    Write-Host "Copy failed." -ForegroundColor Red
    Read-Host "Press Enter"
    exit
}

# ============================================================
# 确保 aria2c 存在（仅生产模式需要，开发模式使用 Copy-Item）
# ============================================================
if ($DevMode) {
    Write-Host "开发模式：驱动将通过文件复制获取，跳过 aria2c 安装。" -ForegroundColor Cyan
    $aria2Path = $null
} else {
    $sevenZipPath = Join-Path $letter1 "bin\7z.exe"
    if (-not (Test-Path $sevenZipPath)) {
        Write-Host "7z.exe not found in E-PEBoot\bin, cannot proceed with aria2 download." -ForegroundColor Red
        $aria2Path = $null
    } else {
        $aria2Path = Ensure-Aria2 -PeBootDrive $letter1 -SevenZipExe $sevenZipPath
        if (-not $aria2Path) {
            Write-Host "Failed to obtain aria2c. Driver download will not work." -ForegroundColor Yellow
        }
    }
}

# ============================================================
# 加载 DriverMap.json（优先从源目录或E-PEBoot，然后扫描所有盘符）
# ============================================================
$driverMap = Get-DriverMap -SourceRoot $SourceRoot -PeBootDrive $letter1

# 创建 ISO 目录
$isoFolder = Join-Path $letter2 "ISO"
New-Item -ItemType Directory -Path $isoFolder -Force | Out-Null
Write-Host "Created ISO directory: $isoFolder" -ForegroundColor Green

# 创建驱动根目录
$drvRoot = Join-Path $letter2 "Drivers"
New-Item -ItemType Directory -Path $drvRoot -Force | Out-Null

# 如果存在 DriverMap，则根据所有条目创建对应的子目录（无论是否下载）
if ($driverMap) {
    Create-DriverDirsFromMap -BaseDrvRoot $drvRoot -DriverMap $driverMap
} else {
    Write-Host "No DriverMap, using hardcoded folder list (legacy)." -ForegroundColor Yellow
    $legacyDirs = @(
        "Dell_Pro_13_Plus_PB13250",
        "Dell_Pro_14_Plus_PB14250",
        "Latitude_7320",
        "Latitude_7330",
        "Latitude_7340",
        "Latitude_7350"
    )
    foreach ($sub in $legacyDirs) {
        New-Item -ItemType Directory -Path (Join-Path $drvRoot $sub) -Force | Out-Null
    }
}

# 8. 询问系统镜像 (WIM/ESD)
Write-Host ""
Write-Host "Do you want to download/copy system image (WIM/ESD) to USB?" -ForegroundColor Cyan
if (Get-YesNo "Your choice") {
    if ($DevMode) {
        Write-Host "开发模式：将从 $Script:ESD_Source 复制 ESD。" -ForegroundColor Cyan
        $srcPath = $Script:ESD_Source
        $fileName = Split-Path $srcPath -Leaf
        $destFile = Join-Path $isoFolder $fileName
        if (Test-Path $srcPath) {
            Write-Host "复制 $srcPath 到 $destFile ..." -ForegroundColor Yellow
            Copy-Item -Path $srcPath -Destination $destFile -Force
            if (Test-Path $destFile) {
                Write-Host "ESD 复制成功。" -ForegroundColor Green
            } else {
                Write-Host "ESD 复制失败。" -ForegroundColor Red
            }
        } else {
            Write-Host "ESD 源文件不存在: $srcPath" -ForegroundColor Red
        }
    } else {
        Write-Host "Select source:" -ForegroundColor White
        Write-Host "a. Default source: $($Script:ESD_Source)"
        Write-Host "b. Custom source (enter path/URL)"
        $srcChoice = Read-Host "Enter a or b"
        $srcPath = $Script:ESD_Source
        if ($srcChoice -eq 'b') {
            $srcPath = Read-Host "Enter source path (UNC, local path, or HTTP/HTTPS URL)"
        } elseif ($srcChoice -ne 'a') {
            Write-Host "Invalid choice, using default." -ForegroundColor Yellow
            $srcPath = $Script:ESD_Source
        }

        if (-not $srcPath) {
            Write-Host "No source specified, skipping." -ForegroundColor Yellow
        } else {
            if ($srcPath -match '^https?://') {
                $fileName = Split-Path $srcPath -Leaf
                if (-not $fileName) { $fileName = "image.esd" }
                $destFile = Join-Path $isoFolder $fileName
                Write-Host "Downloading from $srcPath ..." -ForegroundColor Yellow
                & curl.exe -L -o "$destFile" "$srcPath"
                if ($LASTEXITCODE -ne 0) {
                    Write-Host "Download failed (error $LASTEXITCODE)." -ForegroundColor Red
                } else {
                    Write-Host "Downloaded to $destFile" -ForegroundColor Green
                }
            } else {
                if (-not (Test-Path $srcPath)) {
                    Write-Host "Source path does not exist." -ForegroundColor Red
                } else {
                    $fileName = Split-Path $srcPath -Leaf
                    $destFile = Join-Path $isoFolder $fileName
                    Write-Host "Copying $srcPath to $destFile ..." -ForegroundColor Yellow
                    $sourceDir = Split-Path $srcPath -Parent
                    & robocopy $sourceDir $isoFolder $fileName /R:0 /W:0 /NDL
                    if ($LASTEXITCODE -ge 8) {
                        Write-Host "Copy failed (robocopy exit $LASTEXITCODE)." -ForegroundColor Red
                    } else {
                        Write-Host "Copied successfully." -ForegroundColor Green
                    }
                }
            }
        }
    }
} else {
    Write-Host "Please manually copy *.wim or *.esd image file to $isoFolder" -ForegroundColor Yellow
}

# 9. 询问驱动下载（如果 DriverMap 存在）
if ($driverMap) {
    $canDownload = if ($DevMode) { $true } else { $aria2Path -ne $null }
    if ($canDownload) {
        Write-Host ""
        Write-Host "Do you want to download drivers for specific models?" -ForegroundColor Cyan
        if (Get-YesNo "Your choice") {
            Write-Host "Available driver packages:" -ForegroundColor White
            $index = 0
            $displayList = @()
            foreach ($entry in $driverMap) {
                $index++
                $displayName = if ($entry.displayName) { $entry.displayName } else { $entry.folder }
                Write-Host "$index. $displayName (folder: $($entry.folder))"
                $displayList += $entry
            }
            Write-Host "$($displayList.Count+1). Download ALL (all packages)"
            Write-Host "0. Cancel"

            $maxIndex = $displayList.Count + 1
            $choice = Read-Host "Select number (1-$maxIndex, or 0 to cancel)"
            $choiceNum = -1
            if (-not [int]::TryParse($choice, [ref]$choiceNum) -or $choiceNum -lt 0 -or $choiceNum -gt $maxIndex) {
                Write-Host "Invalid selection, skipping driver download." -ForegroundColor Yellow
            } else {
                if ($choiceNum -eq 0) {
                    Write-Host "Driver download cancelled." -ForegroundColor Yellow
                } elseif ($choiceNum -eq $maxIndex) {
                    Write-Host "Downloading all drivers..." -ForegroundColor Cyan
                    $successCount = 0
                    $sevenZip = Join-Path $letter1 "bin\7z.exe"
                    foreach ($entry in $displayList) {
                        $destFolder = Join-Path $drvRoot $entry.folder
                        $fileName = ""
                        $tempFile = ""
                        $downloadSuccess = $false

                        if ($DevMode) {
                            $testUrl = $DevConfig.DriverMap[$entry.folder]
                            if (-not $testUrl) {
                                Write-Host "Skipping $($entry.folder) – no test driver mapped." -ForegroundColor Yellow
                                continue
                            }
                            if (-not (Test-Path $testUrl)) {
                                Write-Host "Test driver file not found: $testUrl" -ForegroundColor Red
                                continue
                            }
                            $fileName = [System.IO.Path]::GetFileName($testUrl)
                            $tempFile = Join-Path $env:TEMP $fileName
                            Write-Host "`nProcessing $($entry.displayName) (dev copy)..." -ForegroundColor Cyan
                            Copy-Item -Path $testUrl -Destination $tempFile -Force
                            if (Test-Path $tempFile) {
                                $downloadSuccess = $true
                            } else {
                                Write-Host "复制失败: $testUrl" -ForegroundColor Red
                            }
                        } else {
                            $url = $entry.downloadUrl
                            if (-not $url) { 
                                Write-Host "Skipping $($entry.folder) – no download URL." -ForegroundColor Yellow
                                continue 
                            }
                            $fileName = [System.IO.Path]::GetFileName($url)
                            if (-not $fileName) { $fileName = "$($entry.folder).zip" }
                            $tempFile = Join-Path $env:TEMP $fileName
                            Write-Host "`nProcessing $($entry.displayName) ..." -ForegroundColor Cyan
                            if (Download-DriverWithAria2 -Url $url -OutputFile $tempFile -Aria2Path $aria2Path) {
                                $downloadSuccess = $true
                            } else {
                                Write-Host "下载失败，跳过此驱动。" -ForegroundColor Yellow
                                Read-Host "按 Enter 继续"
                            }
                        }

                        if ($downloadSuccess) {
                            if (Extract-Driver -FilePath $tempFile -DestFolder $destFolder -SevenZipExe $sevenZip) {
                                $successCount++
                                Write-Host "Driver for $($entry.displayName) installed." -ForegroundColor Green
                            } else {
                                Write-Host "解压失败，文件: $tempFile" -ForegroundColor Red
                                Read-Host "按 Enter 继续"
                            }
                            Remove-Item $tempFile -Force -ErrorAction SilentlyContinue
                        }
                    }
                    Write-Host "Downloaded and extracted $successCount drivers." -ForegroundColor Green
                } else {
                    $selectedEntry = $displayList[$choiceNum-1]
                    $destFolder = Join-Path $drvRoot $selectedEntry.folder
                    $fileName = ""
                    $tempFile = ""
                    $downloadSuccess = $false

                    if ($DevMode) {
                        $testUrl = $DevConfig.DriverMap[$selectedEntry.folder]
                        if (-not $testUrl) {
                            Write-Host "No test driver mapped for $($selectedEntry.folder)" -ForegroundColor Red
                        } elseif (-not (Test-Path $testUrl)) {
                            Write-Host "Test driver file not found: $testUrl" -ForegroundColor Red
                        } else {
                            $fileName = [System.IO.Path]::GetFileName($testUrl)
                            $tempFile = Join-Path $env:TEMP $fileName
                            Write-Host "`nProcessing $($selectedEntry.displayName) (dev copy)..." -ForegroundColor Cyan
                            Copy-Item -Path $testUrl -Destination $tempFile -Force
                            if (Test-Path $tempFile) {
                                $downloadSuccess = $true
                            } else {
                                Write-Host "复制失败: $testUrl" -ForegroundColor Red
                            }
                        }
                    } else {
                        $url = $selectedEntry.downloadUrl
                        if (-not $url) {
                            Write-Host "No download URL for this entry, skipping." -ForegroundColor Red
                        } else {
                            $fileName = [System.IO.Path]::GetFileName($url)
                            if (-not $fileName) { $fileName = "$($selectedEntry.folder).zip" }
                            $tempFile = Join-Path $env:TEMP $fileName
                            Write-Host "`nProcessing $($selectedEntry.displayName) ..." -ForegroundColor Cyan
                            if (Download-DriverWithAria2 -Url $url -OutputFile $tempFile -Aria2Path $aria2Path) {
                                $downloadSuccess = $true
                            } else {
                                Write-Host "下载失败，跳过此驱动。" -ForegroundColor Yellow
                                Read-Host "按 Enter 继续"
                            }
                        }
                    }

                    if ($downloadSuccess) {
                        $sevenZip = Join-Path $letter1 "bin\7z.exe"
                        if (Extract-Driver -FilePath $tempFile -DestFolder $destFolder -SevenZipExe $sevenZip) {
                            Write-Host "Driver for $($selectedEntry.displayName) installed." -ForegroundColor Green
                        } else {
                            Write-Host "解压失败，文件: $tempFile" -ForegroundColor Red
                            Read-Host "按 Enter 继续"
                        }
                        Remove-Item $tempFile -Force -ErrorAction SilentlyContinue
                    }
                }
            }
        } else {
            Write-Host "Please manually copy driver files (inf format) to corresponding folders under $drvRoot" -ForegroundColor Yellow
        }
    } else {
        Write-Host "Driver download not available (aria2c missing and not in Dev mode)." -ForegroundColor Yellow
        Write-Host "You can manually place drivers in $drvRoot\对应型号" -ForegroundColor Yellow
    }
} else {
    Write-Host "DriverMap.json not available, skipping driver download." -ForegroundColor Yellow
    Write-Host "You can manually place drivers in $drvRoot\对应型号" -ForegroundColor Yellow
}

# ============================================================
# 完成
# ============================================================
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
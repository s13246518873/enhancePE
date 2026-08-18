<#
.SYNOPSIS
    RS Group PE Deployment Tool – Create Bootable USB (USB only)
.DESCRIPTION
    V6.0 – All menus are high-light arrow-key menus; aria2c uses default output.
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
$DevMode = $true   # 请按需修改

# 测试环境配置
$DevConfig = @{
    ESD = "http://192.168.1.110/chfs/shared/DEV/Win11_25h2_26200.9168_CN_JP_TW_EN_TH.esd"
    Zip = "http://192.168.1.110/chfs/shared/DEV/enhanced-pe-for-rs-master.zip"
    DriverMap = @{
        "Latitude_7320"              = "http://192.168.1.110/chfs/shared/DEV/Latitude-7320-Detachable-TCNRY_Win11_1.0_A10.exe"
        "Latitude_7320_Detachable"   = "http://192.168.1.110/chfs/shared/DEV/Latitude-7320-Detachable-TCNRY_Win11_1.0_A10.exe"
        "Dell_Prototype_QBM1250"     = "http://192.168.1.110/chfs/shared/DEV/win11_dellprolaptopse17pb13250arl_a15.zip"
        "Dell_Pro_13_Plus_PB13250"   = "http://192.168.1.110/chfs/shared/DEV/win11_dellprolaptopse17pb13250arl_a15.zip"
        "Dell_Pro_14_Plus_PB14250"   = "http://192.168.1.110/chfs/shared/DEV/win11_dellprolaptopse17pb13250arl_a15.zip"
        "Latitude_7340"              = "http://192.168.1.110/chfs/shared/DEV/win11_dellprolaptopse17pb13250arl_a15.zip"
        "Latitude_7350"              = "http://192.168.1.110/chfs/shared/DEV/win11_dellprolaptopse17pb13250arl_a15.zip"
        "Latitude_7450"              = "http://192.168.1.110/chfs/shared/DEV/win11_dellprolaptopse17pb13250arl_a15.zip"
    }
}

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
    Write-Host "RS Group PE Creator V6.0 (USB Only)"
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

# ----- 下载 PE 包（仍用 curl） -----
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

# ----- 复制 PE 到 USB（带进度刷新） -----
function Copy-PEToUSB {
    param([string]$SourceRoot, [string]$DestDrive)
    Write-Host "Copying PE files using Robocopy... (进度每1秒刷新)" -ForegroundColor Cyan
    $src = $SourceRoot.TrimEnd('\') + '\'
    $dst = $DestDrive.TrimEnd('\') + '\'
    $proc = Start-Process -FilePath "robocopy" -ArgumentList @($src, $dst, "/E", "/COPY:DAT", "/XD", "Drivers", "/R:0", "/W:0", "/NDL", "/NFL", "/NP") -PassThru -NoNewWindow
    while (-not $proc.HasExited) {
        Write-Host "." -NoNewline
        Start-Sleep -Seconds 1
    }
    Write-Host ""
    $exitCode = $proc.ExitCode
    if ($exitCode -ge 8) {
        Write-Host "Robocopy failed, exit code $exitCode" -ForegroundColor Red
        return $false
    }
    Write-Host "PE files copied." -ForegroundColor Green
    return $true
}

# ----- 高亮菜单函数 -----
function Show-Menu {
    param(
        [string[]]$Options,
        [string]$Title = "请选择（方向键 ↑↓ 移动，Enter 确认，Esc 取消）",
        [int]$DefaultIndex = 0
    )
    $selected = $DefaultIndex
    $key = $null
    while ($true) {
        Clear-Host
        Write-Host $Title -ForegroundColor Cyan
        Write-Host ("─" * $Title.Length) -ForegroundColor DarkGray
        for ($i = 0; $i -lt $Options.Count; $i++) {
            if ($i -eq $selected) {
                Write-Host "▶ $($Options[$i])" -ForegroundColor White -BackgroundColor DarkBlue
            } else {
                Write-Host "  $($Options[$i])"
            }
        }
        $key = $Host.UI.RawUI.ReadKey("NoEcho,IncludeKeyDown")
        switch ($key.VirtualKeyCode) {
            38 { $selected--; if ($selected -lt 0) { $selected = $Options.Count - 1 } }
            40 { $selected++; if ($selected -ge $Options.Count) { $selected = 0 } }
            13 { return $selected }
            27 { return -1 }
        }
    }
}

# ----- 简化 Y/N 菜单（使用高亮菜单） -----
function Get-YesNo {
    param([string]$Prompt)
    $options = @("Yes", "No")
    $result = Show-Menu -Options $options -Title "$Prompt (Yes/No)" -DefaultIndex 0
    return ($result -eq 0)  # 0 = Yes, 1 = No, -1 = Cancel -> 当作 No
}

# ----- 加载 DriverMap.json -----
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

# ----- 确保 aria2c 存在 -----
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

# ----- 使用 aria2c 下载（默认输出，不拦截） -----
function Download-WithAria2 {
    param([string]$Url, [string]$OutputFile, [string]$Aria2Path)
    if (-not (Test-Path $Aria2Path)) {
        Write-Host "ERROR: aria2c not found at $Aria2Path" -ForegroundColor Red
        Read-Host "按 Enter 继续"
        return $false
    }
    $outDir = [System.IO.Path]::GetDirectoryName($OutputFile)
    $outFile = [System.IO.Path]::GetFileName($OutputFile)
    if (-not (Test-Path $outDir)) {
        New-Item -ItemType Directory -Path $outDir -Force | Out-Null
    }
    Write-Host "Downloading using aria2c ..." -ForegroundColor Yellow
    $argList = @(
        "-c",
        "--summary-interval=1",
        "-x", "8",
        "-s", "8",
        "--auto-file-renaming=false",
        "--dir", $outDir,
        "-o", $outFile,
        $Url
    )
    Write-Host "Command: `"$Aria2Path`" $($argList -join ' ')" -ForegroundColor Gray
    # 直接运行，让 aria2c 输出自己的进度（不再拦截）
    & $Aria2Path $argList
    $exitCode = $LASTEXITCODE
    if ($exitCode -ne 0) {
        Write-Host "aria2c exited with code $exitCode" -ForegroundColor Red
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

# ----- 创建驱动文件夹 -----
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
$menuOptions = @()
for ($i=0; $i -lt $diskCount; $i++) {
    $d = $usbDisks[$i]
    $sizeGB = [math]::Round($d.Size/1GB,2)
    $menuOptions += "Disk $($d.Number) - $($d.FriendlyName) ($($sizeGB) GB)"
}
$choice = Show-Menu -Options $menuOptions -Title "Select USB disk (方向键移动，回车确认)" -DefaultIndex 0
if ($choice -eq -1) {
    Write-Host "Cancelled." -ForegroundColor Yellow
    exit
}
$SelectedDisk = $usbDisks[$choice]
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

# 4. Partitioning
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
# 加载 DriverMap.json
# ============================================================
$driverMap = Get-DriverMap -SourceRoot $SourceRoot -PeBootDrive $letter1

# ============================================================
# 安装 aria2c（如果存在 HTTP 源）
# ============================================================
$needAria2 = $false
if ($driverMap) {
    foreach ($entry in $driverMap) {
        $src = $null
        if ($DevMode -and $DevConfig.DriverMap.ContainsKey($entry.folder)) {
            $src = $DevConfig.DriverMap[$entry.folder]
        }
        if (-not $src) { $src = $entry.downloadUrl }
        if ($src -match '^https?://') { $needAria2 = $true; break }
    }
}
if ($Script:ESD_Source -match '^https?://') { $needAria2 = $true }

if ($needAria2) {
    $sevenZipPath = Join-Path $letter1 "bin\7z.exe"
    if (-not (Test-Path $sevenZipPath)) {
        Write-Host "7z.exe not found in E-PEBoot\bin, cannot install aria2." -ForegroundColor Red
        $aria2Path = $null
    } else {
        $aria2Path = Ensure-Aria2 -PeBootDrive $letter1 -SevenZipExe $sevenZipPath
        if (-not $aria2Path) {
            Write-Host "Failed to obtain aria2c. HTTP downloads will fail." -ForegroundColor Yellow
        }
    }
} else {
    $aria2Path = $null
}

# 创建 ISO 目录
$isoFolder = Join-Path $letter2 "ISO"
New-Item -ItemType Directory -Path $isoFolder -Force | Out-Null
Write-Host "Created ISO directory: $isoFolder" -ForegroundColor Green

# 创建驱动根目录
$drvRoot = Join-Path $letter2 "Drivers"
New-Item -ItemType Directory -Path $drvRoot -Force | Out-Null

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

# 8. 询问系统镜像
Write-Host ""
Write-Host "Do you want to download/copy system image (WIM/ESD) to USB?" -ForegroundColor Cyan
if (Get-YesNo "Download system image?") {
    if ($DevMode) {
        Write-Host "开发模式：将从 $Script:ESD_Source 获取 ESD。" -ForegroundColor Cyan
        $srcPath = $Script:ESD_Source
        $fileName = Split-Path $srcPath -Leaf
        $destFile = Join-Path $isoFolder $fileName
        if ($srcPath -match '^https?://') {
            if (-not $aria2Path) {
                Write-Host "aria2c not available, cannot download HTTP. Skipping." -ForegroundColor Red
            } else {
                if (Download-WithAria2 -Url $srcPath -OutputFile $destFile -Aria2Path $aria2Path) {
                    Write-Host "ESD 下载成功。" -ForegroundColor Green
                } else {
                    Write-Host "ESD 下载失败。" -ForegroundColor Red
                }
            }
        } else {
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
        }
    } else {
        # 生产模式：提供源选择菜单
        $srcOptions = @(
            "使用默认源: $($Script:ESD_Source)",
            "自定义源（手动输入路径/URL）"
        )
        $srcChoice = Show-Menu -Options $srcOptions -Title "Select source for system image" -DefaultIndex 0
        if ($srcChoice -eq -1) {
            Write-Host "Cancelled." -ForegroundColor Yellow
        } else {
            $srcPath = $null
            if ($srcChoice -eq 0) {
                $srcPath = $Script:ESD_Source
            } else {
                Write-Host "请输入源路径 (UNC, 本地路径, 或 HTTP/HTTPS URL):" -ForegroundColor White
                $srcPath = Read-Host
            }
            if (-not $srcPath) {
                Write-Host "No source specified, skipping." -ForegroundColor Yellow
            } else {
                $fileName = Split-Path $srcPath -Leaf
                if (-not $fileName) { $fileName = "image.esd" }
                $destFile = Join-Path $isoFolder $fileName
                if ($srcPath -match '^https?://') {
                    if (-not $aria2Path) {
                        Write-Host "aria2c not available, cannot download HTTP. Skipping." -ForegroundColor Red
                    } else {
                        if (Download-WithAria2 -Url $srcPath -OutputFile $destFile -Aria2Path $aria2Path) {
                            Write-Host "ESD 下载成功。" -ForegroundColor Green
                        } else {
                            Write-Host "ESD 下载失败。" -ForegroundColor Red
                        }
                    }
                } else {
                    if (Test-Path $srcPath) {
                        Write-Host "Copying $srcPath to $destFile ..." -ForegroundColor Yellow
                        Copy-Item -Path $srcPath -Destination $destFile -Force
                        if (Test-Path $destFile) {
                            Write-Host "ESD 复制成功。" -ForegroundColor Green
                        } else {
                            Write-Host "ESD 复制失败。" -ForegroundColor Red
                        }
                    } else {
                        Write-Host "Source path does not exist." -ForegroundColor Red
                    }
                }
            }
        }
    }
} else {
    Write-Host "Please manually copy *.wim or *.esd image file to $isoFolder" -ForegroundColor Yellow
}

# 9. 询问驱动下载（高亮菜单）
if ($driverMap) {
    $hasAnySource = $false
    foreach ($entry in $driverMap) {
        $src = $null
        if ($DevMode -and $DevConfig.DriverMap.ContainsKey($entry.folder)) {
            $src = $DevConfig.DriverMap[$entry.folder]
        }
        if (-not $src) { $src = $entry.downloadUrl }
        if ($src) { $hasAnySource = $true; break }
    }
    if (-not $hasAnySource) {
        Write-Host "No driver source URLs/paths available. Skipping driver download." -ForegroundColor Yellow
    } else {
        Write-Host ""
        Write-Host "Do you want to download drivers for specific models?" -ForegroundColor Cyan
        if (Get-YesNo "Download drivers?") {
            $menuItems = @()
            $displayList = @()
            foreach ($entry in $driverMap) {
                $displayName = if ($entry.displayName) { $entry.displayName } else { $entry.folder }
                $menuItems += "$displayName (folder: $($entry.folder))"
                $displayList += $entry
            }
            $menuItems += "Download ALL (all packages)"
            $menuItems += "Cancel"

            $choice = Show-Menu -Options $menuItems -Title "Select driver package" -DefaultIndex 0
            if ($choice -eq -1 -or $choice -eq ($menuItems.Count - 1)) {
                Write-Host "Driver download cancelled." -ForegroundColor Yellow
            } elseif ($choice -eq ($menuItems.Count - 2)) {
                # 下载全部
                Write-Host "Downloading all drivers..." -ForegroundColor Cyan
                $successCount = 0
                $sevenZip = Join-Path $letter1 "bin\7z.exe"
                foreach ($entry in $displayList) {
                    $src = $null
                    if ($DevMode -and $DevConfig.DriverMap.ContainsKey($entry.folder)) {
                        $src = $DevConfig.DriverMap[$entry.folder]
                    }
                    if (-not $src) { $src = $entry.downloadUrl }
                    if (-not $src) {
                        Write-Host "Skipping $($entry.folder) – no source specified." -ForegroundColor Yellow
                        continue
                    }

                    $destFolder = Join-Path $drvRoot $entry.folder
                    $fileName = [System.IO.Path]::GetFileName($src)
                    if (-not $fileName) { $fileName = "$($entry.folder).bin" }
                    $tempFile = Join-Path $env:TEMP $fileName
                    $downloadSuccess = $false

                    if ($src -match '^https?://') {
                        if (-not $aria2Path) {
                            Write-Host "Skipping $($entry.folder) – aria2c not available for HTTP." -ForegroundColor Red
                            continue
                        }
                        Write-Host "`nProcessing $($entry.displayName) (aria2c)..." -ForegroundColor Cyan
                        if (Download-WithAria2 -Url $src -OutputFile $tempFile -Aria2Path $aria2Path) {
                            $downloadSuccess = $true
                        } else {
                            Write-Host "下载失败，跳过此驱动。" -ForegroundColor Yellow
                            Read-Host "按 Enter 继续"
                        }
                    } else {
                        if (-not (Test-Path $src)) {
                            Write-Host "Skipping $($entry.folder) – source file not found: $src" -ForegroundColor Red
                            continue
                        }
                        Write-Host "`nProcessing $($entry.displayName) (local copy)..." -ForegroundColor Cyan
                        Copy-Item -Path $src -Destination $tempFile -Force
                        if (Test-Path $tempFile) {
                            $downloadSuccess = $true
                        } else {
                            Write-Host "复制失败: $src" -ForegroundColor Red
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
                Write-Host "Downloaded/extracted $successCount drivers." -ForegroundColor Green
            } else {
                # 下载单个
                $selectedEntry = $displayList[$choice]
                $destFolder = Join-Path $drvRoot $selectedEntry.folder
                $src = $null
                if ($DevMode -and $DevConfig.DriverMap.ContainsKey($selectedEntry.folder)) {
                    $src = $DevConfig.DriverMap[$selectedEntry.folder]
                }
                if (-not $src) { $src = $selectedEntry.downloadUrl }
                if (-not $src) {
                    Write-Host "No source for this entry." -ForegroundColor Red
                } else {
                    $fileName = [System.IO.Path]::GetFileName($src)
                    if (-not $fileName) { $fileName = "$($selectedEntry.folder).bin" }
                    $tempFile = Join-Path $env:TEMP $fileName
                    $downloadSuccess = $false

                    if ($src -match '^https?://') {
                        if (-not $aria2Path) {
                            Write-Host "aria2c not available, cannot download HTTP." -ForegroundColor Red
                        } else {
                            Write-Host "`nProcessing $($selectedEntry.displayName) (aria2c)..." -ForegroundColor Cyan
                            if (Download-WithAria2 -Url $src -OutputFile $tempFile -Aria2Path $aria2Path) {
                                $downloadSuccess = $true
                            } else {
                                Write-Host "下载失败，跳过此驱动。" -ForegroundColor Yellow
                                Read-Host "按 Enter 继续"
                            }
                        }
                    } else {
                        if (-not (Test-Path $src)) {
                            Write-Host "Source file not found: $src" -ForegroundColor Red
                        } else {
                            Write-Host "`nProcessing $($selectedEntry.displayName) (local copy)..." -ForegroundColor Cyan
                            Copy-Item -Path $src -Destination $tempFile -Force
                            if (Test-Path $tempFile) {
                                $downloadSuccess = $true
                            } else {
                                Write-Host "复制失败: $src" -ForegroundColor Red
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
            Write-Host "Please manually copy driver files to corresponding folders under $drvRoot" -ForegroundColor Yellow
        }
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
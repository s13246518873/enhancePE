$ErrorActionPreference = "SilentlyContinue"

# ============================================================
# FUNCTIONS
# ============================================================

function Show-Header {

    Clear-Host

    Write-Host ""
    Write-Host "===============================================================================" -ForegroundColor Cyan
    Write-Host "RS Group Computer Refresh Utility V10"
    Write-Host "===============================================================================" -ForegroundColor Cyan
    Write-Host ""
}

function Test-UEFI {

    try {

        $fw = Get-ItemProperty `
            -Path "HKLM:\SYSTEM\CurrentControlSet\Control"

        if ($fw.PEFirmwareType -ne 2) {

            Write-Host ""
            Write-Host "ERROR: System is not booted in UEFI mode." -ForegroundColor Red
            Write-Host ""
            Read-Host "Press Enter"
            exit
        }
    }
    catch {
        Write-Host "WARNING: Unable to verify UEFI mode."
    }
}

function Get-InternalDisks {

    try {

        Get-Disk |
        Where-Object {
            $_.BusType -ne "USB"
        }

    }
    catch {
        @()
    }
}

function Get-WindowsImages {

    $Images = @()

    $Drives = Get-PSDrive -PSProvider FileSystem

    foreach ($Drive in $Drives) {

        $Root = $Drive.Root

        if ($Root -match '^C:\\') { continue }
        if ($Root -match '^X:\\') { continue }

        Write-Host "Scanning $Root ..." -ForegroundColor Yellow

        try {

            Get-ChildItem `
                -Path $Root `
                -Recurse `
                -Force `
                -ErrorAction SilentlyContinue |

            Where-Object {

                !$_.PSIsContainer -and
                (
                    $_.Extension -ieq ".wim" -or
                    $_.Extension -ieq ".esd"
                ) -and
                (
                    $_.Name -ine "boot.wim"
                )

            } |

            ForEach-Object {

                Write-Host "Found: $($_.FullName)" -ForegroundColor Green

                $Images += $_
            }
        }
        catch {
        }
    }

    return ($Images | Sort-Object FullName -Unique)
}

# ============================================================
# START
# ============================================================

Show-Header

Test-UEFI

# ============================================================
# ROOT DETECTION
# ============================================================

$PERoot = $PSScriptRoot.Substring(0,2)

$DataRoot = ""

$Drives =
Get-PSDrive -PSProvider FileSystem |
Sort-Object Name

foreach($Drive in $Drives)
{
    $DriveLetter = $Drive.Name + ":"

    if($DriveLetter -eq "C:"){ continue }
    if($DriveLetter -eq "X:"){ continue }

    if($DriveLetter -ne $PERoot)
    {
        $DataRoot = $DriveLetter

        if(Test-Path ($DriveLetter + "\Drivers"))
        {
            break
        }
    }
}

if(:IsNullOrWhiteSpace($DataRoot))
{
    $DataRoot = "Unknown"
}

# ============================================================
# DEVICE MODEL
# ============================================================

$DeviceModel = "Unknown"

try {

    $DeviceModel =
        (Get-CimInstance Win32_ComputerSystem).Model

}
catch {
}
# ============================================================
# DRIVER DETECTION
# ============================================================

$DriverStatus = "Pending"
$DriverColor = "Yellow"

$STATUS=""
$DRIVER_MATCHED=""
$PACKAGE_EXISTS=""
$PACKAGE_DISPLAY_NAME=""
$PACKAGE_PATH=""
$INF_COUNT=""

# ============================================================
# WELCOME PAGE
# ============================================================

Show-Header

Write-Host "This is an internal RS Group deployment tool."
Write-Host ""
Write-Host "This utility is designed to restore approved"
Write-Host "RS Group corporate devices."
Write-Host ""
Write-Host "If you are not an authorized RS Group IT engineer,"
Write-Host "please power off this device immediately and contact"
Write-Host "your local RS Group IT support team."
Write-Host ""
Write-Host "Developer : Martin Shen"
Write-Host ""
Write-Host "===============================================================================" -ForegroundColor Cyan
Write-Host "SYSTEM INFORMATION"
Write-Host "===============================================================================" -ForegroundColor Cyan
Write-Host ""

Write-Host "PE Root      : $PERoot"
Write-Host "Data Root    : $DataRoot"
Write-Host ""
Write-Host "Your Device  : $DeviceModel"
Write-Host ""

Write-Host -NoNewline "Driver Check : "
Write-Host $DriverStatus -ForegroundColor $DriverColor

if($DriverColor -eq "Red")
{
    Write-Host ""
    Write-Host "Please install Driver manually later." -ForegroundColor Red

    if($DataRoot -ne "Unknown")
    {
        Write-Host "Or Manual add Driver into $DataRoot\Drivers" -ForegroundColor Yellow
    }
}

Write-Host ""
Read-Host "Press Enter to continue"

# ============================================================
# DISK SELECTION
# ============================================================

Show-Header

Write-Host "AVAILABLE INTERNAL DISKS"
Write-Host ""

$Disks = Get-InternalDisks

if(!$Disks)
{
    Write-Host "No internal disks found."
    Read-Host
    exit
}

foreach($Disk in $Disks)
{
    $SizeGB = :Round($Disk.Size / 1GB)

    Write-Host "$($Disk.Number) - $($Disk.FriendlyName) ($SizeGB GB)"
}

Write-Host ""

$DiskID = Read-Host "Enter Target Disk Number"

$TargetDisk =
    $Disks |
    Where-Object {
        $_.Number -eq [int]$DiskID
    }

if(!$TargetDisk)
{
    Write-Host "Invalid Disk."
    Read-Host
    exit
}

# ============================================================
# IMAGE SCAN
# ============================================================

Show-Header

Write-Host "Scanning For Windows Images..."
Write-Host ""

$Images = Get-WindowsImages

if($Images.Count -eq 0)
{
    Write-Host ""
    Write-Host "No Windows Image Found." -ForegroundColor Red
    Read-Host
    exit
}

Write-Host ""
Write-Host "AVAILABLE WINDOWS IMAGES"
Write-Host ""

for($i=0;$i -lt $Images.Count;$i++)
{
    Write-Host "$($i+1). $($Images[$i].FullName)"
}

Write-Host ""

if($Images.Count -eq 1)
{
    $InstallImage = $Images[0]

    Write-Host "Automatically Selected:"
    Write-Host $InstallImage.FullName
}
else
{
    $Choice = Read-Host "Select Image Number"

    $InstallImage = $Images[$Choice - 1]
}
# ============================================================
# DETERMINE DATA ROOT
# ============================================================

$DataRoot = Split-Path `
    $InstallImage.FullName `
    -Qualifier

# ============================================================
# DRIVER ENVIRONMENT
# ============================================================

$env:MEDIAROOT = $DataRoot
$env:DRIVERS_ROOT = Join-Path $DataRoot "Drivers"

# ============================================================
# DRIVER DETECTION
# ============================================================
$env:MEDIAROOT    = $DataRoot
$env:DRIVERS_ROOT = "$DataRoot\Drivers"
$env:EBOOT_LOGS   = "$DataRoot\Logs"
$DriverScript = ""

if(Test-Path "$PSScriptRoot\Driver.ps1")
{
    $DriverScript = "$PSScriptRoot\Driver.ps1"
}

if(!$DriverScript)
{
    if(Test-Path "$PSScriptRoot\EBOOT\Scripts\Driver.ps1")
    {
        $DriverScript = "$PSScriptRoot\EBOOT\Scripts\Driver.ps1"
    }
}

if($DriverScript)
{
    try
    {
        & powershell.exe `
            -ExecutionPolicy Bypass `
            -File $DriverScript `
            -Action Match |

        ForEach-Object {

            if($_ -match "=")
            {
                $Name,$Value = $_.Split("=",2)

                Set-Variable `
                    -Name $Name `
                    -Value $Value `
                    -Scope Script
            }
        }

        if(
            $STATUS -eq "OK" -and
            $DRIVER_MATCHED -eq "YES" -and
            $PACKAGE_EXISTS -eq "YES" -and
            $INF_COUNT -ne "0"
        )
        {
            $DriverStatus =
                "MATCHED - $PACKAGE_DISPLAY_NAME"

            $DriverColor = "Green"
        }
        else
        {
            $DriverStatus =
                "UNMATCHED / NOT FOUND"

            $DriverColor = "Red"
        }
    }
    catch
    {
        $DriverStatus =
            "DRIVER CHECK FAILED"

        $DriverColor = "Yellow"
    }
}
else
{
    $DriverStatus =
        "Driver.ps1 Not Found"

    $DriverColor = "Red"
}
# ============================================================
# IMAGE INDEX
# ============================================================
$WimInfo = dism /English /Get-WimInfo /WimFile:"$($InstallImage.FullName)"
$ImageCount = ($WimInfo | Select-String "^Index :").Count

if ($ImageCount -eq 1)
{
    $Index = 1
}
else
{
    Show-Header
    dism /Get-WimInfo /WimFile:"$($InstallImage.FullName)"
    Write-Host ""
    $Index = Read-Host "Enter Image Index"
}

#
#Show-Header
#
#dism /Get-WimInfo /WimFile:"$($InstallImage.FullName)"
#
#Write-Host ""
#
#$Index = Read-Host "Enter Image Index"
#
# ============================================================
# SUMMARY
# ============================================================

Show-Header

Write-Host "DEPLOYMENT SUMMARY"
Write-Host ""

Write-Host "Target Disk : $($TargetDisk.Number) - $($TargetDisk.FriendlyName)"
Write-Host "Image       : $($InstallImage.FullName)"
Write-Host "Index       : $Index"
Write-Host ""

Write-Host -NoNewline "Driver      : "
Write-Host $DriverStatus -ForegroundColor $DriverColor

Write-Host ""
Write-Host "###############################################################################" -ForegroundColor Red
Write-Host "# ALL EXISTING PARTITIONS WILL BE REMOVED                                    #" -ForegroundColor Red
Write-Host "# ALL DATA WILL BE PERMANENTLY LOST                                           #" -ForegroundColor Red
Write-Host "# THIS ACTION CANNOT BE UNDONE                                                #" -ForegroundColor Red
Write-Host "###############################################################################" -ForegroundColor Red
Write-Host ""

Write-Host ""
Write-Host "Type " -NoNewline
Write-Host "CONFIRM" -ForegroundColor Red -NoNewline
Write-Host " to continue"

$Confirm = Read-Host ">"

if($Confirm -ne "CONFIRM")
{
    Write-Host "Deployment cancelled." -ForegroundColor Yellow
    exit
}

# ============================================================
# PARTITION
# ============================================================

$DiskPartScript = @"
select disk $DiskID
clean
convert gpt

create partition efi size=260
format quick fs=fat32 label="System"
assign letter=S

create partition msr size=128

create partition primary
format quick fs=ntfs label="Windows"
assign letter=C

exit
"@

$DPFile = "$env:TEMP\diskpart.txt"

$DiskPartScript | Out-File $DPFile -Encoding ASCII

diskpart /s $DPFile

# ============================================================
# APPLY IMAGE
# ============================================================

Write-Host ""
Write-Host "Applying Windows Image..."
Write-Host ""

dism `
/Apply-Image `
/ImageFile:"$($InstallImage.FullName)" `
/Index:$Index `
/ApplyDir:C:\

if($LASTEXITCODE -ne 0)
{
    Write-Host ""
    Write-Host "Image Apply Failed."
    Read-Host
    exit
}

# ============================================================
# BCDBOOT
# ============================================================

Write-Host ""
Write-Host "Creating UEFI Boot Files..."
Write-Host ""

bcdboot C:\Windows /s S: /f UEFI

# ============================================================
# DRIVER INJECTION
# ============================================================

if(
    $DRIVER_MATCHED -eq "YES" -and
    $PACKAGE_EXISTS -eq "YES" -and
    (Test-Path $PACKAGE_PATH)
)
{
    Write-Host ""
    Write-Host "Injecting Drivers..."
    Write-Host "$PACKAGE_DISPLAY_NAME"
    Write-Host ""

    dism `
    /Image:C:\ `
    /Add-Driver `
    /Driver:"$PACKAGE_PATH" `
    /Recurse
}
else
{
    Write-Host ""
    Write-Host "No matched Driver Package. Skipping injection."
}

# ============================================================
# COMPLETE
# ============================================================

Write-Host ""
Write-Host "===============================================================================" -ForegroundColor Green
Write-Host "DEPLOYMENT COMPLETED SUCCESSFULLY" -ForegroundColor Green
Write-Host "===============================================================================" -ForegroundColor Green
Write-Host ""

$Action = Read-Host "Restart (R) / Shutdown (S) / Exit"

if($Action -ieq "R")
{
    wpeutil reboot
}

if($Action -ieq "S")
{
    wpeutil shutdown
}
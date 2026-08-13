# ============================================================
# RS Group Computer Refresh Utility
# Driver Package Detection Module
# Internal Version: V8
#
# Author: Martin Shen
# Email : martin.shen@rsgroup.com
#
# Internal Use Only
# ============================================================

param (
    [string]$Action = "Match",
    [string]$Model = ""
)

$ErrorActionPreference = "Stop"

# Capture this script's path before entering any function scope.
$script:DriverScriptPath = [string]$MyInvocation.MyCommand.Path

if ($null -eq $script:DriverScriptPath) {
    $script:DriverScriptPath = ""
}

$script:DriverScriptPath = $script:DriverScriptPath.Trim()

# ============================================================
# Common Functions
# ============================================================

function Clean-OutputValue {
    param (
        [object]$Value
    )

    if ($null -eq $Value) {
        return "Unknown"
    }

    $Text = [string]$Value
    $Text = $Text.Replace("`r", " ")
    $Text = $Text.Replace("`n", " ")
    $Text = $Text.Replace("|", "/")
    $Text = $Text.Trim()

    if ($Text.Length -eq 0) {
        return "Unknown"
    }

    return $Text
}

function Test-RequiredValue {
    param (
        [object]$Value
    )

    if ($null -eq $Value) {
        return $false
    }

    $Text = [string]$Value
    $Text = $Text.Trim()

    if ($Text.Length -eq 0) {
        return $false
    }

    return $true
}

function Normalize-ModelName {
    param (
        [string]$Value
    )

    if (-not (Test-RequiredValue $Value)) {
        return ""
    }

    $Normalized = [string]$Value
    $Normalized = $Normalized.ToUpper()
    $Normalized = $Normalized.Replace("DELL INC.", "")
    $Normalized = $Normalized.Replace("DELL INC", "")
    $Normalized = $Normalized.Replace("DELL COMPUTER CORPORATION", "")
    $Normalized = $Normalized -replace "[^A-Z0-9]", ""

    return $Normalized.Trim()
}

function Write-ErrorResult {
    param (
        [string]$Message
    )

    Write-Output "STATUS=ERROR"
    Write-Output "MESSAGE=$(Clean-OutputValue $Message)"
}

function Write-WarningResult {
    param (
        [string]$Message
    )

    Write-Output "STATUS=WARNING"
    Write-Output "MESSAGE=$(Clean-OutputValue $Message)"
}

# ============================================================
# Resolve Project Paths
# ============================================================
#
# Priority:
# 1. Use paths inherited from launcher.cmd.
# 2. Derive media root from Driver.ps1 location.
#
# Expected script path:
# <Media>:\EBOOT\Scripts\Driver.ps1
#
# Expected driver root:
# <Media>:\Drivers
#
# ============================================================

function Get-ProjectPaths {
    if ($script:DriverScriptPath.Length -eq 0) {
        throw "Unable to determine the Driver.ps1 file path."
    }

    if (-not (Test-Path -LiteralPath $script:DriverScriptPath)) {
        throw "Driver.ps1 path does not exist: $script:DriverScriptPath"
    }

$MediaRoot  = $env:MEDIAROOT
$DriversRoot = $env:DRIVERS_ROOT
$EbootLogs = $env:EBOOT_LOGS

# 如果 main.ps1 已经传入环境变量
if (Test-RequiredValue $MediaRoot)
{
    return @{
        MediaRoot   = $MediaRoot
        DriversRoot = $DriversRoot
        LogsRoot    = $EbootLogs
    }
}

# 兼容旧结构
$ScriptFolder = Split-Path `
    -Parent `
    -Path $script:DriverScriptPath

if ($ScriptFolder -match "\\EBOOT\\Scripts$")
{
    $MediaRoot = Split-Path `
        (Split-Path $ScriptFolder -Parent) `
        -Parent
}
elseif ($ScriptFolder -match "\\EBOOT$")
{
    $MediaRoot = Split-Path `
        -Parent `
        $ScriptFolder
}
else
{
    throw "Unable to determine the deployment media root."
}

if (-not $DriversRoot)
{
    $DriversRoot = Join-Path $MediaRoot "Drivers"
}

if (-not $EbootLogs)
{
    $EbootLogs = Join-Path $MediaRoot "Logs"
}

return @{
    MediaRoot   = $MediaRoot
    DriversRoot = $DriversRoot
    LogsRoot    = $EbootLogs
}

    if (-not (Test-RequiredValue $DetectedMediaRoot)) {
        throw "Unable to determine the deployment media root."
    }

    $MediaRoot = $env:MEDIAROOT
    $DriversRoot = $env:DRIVERS_ROOT
    $EbootLogs = $env:EBOOT_LOGS

    if (-not (Test-RequiredValue $MediaRoot)) {
        $MediaRoot = $DetectedMediaRoot
    }

    if (-not (Test-RequiredValue $DriversRoot)) {
        $DriversRoot = Join-Path `
            -Path $MediaRoot `
            -ChildPath "Drivers"
    }

    if (-not (Test-RequiredValue $EbootLogs)) {
        $EbootLogs = Join-Path `
            -Path $DetectedEbootRoot `
            -ChildPath "Logs"
    }

    return @{
        MediaRoot  = $MediaRoot
        DriversRoot = $DriversRoot
        LogsRoot   = $EbootLogs
    }
}

# ============================================================
# Get Current Device Model
# ============================================================

function Get-CurrentDeviceModel {
    if (Test-RequiredValue $Model) {
        return $Model.Trim()
    }

    $ComputerSystem = Get-CimInstance `
        -ClassName Win32_ComputerSystem

    $DetectedModel = [string]$ComputerSystem.Model
    $DetectedModel = $DetectedModel.Trim()

    if (-not (Test-RequiredValue $DetectedModel)) {
        throw "Unable to detect the current device model."
    }

    return $DetectedModel
}

# ============================================================
# Driver Package Mapping
# ============================================================
#
# Package priority:
# 1. Exact model match
# 2. Explicit alias match
# 3. Latitude 7x30 family fallback
# 4. No matching package
#
# ============================================================

function Get-DriverPackageMapping {
    param (
        [string]$DeviceModel
    )

    $NormalizedModel = Normalize-ModelName $DeviceModel

    # Dell Pro 13 Plus PB13250
    if (
        $NormalizedModel -eq "DELLPRO13PLUSB13250" -or
        $NormalizedModel -eq "DELLPRO13PLUSPB13250" -or
        $NormalizedModel -eq "PRO13PLUSPB13250" -or
        $NormalizedModel -eq "PB13250"
    ) {
        return @{
            Folder = "Dell_Pro_13_Plus_PB13250"
            MatchType = "EXACT"
            DisplayName = "Dell Pro 13 Plus PB13250"
        }
    }

    # Dell Pro 14 Plus PB14250
    if (
        $NormalizedModel -eq "DELLPRO14PLUSPB14250" -or
        $NormalizedModel -eq "PRO14PLUSPB14250" -or
        $NormalizedModel -eq "PB14250"
    ) {
        return @{
            Folder = "Dell_Pro_14_Plus_PB14250"
            MatchType = "EXACT"
            DisplayName = "Dell Pro 14 Plus PB14250"
        }
    }

    # Dell Prototype / Pro Tower QBM1250
    if (
        $NormalizedModel -eq "DELLPROTOTYPEQBM1250" -or
        $NormalizedModel -eq "DELLPROTOWERQBM1250" -or
        $NormalizedModel -eq "PROTOWERQBM1250" -or
        $NormalizedModel -eq "QBM1250"
    ) {
        return @{
            Folder = "Dell_Prototype_QBM1250"
            MatchType = "ALIAS"
            DisplayName = "Dell QBM1250"
        }
    }

    # Latitude 7320 Detachable must be checked before Latitude 7320.
    if (
        $NormalizedModel -eq "LATITUDE7320DETACHABLE" -or
        $NormalizedModel -eq "DELLLATITUDE7320DETACHABLE"
    ) {
        return @{
            Folder = "Latitude_7320_Detachable"
            MatchType = "EXACT"
            DisplayName = "Dell Latitude 7320 Detachable"
        }
    }

    # Latitude 7320
    if (
        $NormalizedModel -eq "LATITUDE7320" -or
        $NormalizedModel -eq "DELLLATITUDE7320"
    ) {
        return @{
            Folder = "Latitude_7320"
            MatchType = "EXACT"
            DisplayName = "Dell Latitude 7320"
        }
    }

    # Latitude 7340
    if (
        $NormalizedModel -eq "LATITUDE7340" -or
        $NormalizedModel -eq "DELLLATITUDE7340"
    ) {
        return @{
            Folder = "Latitude_7340"
            MatchType = "EXACT"
            DisplayName = "Dell Latitude 7340"
        }
    }

    # Latitude 7350
    if (
        $NormalizedModel -eq "LATITUDE7350" -or
        $NormalizedModel -eq "DELLLATITUDE7350"
    ) {
        return @{
            Folder = "Latitude_7350"
            MatchType = "EXACT"
            DisplayName = "Dell Latitude 7350"
        }
    }

    # Latitude 7450
    if (
        $NormalizedModel -eq "LATITUDE7450" -or
        $NormalizedModel -eq "DELLLATITUDE7450"
    ) {
        return @{
            Folder = "Latitude_7450"
            MatchType = "EXACT"
            DisplayName = "Dell Latitude 7450"
        }
    }

    # Latitude 7x30 family fallback.
    # Used only when no exact model package matched.
    if (
        $NormalizedModel -match "^DELLLATITUDE7[0-9]30$" -or
        $NormalizedModel -match "^LATITUDE7[0-9]30$"
    ) {
        return @{
            Folder = "Latitude_7x30"
            MatchType = "FAMILY"
            DisplayName = "Dell Latitude 7x30 Family"
        }
    }

    return $null
}

# ============================================================
# Get Driver Package Statistics
# ============================================================

function Get-DriverPackageStatistics {
    param (
        [string]$PackagePath
    )

    $InfCount = 0
    $DirectoryCount = 0
    $TotalBytes = 0

    if (-not (Test-Path -LiteralPath $PackagePath)) {
        return @{
            InfCount = 0
            DirectoryCount = 0
            TotalBytes = 0
            SizeMB = "0.00"
        }
    }

    $Files = Get-ChildItem `
        -LiteralPath $PackagePath `
        -Recurse `
        -File `
        -ErrorAction SilentlyContinue

    $Directories = Get-ChildItem `
        -LiteralPath $PackagePath `
        -Recurse `
        -Directory `
        -ErrorAction SilentlyContinue

    foreach ($File in $Files) {
        $TotalBytes += [uint64]$File.Length

        if ($File.Extension -eq ".inf") {
            $InfCount++
        }
    }

    if ($null -ne $Directories) {
        $DirectoryCount = @($Directories).Count
    }

    $SizeMB = "{0:0.00}" -f (
        $TotalBytes / 1048576
    )

    return @{
        InfCount = $InfCount
        DirectoryCount = $DirectoryCount
        TotalBytes = $TotalBytes
        SizeMB = $SizeMB
    }
}

# ============================================================
# Match Current Device to Driver Package
# ============================================================

function Find-MatchingDriverPackage {
    $Paths = Get-ProjectPaths
    $DeviceModel = Get-CurrentDeviceModel
    $NormalizedModel = Normalize-ModelName $DeviceModel

    Write-Output "DEVICE_MODEL=$(Clean-OutputValue $DeviceModel)"
    Write-Output "NORMALIZED_MODEL=$(Clean-OutputValue $NormalizedModel)"
    Write-Output "DRIVERS_ROOT=$(Clean-OutputValue $Paths.DriversRoot)"

    if (-not (Test-Path -LiteralPath $Paths.DriversRoot)) {
        Write-WarningResult (
            "Drivers root directory was not found. " +
            "Windows deployment can continue without offline driver injection."
        )

        Write-Output "DRIVER_MATCHED=NO"
        Write-Output "MATCH_TYPE=NONE"
        Write-Output "PACKAGE_FOLDER=Unknown"
        Write-Output "PACKAGE_PATH=Unknown"
        Write-Output "PACKAGE_EXISTS=NO"
        Write-Output "INF_COUNT=0"
        Write-Output "PACKAGE_SIZE_MB=0.00"
        exit 0
    }

    $Mapping = Get-DriverPackageMapping `
        -DeviceModel $DeviceModel

    if ($null -eq $Mapping) {
        Write-WarningResult (
            "No matching driver package is configured for this device. " +
            "Windows deployment can continue without offline driver injection."
        )

        Write-Output "DRIVER_MATCHED=NO"
        Write-Output "MATCH_TYPE=NONE"
        Write-Output "PACKAGE_FOLDER=Unknown"
        Write-Output "PACKAGE_PATH=Unknown"
        Write-Output "PACKAGE_EXISTS=NO"
        Write-Output "INF_COUNT=0"
        Write-Output "PACKAGE_SIZE_MB=0.00"
        exit 0
    }

    $PackageFolder = [string]$Mapping.Folder

    $PackagePath = Join-Path `
        -Path $Paths.DriversRoot `
        -ChildPath $PackageFolder

    Write-Output "MATCH_TYPE=$(Clean-OutputValue $Mapping.MatchType)"
    Write-Output "PACKAGE_DISPLAY_NAME=$(Clean-OutputValue $Mapping.DisplayName)"
    Write-Output "PACKAGE_FOLDER=$(Clean-OutputValue $PackageFolder)"
    Write-Output "PACKAGE_PATH=$(Clean-OutputValue $PackagePath)"

    if (-not (Test-Path -LiteralPath $PackagePath)) {
        Write-WarningResult (
            "A driver package mapping exists, but the package folder " +
            "was not found. Windows deployment can continue without " +
            "offline driver injection."
        )

        Write-Output "DRIVER_MATCHED=YES"
        Write-Output "PACKAGE_EXISTS=NO"
        Write-Output "INF_COUNT=0"
        Write-Output "PACKAGE_SIZE_MB=0.00"
        exit 0
    }

    $Statistics = Get-DriverPackageStatistics `
        -PackagePath $PackagePath

    Write-Output "DRIVER_MATCHED=YES"
    Write-Output "PACKAGE_EXISTS=YES"
    Write-Output "INF_COUNT=$($Statistics.InfCount)"
    Write-Output "PACKAGE_SIZE_MB=$($Statistics.SizeMB)"

    if ($Statistics.InfCount -eq 0) {
        Write-WarningResult (
            "The matching driver package folder exists, but it contains " +
            "no INF driver files. Windows deployment can continue without " +
            "offline driver injection."
        )

        exit 0
    }

    Write-Output "STATUS=OK"
    Write-Output "MESSAGE=Matching driver package is available."
    exit 0
}

# ============================================================
# List Driver Package Folders
# ============================================================

function Get-DriverPackageList {
    $Paths = Get-ProjectPaths

    Write-Output "DRIVERS_ROOT=$(Clean-OutputValue $Paths.DriversRoot)"

    if (-not (Test-Path -LiteralPath $Paths.DriversRoot)) {
        Write-WarningResult "Drivers root directory was not found."
        Write-Output "COUNT=0"
        exit 0
    }

    $Folders = Get-ChildItem `
        -LiteralPath $Paths.DriversRoot `
        -Directory `
        -ErrorAction SilentlyContinue |
        Sort-Object -Property Name

    Write-Output "STATUS=OK"

    $Count = 0

    foreach ($Folder in $Folders) {
        $Statistics = Get-DriverPackageStatistics `
            -PackagePath $Folder.FullName

        Write-Output (
            "PACKAGE=" +
            (Clean-OutputValue $Folder.Name) + "|" +
            (Clean-OutputValue $Folder.FullName) + "|" +
            $Statistics.InfCount + "|" +
            $Statistics.SizeMB
        )

        $Count++
    }

    Write-Output "COUNT=$Count"
    exit 0
}

# ============================================================
# Main Action Router
# ============================================================

try {
    if (-not (Test-RequiredValue $Action)) {
        throw "Driver.ps1 action was not specified."
    }

    $NormalizedAction = $Action.Trim().ToUpper()

    switch ($NormalizedAction) {
        "MATCH" {
            Find-MatchingDriverPackage
            break
        }

        "LIST" {
            Get-DriverPackageList
            break
        }

        default {
            throw "Unsupported Driver.ps1 action: $Action"
        }
    }

    exit 0
}
catch {
    $ErrorMessage = [string]$_.Exception.Message
    $ErrorMessage = $ErrorMessage.Replace("`r", " ")
    $ErrorMessage = $ErrorMessage.Replace("`n", " ")
    $ErrorMessage = $ErrorMessage.Trim()

    if ($ErrorMessage.Length -eq 0) {
        $ErrorMessage = "Unknown PowerShell error"
    }

    Write-ErrorResult $ErrorMessage
    exit 1
}
#Requires -RunAsAdministrator
$ErrorActionPreference = 'Stop'

function Show-Header {
    Clear-Host
    Write-Host '============================================================' -ForegroundColor Cyan
    Write-Host 'RS Group USB Boot Creator' -ForegroundColor Cyan
    Write-Host '============================================================' -ForegroundColor Cyan
    Write-Host ''
}

Show-Header
Write-Host 'This utility creates a bootable USB deployment media.'
Write-Host 'Please run this tool as Administrator.' -ForegroundColor Yellow
Write-Host ''
Read-Host 'Press Enter to continue'

Show-Header
Write-Host 'AVAILABLE USB DEVICES'
Write-Host ''
$UsbDisks = Get-Disk | Where-Object {$_.BusType -eq 'USB'}
if(!$UsbDisks){ Write-Host 'No USB disks found.' -ForegroundColor Red; exit }
$UsbDisks | ForEach-Object {
 $size=[math]::Round($_.Size/1GB)
 Write-Host ("Disk {0} - {1} ({2} GB)" -f $_.Number,$_.FriendlyName,$size)
}
$DiskID=Read-Host 'Enter USB Disk Number'

Write-Host ''
Write-Host '###############################################################################' -ForegroundColor Red
Write-Host '# ALL EXISTING PARTITIONS WILL BE REMOVED                                    #' -ForegroundColor Red
Write-Host '# ALL DATA WILL BE LOST                                                       #' -ForegroundColor Red
Write-Host '###############################################################################' -ForegroundColor Red
Write-Host 'Type ' -NoNewline
Write-Host 'CONFIRM' -ForegroundColor White -BackgroundColor Red -NoNewline
Write-Host ' to continue'
$Confirm=Read-Host '>'
if($Confirm -ne 'CONFIRM'){ exit }

$dp=@"
select disk $DiskID
clean
convert gpt
create partition primary size=1024
format quick fs=fat32 label="E-PEBoot"
assign
create partition primary
format quick fs=ntfs label="E-Data"
assign
exit
"@

$dpFile="$env:TEMP\peboot_usb.txt"
$dp | Out-File $dpFile -Encoding ascii
DiskPart /s $dpFile

Start-Sleep 5
$Boot=((Get-Volume | ? FileSystemLabel -eq 'E-PEBoot').DriveLetter)+':'
$Data=((Get-Volume | ? FileSystemLabel -eq 'E-Data').DriveLetter)+':'

robocopy $PSScriptRoot $Boot /E /R:1 /W:1

New-Item "$Data\ISO" -ItemType Directory -Force | Out-Null
$models=@('Dell_Pro_13_Plus_PB13250','Dell_Pro_14_Plus_PB14250','Latitude_7320','Latitude_7330','Latitude_7340','Latitude_7350')
foreach($m in $models){ New-Item "$Data\Drivers\$m" -ItemType Directory -Force | Out-Null }

@'
# E-PEBoot
This is the boot partition of the USB deployment tool.
Do not store user data here.
Do not modify or delete boot files.
'@ | Set-Content "$Boot\README.md"

@'
# E-Data
Place install.wim or install.esd in ISO folder.

Driver folder naming must match supported model names exactly.

Supported driver contents:
- INF
- CAT
- SYS

Not supported:
- EXE
- MSI
- ZIP

Driver installation logic:
1. Detect device model.
2. Match exact model folder.
3. Use extracted INF drivers.
4. Inject drivers offline during deployment.
'@ | Set-Content "$Data\README.md"

Write-Host ''
Write-Host 'USB creation completed successfully.' -ForegroundColor Green

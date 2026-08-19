# Enhanced PE

This project provides a complete one-click solution for creating an enhanced Windows PE bootable USB drive. Through automated scripts, users can easily perform downloading, partitioning, file deployment, and driver directory creation.

## 📋 Project Overview

Enhanced PE is an automation tool designed to deploy Windows PE (Preinstallation Environment) to a USB drive. It supports a dual-partition architecture, including a boot partition and a data partition, while providing intelligent downloading and real-time progress display.

**Key Features:**
- Fully automated USB creation process
- Dual-partition design (E-PEBoot and E-Data)
- Intelligent download with automatic retry
- Real-time progress display
- Optional ESD image deployment
- Stable disk serial number tracking

## 🏗️ Software Architecture

```text
Repository Root/
├── Boot/                    # BIOS boot-related files
│   ├── BCD                  # Boot Configuration Data
│   ├── Fonts/               # Boot font files
│   └── Resources/           # Boot resource files
├── EBoot/                   # Enhanced boot scripts
│   ├── Driver.ps1           # Driver configuration script
│   ├── Launch.cmd           # Launch command script
│   └── Main.ps1             # Main application script
├── EFI/                     # UEFI boot-related files
│   ├── Boot/                # EFI boot files
│   └── Microsoft/Boot/      # Microsoft boot configuration
├── Sources/                 # PE system files (split archives)
│   └── boot.7z.001~064      # Multi-part archive files
├── bin/                     # Utility tools and scripts
│   ├── 7z.exe               # 7-Zip compression tool
│   ├── 7z.dll               # 7-Zip dynamic library
│   ├── aria2c.exe           # Download acceleration tool
│   ├── oscdimg.exe          # ISO image creation tool
│   └── Create-PEBootUSBv3.ps1  # Main PowerShell script
├── bootmgr                  # BIOS boot manager
├── bootmgr.efi              # UEFI boot manager
└── create-usb.cmd           # USB creation command script

🚀 Quick Start
System Requirements
Windows 10 / 11 (64-bit)
Administrator privileges
Internet connection (required for the initial PE package download)
USB flash drive (minimum 8 GB, 16 GB or larger recommended)
Installation Steps

Obtain the Script File

Download the Create-PE-USB.bat batch file from the repository's bin directory.

Store Locally

Save the .bat file to any local directory (for example, the Desktop).

Run as Administrator

Right-click the batch file and select Run as administrator.

Confirm the Operation

Follow the on-screen prompts to select the target USB disk and enter CONFIRM to acknowledge data deletion.

Wait for Completion

The script will automatically perform all required operations (typically 5 to 15 minutes, depending on network speed and USB performance).

Deployment Complete

Once completed, the USB drive is ready to boot target devices.

⚙️ Configure Internal ESD Deployment (Optional)

If you want to automatically copy a Windows image (.esd) from an internal company network share, edit the bin/Create-PEBootUSBv3.ps1 script:

PowerShell
1
$Script:ESD_Source = "\\ServerIP\SharedFolder\FileName.esd"
2
``
Show more lines

The script will automatically verify that the E-Data partition has at least 8 GB of free space and will use Robocopy to display copy progress.

📂 Directory Structure Description
Boot Files
Directory/File	DescriptionBoot/	BIOS mode boot files (BCD, fonts, bootmgr)
EFI/	UEFI mode boot files (bootx64.efi, BCD)
bootmgr	Main BIOS boot manager file
bootmgr.efi	Main UEFI boot manager file
PE System Files
Directory/File	DescriptionSources/boot.7z.*	Windows PE system files (split archives, 64 parts total)
EBoot/	Enhanced functionality scripts (driver configuration, boot menu)
Utility Programs
File	Descriptionbin/7z.exe	7-Zip compression/extraction tool
bin/7z.dll	7-Zip support library
bin/aria2c.exe	Multi-threaded download utility
bin/oscdimg.exe	ISO image creation utility
📜 Version History
Version	Major Updatesv3.8	Fixed USB selection input validation issues; changed partition label to E-PEBoot; implemented disk serial number tracking
v3.7	Fixed DiskPart syntax errors and improved error messages
v3.6	Added disk serial number tracking for improved stability
v3.5	Added comprehensive progress display (download, PE deployment, ESD copy)
v3.0	English user interface and stable partitioning logic
⚠️ Important Notes
Data Safety
Creating the USB drive will erase all existing partitions. Be sure to back up any important data beforehand.

Privilege Requirements

Partitioning operations require administrator privileges. Always run the tool as an administrator.

Network Requirements

The initial run downloads approximately 100 to 200 MB of PE package files. Ensure a stable network connection.

Antivirus Software

Some antivirus products may mistakenly flag 7z.exe or aria2c.exe. Add them to the trusted list or temporarily disable antivirus protection if necessary.
📧 Technical Support

Happy Deploying! 🚀

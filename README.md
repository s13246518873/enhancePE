RS Group Enhanced PE Bootable USB Creator
本项目提供一套自动化工具，用于快速创建 RS Group 增强版 Windows PE 启动 U 盘。
只需双击一个批处理文件，即可自动完成下载、分区、格式化、文件复制和驱动目录创建，极大简化部署流程。

功能特点
一键制作：用户只需双击 Create-PE-USB.bat，无需手动操作 PowerShell 或 diskpart。

双分区结构：

E-PEBoot（FAT32，约 1GB）：存放 PE 启动文件，可直接 UEFI 启动。

E-Data（NTFS，剩余空间）：存放驱动目录（Drivers）和 ISO 文件夹（可放置系统镜像）。

全流程自动化：

从 Gitee 下载 PE 压缩包（ZIP 格式）。

自动解压并合并 boot.wim（处理分割文件）。

使用 robocopy 复制 PE 文件并显示进度。

创建六种机型的驱动文件夹（Dell/ Latitude 系列）。

可选从内网 SMB 共享复制 ESD 镜像文件（需配置路径）。

稳定可靠：

使用磁盘序列号追踪，避免盘符变化导致的错误。

提供清晰的状态提示和错误原因说明。

语言：全英文界面，适合跨国团队。

使用方法
系统要求
Windows 10 / Windows 11（64 位）

管理员权限（U 盘分区需要）

网络连接（用于从 Gitee 下载 PE 压缩包）

USB 闪存盘（容量 ≥ 8GB，推荐 16GB 以上）

快速开始
从本仓库的 bin 目录下载 Create-PE-USB.bat 文件。

将 .bat 文件放在任意本地文件夹（例如桌面）。

以管理员身份运行（右键点击文件，选择“以管理员身份运行”）。

按屏幕提示选择目标 USB 磁盘，输入 CONFIRM 确认清除数据。

脚本将自动执行以下步骤：

下载 PE 压缩包

分区并格式化 U 盘

合并 boot.wim

复制 PE 文件到 E-PEBoot 分区

在 E-Data 分区创建 Drivers 及子目录

（可选）从内网共享复制 ESD 镜像到 ISO 文件夹

完成后，U 盘即可用于启动设备。

配置内网 ESD 复制（可选）
如需自动从内网 SMB 共享复制系统镜像（.esd），请修改 Create-PEBootUSBv3.8.ps1 脚本开头的 $Script:ESD_Source 变量，指向您的共享路径，例如：

powershell
$Script:ESD_Source = "\\192.168.1.100\share\Win11.esd"
脚本会检查 E-Data 分区是否有 ≥ 8GB 空闲空间，并使用 robocopy 显示复制进度。

文件结构
text
仓库根目录/
├── bin/
│   ├── Create-PE-USB.bat          # 用户启动入口
│   └── Create-PEBootUSBv3.8.ps1   # 主 PowerShell 脚本
├── README.md                       # 本文件
└── LICENSE                         # 许可证
版本历史
v3.8（最新）
修复 USB 选择输入验证错误

强制数组化磁盘列表，确保 .Count 正确

分区标签改为 E-PEBoot

移除 offline/online 命令，解决可移动磁盘不支持的问题

使用 rescan + 序列号追踪，避免盘符变化

v3.7
修复 diskpart 语法错误

改进错误提示

v3.6
加入磁盘序列号追踪

v3.5
全面进度显示（下载、PE复制、ESD复制）

v3.0
英文界面，稳定分区

注意事项
数据丢失风险：制作 U 盘会清除所有现有分区，请务必提前备份重要数据。

管理员权限：分区操作需要管理员权限，请务必以管理员身份运行。

网络需求：首次运行需从 Gitee 下载约 100-200 MB 的 PE 压缩包，请确保网络畅通。

防病毒软件：部分防病毒软件可能误报 curl.exe 或 7z.exe，请添加信任或暂时禁用。

许可证
本项目仅限 RS Group 内部使用，未经授权不得外传。

如有问题，请联系开发团队或提交 Issue。
Happy Deploying! 🚀
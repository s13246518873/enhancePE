RS Group Enhanced PE Bootable USB Creator
一键创建 RS Group 增强版 Windows PE 启动 U 盘，自动化完成下载、分区、文件复制和驱动目录创建。

https://img.shields.io/badge/version-v3.8-brightgreen https://img.shields.io/badge/platform-Windows-blue https://img.shields.io/badge/license-Internal-red

📌 功能特点
全自动流程：双击批处理文件即可完成所有操作，无需手动输入 PowerShell 命令。

双分区结构：

E-PEBoot（FAT32，~1 GB） – 存放 PE 启动文件，支持 UEFI 引导。

E-Data（NTFS，剩余空间） – 存放驱动目录和 ISO 镜像文件夹。

智能下载：从 Gitee 自动下载 PE 压缩包，并支持断点重试。

进度可视化：所有大型文件复制（下载、PE 复制、ESD 复制）均显示实时进度。

稳定识别：使用磁盘序列号追踪，避免因盘符变化导致的错误。

可选 ESD 复制：支持从内网 SMB 共享自动复制系统镜像（.esd）到 E-Data 分区的 ISO 目录，并自动检查空间。

🚀 快速开始
系统要求
Windows 10 / 11（64 位）

管理员权限

网络连接（首次下载 PE 包）

USB 闪存盘（容量 ≥ 8 GB，推荐 16 GB 以上）

步骤
从本仓库的 bin 目录下载 Create-PE-USB.bat。

将 .bat 文件放在本地任意目录（如桌面）。

右键点击 → 以管理员身份运行。

按屏幕提示选择目标 USB 磁盘，输入 CONFIRM 确认清除数据。

等待脚本自动完成所有操作（约 5~15 分钟，取决于网络和 USB 速度）。

完成后，U 盘即可用于启动设备。

⚙️ 配置内网 ESD 复制（可选）
如果希望自动从公司内网共享复制系统镜像（.esd），请编辑 Create-PEBootUSBv3.8.ps1 脚本，修改以下变量：

powershell
$Script:ESD_Source = "\\服务器IP\共享文件夹\文件名.esd"
脚本会自动检查 E-Data 分区是否有 ≥8 GB 空闲空间，并使用 robocopy 显示复制进度。

📂 文件结构
text
仓库根目录/
├── bin/
│   ├── Create-PE-USB.bat          # 用户启动入口（双击运行）
│   └── Create-PEBootUSBv3.8.ps1   # 主 PowerShell 脚本
├── README.md                       # 本文件
└── LICENSE                         # 许可证（内部使用）
📜 版本历史
版本	主要更新
v3.8	修复 USB 选择输入验证错误；分区标签改为 E-PEBoot；移除 offline/online 命令；使用 rescan + 序列号追踪。
v3.7	修复 diskpart 语法错误，改进错误提示。
v3.6	加入磁盘序列号追踪，提高稳定性。
v3.5	全面添加进度显示（下载、PE复制、ESD复制）。
v3.0	英文界面，稳定分区逻辑。
⚠️ 注意事项
数据丢失风险：制作 U 盘会清除所有现有分区，请务必提前备份重要数据。

管理员权限：分区操作需要管理员权限，请务必以管理员身份运行。

网络需求：首次运行需从 Gitee 下载约 100~200 MB 的 PE 压缩包，请确保网络畅通。

防病毒软件：部分防病毒软件可能误报 curl.exe 或 7z.exe，请添加信任或暂时禁用。

📧 支持
如有问题或建议，请联系 RS Group IT 支持团队。

Happy Deploying！ 🚀
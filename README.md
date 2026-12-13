# Windows 10 企业版 LTSC 2021 办公预装版

简体中文 64 位，基于 Windows 10 企业版 LTSC 2021 正式版。2026 年 12 月 13 日封装，含 14 款常用软件。完成 Windows 首次设置后即可打开应用。请使用自己的 Windows 授权，软件按各自的许可使用。

| 要做的事 | 选择的文件 | 大小 |
| --- | --- | --- |
| 在 PE 中用 DiskGenius 手动分区，然后用系统部署工具安装 | `install.wim`，索引 **1** | 9.74 GB |
| 制作支持 UEFI 和传统 BIOS 的 Windows 安装盘 | `Win10-LTSC-2021-x64-zhCN-Preinstalled.iso` | 10.71 GB |

两种方式安装的是同一套系统。只需选一种。保存位置请使用 NTFS 或 exFAT，FAT32 无法容纳单个镜像。

[安装与测试说明](docs/使用说明.txt) · [预装软件清单](docs/预装软件清单.csv) · [镜像校验值](docs/SHA256.txt) · [安装包来源](docs/Packages.json)

## 桌面与应用

![新用户首次进入桌面的虚拟机实测截图](docs/screenshots/desktop.png)

微信、QQ、企业微信、钉钉、WPS 个人版、Chrome、百度网盘、夸克网盘、ToDesk、Everything、PixPin 和 PotPlayer 已有桌面入口。7-Zip 位于开始菜单。用 Win + 空格切换豆包输入法。首次启动软件可能需要登录或同意使用条款。

[WPS 首次启动](docs/screenshots/wps.png) · [输入法切换](docs/screenshots/keyboard.png) · [BIOS 启动](docs/screenshots/bios.png) · [UEFI 启动](docs/screenshots/uefi.png)

## 安装提醒

- 先备份数据。系统没有自动分区脚本。若只需要一个可见的 C 盘，请在 PE 中保留必要的隐藏引导分区和恢复分区，其余空间按需分配。
- 夸克网盘由官方安装包直接部署，无独立卸载项和 Office 插件。ToDesk 未绑定账户，无预设远控密码。首次联网后请检查远程访问设置。
- 系统底包为 19044.1288，未集成后续累积更新。安装后请尽快更新并激活。[微软列出的支持结束日期](https://learn.microsoft.com/zh-cn/lifecycle/products/windows-10-enterprise-ltsc-2021)为 2027 年 1 月 12 日。

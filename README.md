# Windows 10 企业版 LTSC 2021 办公预装版

简体中文 64 位，基于 Windows 10 企业版 LTSC 2021 正式版。2026 年 12 月 13 日封装，含 14 款常用软件。完成 Windows 首次设置后即可打开应用。请使用自己的 Windows 授权，软件按各自的许可使用。

**[下载 LTSC-Downloader.exe](https://github.com/onsjkqufrtxcxmob-lgtm/win-10-ltsc/releases/download/v2026.12.13/LTSC-Downloader.exe)**　·　[打开 Release](https://github.com/onsjkqufrtxcxmob-lgtm/win-10-ltsc/releases/tag/v2026.12.13)

下载工具 v1.1 支持免登录下载。它会按所选格式下载所需数据、自动合并并核对 SHA-256。完成后，保存文件夹中得到一个完整镜像。Release 中的 `data-*.bin` 供工具自动读取，请保留全部数据文件。

1. 在 Windows 10 或 11 的 64 位电脑上运行下载工具，选 **WIM** 或 **ISO**，点击 **选择位置并下载**。所在分区建议预留 12 GB。
2. 仓库公开时，工具直接通过 HTTPS 下载，无需登录或安装 GitHub CLI。左下角的 **私有仓库登录** 仅在仓库转回私有后使用。
3. 下载过程中可以点击 **暂停**。下次选择相同格式和文件夹，工具会核对已完成的部分并继续。请保留临时的 `.partial` 文件，直到显示整文件校验通过。

![下载工具实测界面](docs/screenshots/downloader.png)

## 选择哪一种镜像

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

## 工具与验证

下载工具源代码在 [downloader](downloader) 中，内含 [GitHub CLI 2.107.0](https://github.com/cli/cli/releases/tag/v2.107.0) 的 Windows x64 官方压缩包和授权文件。仅在需要私有访问或主动选择私有仓库登录时，才将校验过的客户端解压至当前用户的 `%LOCALAPPDATA%\LTSC-Downloader\gh-2.107.0`，认证由 GitHub CLI 管理。如仓库转回私有，请按提示使用有访问权限的账号在 GitHub 网页授权。仅下载时可对配置 Git 凭据的提问选择 No。工具不自动安装系统，也不会清盘。此自建工具没有代码签名，Windows 可能显示未知发布者提示。

[程序及镜像的 SHA-256](docs/校验值.txt)　·　[数据文件清单](assets.json)　·　[GitHub CLI 许可](downloader/GitHub-CLI-LICENSE.txt)

可在 Windows PowerShell 中对下载的程序执行以下命令，和上方校验文件对照。

```powershell
Get-FileHash .\LTSC-Downloader.exe -Algorithm SHA256
```

如需自行构建，在 Windows x64 安装 .NET Framework 4.8 后，从仓库根目录运行 `tools\build.ps1`。构建过程会核验 GitHub CLI 官方包的摘要。支持暂停和校验续传的下载代码位于 [Engine.cs](downloader/Engine.cs)，文件和 Release 地址已固定到本版。可在 Actions 中手动运行整份镜像下载验证。

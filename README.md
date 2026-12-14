# Windows 11 专业版 · 简体中文 x64

**[下载 Win11-Pro-Downloader.exe](https://github.com/onsjkqufrtxcxmob-lgtm/win-10-ltsc/releases/download/win11-pro-v1/Win11-Pro-Downloader.exe)** · [Release](https://github.com/onsjkqufrtxcxmob-lgtm/win-10-ltsc/releases/tag/win11-pro-v1) · [程序 SHA-256](https://github.com/onsjkqufrtxcxmob-lgtm/win-10-ltsc/releases/download/win11-pro-v1/Downloader-SHA256.txt)

已发布免登录下载器，预装镜像仍在验证。镜像就绪后重新打开程序或点击刷新。下载器不会自行安装系统或操作分区。自建 EXE 未做代码签名。

1. 在 Windows 10 或 11 x64 上运行下载器。使用 PE 部署选择 **WIM**，制作启动盘选择 **ISO**。
2. 点击 **选择位置并下载**，在 NTFS 或 exFAT 分区选择文件夹。工具只读取 Win11 专业版的发布清单，自动下载、合并并验证 SHA-256。
3. 需要暂停时保留 .partial 文件，下次选择同一格式和文件夹。请勿手工下载或解压 Release 中的 .bin 文件。

![Windows 上实际运行的下载器界面](docs/Win11-Downloader.png)

## 软件范围

| 类别 | 计划预装 |
| --- | --- |
| 沟通与办公 | 微信、QQ、WPS Office 个人版、Chrome、百度网盘、夸克网盘 |
| 开发 | Node.js LTS 和 npm、独立 Python 3.13 和 pip、Anaconda 完整版、VS Code 系统版、Git for Windows |
| AI 开发 | OpenAI Codex 桌面应用和 Codex CLI、Claude 桌面应用和 Claude Code |
| 实用工具 | 7-Zip（7z 与 ZIP）、Everything、PixPin、豆包输入法、ToDesk、图吧工具箱、PotPlayer、酷狗音乐 |

不安装钉钉和企业微信。Git 用于 Windows 上的 Claude Code 和开发工作。独立 Python 优先，Anaconda 不接管系统 Python 或全局 PATH。通过 Anaconda Prompt 启用 Conda 环境。Codex 桌面应用以 OpenAI 官方更新清单中的 `OpenAI.Codex` 包标识为准，当前厂商安装包文件名为 `ChatGPT-x64.msix`，开始菜单中的品牌名称可能变化。

## 在本地构建

Windows 11 x64 构建主机需要 Hyper-V、可用的虚拟 TPM、Windows PowerShell 5.1、足够给虚拟机分配 8 GiB 的内存，以及至少 120 GiB 可用 NTFS 空间。系统部署工具应支持正在制作的 Windows 版本。生成 ISO 还需要 Windows ADK 中的 Deployment Tools。请确认软件许可和 Windows 授权适用于自己的用途。

在此分支根目录使用管理员 Windows PowerShell 运行。工作路径必须是尚不存在的本地盘根目录下的单级目录。脚本拒绝复用旧目录，并且只为刚创建的虚拟硬盘分区。

```powershell
.\win11\Build.ps1 -Work D:\Win11Build
```

可选参数 `-PackageCache D:\Installers` 只读取 Apps.json 明确列出的安装文件名（例如 Baidu.exe），逐一验证固定 SHA-256，不复制目录、配置或其他资料。默认从网络获取。

只需要 PE 部署用的 WIM 时可加 `-WimOnly`。脚本从微软更新目录选取简体中文 x64 Professional，校验微软元数据与 ESD 的 SHA-256。部分微软分发地址使用 HTTP，校验链从 HTTPS 的微软元数据开始。安装器包含固定哈希和动态选择的官方版本，获取或校验失败时停止。软件源变动时先核验新包，不应绕过哈希、证书检查或安全软件。

构建时只把安装器和指定脚本放入全新的无网卡虚拟机。在审计模式执行安装，随后运行 Sysprep。任何安装超时、预期文件缺失、签名或凭据检查失败都需要排查，不能将未验收的文件用作成品。虚拟机和工作目录留在本地以便排查，包含临时文件，请勿上传。微软和第三方安装程序的静默安装参数、应用预配、新用户登录、虚拟机引导仍需完整实测。

成功后的目标文件位于 `Output` 中。PE 部署选 `install.wim` 索引 1，制作安装盘选 `Win11-Pro-zh-CN-x64.iso`。仅在文件和校验记录齐全、通过首次开机测试后使用。安装前备份数据。单 C 盘由使用者在 PE 中手动分区，保留无盘符 EFI、MSR 和恢复分区，成品不配置自动清盘。

## 隐私和验证

- 不导入用户目录、SSH 私钥、浏览器资料、API 密钥、聊天和网盘登录信息。不自动登录、绑定设备或设置 ToDesk 无人值守密码。安装后的 Windows 初始设置和应用登录由最终用户自己完成。
- 不使用 CopyProfile。封装前检查非默认用户目录、部分凭据文件、浏览器 Cookie、远控状态和安装应答残留。文件检查不能证明所有第三方软件绝无缓存，仍须在隔离副本上人工验收。
- 常规验证不会上传镜像。公开发布流程只在通过捕获验证、独立虚拟机首次启动测试和哈希检查后上传镜像数据，最后上传下载清单。测试账号只在另一块虚拟磁盘上创建。可用 `.\win11\Test.ps1` 单独执行解析和模拟隐私检查，无需进入审计模式。
- 首次启动验收应在全新虚拟机内进行，先保持离线。首次进入测试账户后，可在该测试虚拟机内运行 `.\win11\Test-FirstBoot.ps1`，检查安装、应用注册、常用快捷方式和开发环境。此脚本不会随系统自动启动。检查桌面不含控制面板，应用均无需另点安装，使用 Win + 空格切换豆包输入法。确认 ToDesk 未登录且没有预设安全密码，联网前先核对远程访问和自动启动设置。
- 在新用户终端分别检查 `node -v`、`npm.cmd -v`、`python -m pip --version`、`code --version`、`codex --version` 和 `claude --version`。在 Anaconda Prompt 中检查 `conda info` 以及 Python 路径。检查 Claude 与 Codex 图形应用能启动并要求登录。

## 验证记录

以下验证在临时 Windows 构建机上完成，不包含完整虚拟机封装。

- [微软原始 ESD 完整性和版本](https://github.com/onsjkqufrtxcxmob-lgtm/win-10-ltsc/actions/runs/49310410919)已通过。2026 年 12 月 14 日取到 26H2 26300.10251，专业版原始索引为 7。构建时重新读取微软目录，选择 EditionId 为 Professional、架构 x64、包含 zh-CN 的映像，不写死原始索引。
- [开发工具包与两款 CLI 测试](https://github.com/onsjkqufrtxcxmob-lgtm/win-10-ltsc/actions/runs/49307050750)运行了 codex-cli 0.177.4 和 Claude Code 2.1.346。[桌面包签名](https://github.com/onsjkqufrtxcxmob-lgtm/win-10-ltsc/actions/runs/49307476553)确认 OpenAI.Codex 26.1209.5187.0 和 Claude 19.9903.1.0。商店渠道不参与最终流程。
- [软件包复核](https://github.com/onsjkqufrtxcxmob-lgtm/win-10-ltsc/actions/runs/49311434671)中的微信文件有腾讯有效签名，使用新 SHA-256。百度网盘改用相同哈希的百度 CDN 地址。
- [WPS 个人版完整文件](https://github.com/onsjkqufrtxcxmob-lgtm/win-10-ltsc/actions/runs/49312190692) SHA-256 校验通过。[脚本与模拟隐私样本测试](https://github.com/onsjkqufrtxcxmob-lgtm/win-10-ltsc/actions/runs/49312912866)已通过。尚未在新系统中运行 Test-FirstBoot.ps1。

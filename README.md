# LibreTV Windows 一键部署

双击一个文件，自动安装 LibreTV 并生成桌面快捷方式。无需 Docker，无需预装 Node.js，无需管理员权限。

这是第三方 Windows 本地部署脚本，上游项目：[LibreSpark/LibreTV](https://github.com/LibreSpark/LibreTV)。

## 使用

1. 下载本仓库的 ZIP 并解压，或单独下载 `Install-LibreTV.cmd`（GitHub 文件页点击 **Raw → Download raw file**，不要保存网页 HTML）。
2. 双击 `Install-LibreTV.cmd`，等待自动下载和安装完成。
3. 安装器会显示本机访问地址和随机密码，并自动打开浏览器。
4. 以后双击桌面 **LibreTV** 图标即可使用。

需要 Windows 10 1803+ / Windows 11、64 位系统（x64 / ARM64）、系统自带 Windows PowerShell、tar 和 .NET Framework 4.x，并能够连接 GitHub 和 nodejs.org。受组织策略限制时，请联系管理员；脚本不会更改系统执行策略或防火墙。

## 安装内容

- LibreTV：固定官方版本 **2.24.1**，下载官方 standalone 发布包。
- Node.js：固定 **24.23.0**，按系统架构下载官方 `node.exe`，只放入应用目录。
- 两个下载文件均比对脚本内固定的官方 SHA256。
- 安装位置：`%LOCALAPPDATA%\LibreTV-Desktop`。
- 访问地址：`http://127.0.0.1:18088`；首次安装遇到端口占用会从 18088–18188 中选空闲端口。
- 仅监听本机，安装时生成随机访问密码。地址和密码保存在安装目录 `Login-Info.txt`。
- 原生 Windows 启动器自动启动服务、等待就绪并打开浏览器；重复打开会复用服务。
- 不添加开机自启。关机后，下次双击快捷方式即可重新启动。

若桌面已有另一份 LibreTV，脚本保留原快捷方式，改用 **LibreTV-OneClick**。重复运行本脚本会保留本安装目录的密码、端口和应用，不会升级已有安装。

## 上传到你的 GitHub

上传本目录的 `Install-LibreTV.cmd`、`README.md` 和 `.gitignore` 即可。**实际部署只需要 `Install-LibreTV.cmd` 一个文件**；无需改成你的 GitHub 用户名或仓库地址，脚本直接下载官方发布文件。

不要上传你电脑上的 LibreTV 安装目录、`config.json`、`Login-Info.txt`、日志或浏览器导出的个人配置。本目录没有你的现有密码、桌面路径、运行时或个人片源。

## 数据源

官方版本不内置片源。安装后，在 **设置 → 源管理 → 点播源** 中添加你有权使用的数据源。本脚本不预置片源，也不保证某个节目可以播放。

## 停止、修改密码和卸载

- 停止：用 Windows PowerShell 运行安装目录内的 `Stop-LibreTV.ps1`。例如：

  ```powershell
  powershell.exe -NoProfile -ExecutionPolicy Bypass -File "$env:LOCALAPPDATA\LibreTV-Desktop\Stop-LibreTV.ps1"
  ```

- 修改密码：先停止服务，修改安装目录 `config.json` 的 `password`，再双击快捷方式；`Login-Info.txt` 是初次安装记录，需要同步修改或删除其中旧密码。
- 卸载：先停止服务，再删除本应用的安装目录和对应桌面快捷方式。浏览器中的观看记录和站点存储可在浏览器设置中单独清除。

## 故障排查

- 下载失败：检查 GitHub / nodejs.org 连通性后重新运行。校验不匹配时脚本会终止，不会执行该下载文件。
- 提示安装目录不属于本脚本：脚本不会覆盖未知目录，请先检查目录内容或指定其他安装位置。
- 提示不完整的 app 目录：先检查文件，再将该目录移走或选择新的安装位置，然后重试。
- 启动失败：查看安装目录 `logs\launcher.log`，检查 `config.json` 中的端口是否被其他程序占用。
- 片名搜不到：部署成功不代表已有数据源，请先配置源并检查其连通性。

## 可选环境变量

一般用户无需设置。部署测试或自定义路径时，可在运行脚本前设置：

| 变量 | 含义 |
| --- | --- |
| `LIBRETV_INSTALL_DIR` | 自定义安装目录；初次使用必须不存在 |
| `LIBRETV_DESKTOP_DIR` | 自定义快捷方式目录 |
| `LIBRETV_NO_START=1` | 安装完成后不自动启动 |
| `LIBRETV_NO_PAUSE=1` | 安装结束不等待按键 |

## 上游与版本更新

- [LibreTV v2.24.1 发布文件](https://github.com/LibreSpark/LibreTV/releases/tag/v2.24.1)
- [Node.js 24.23.0 官方校验文件](https://nodejs.org/dist/v24.23.0/SHASUMS256.txt)
- [LibreTV 上游许可证（AGPL-3.0）](https://github.com/LibreSpark/LibreTV/blob/main/LICENSE)
- [Node.js 许可证](https://github.com/nodejs/node/blob/v24.23.0/LICENSE)

更新脚本中的版本时，也必须从官方校验文件更新对应 SHA256。此脚本固定版本以便复现安装，不会自动追随 latest 或升级运行中的应用。

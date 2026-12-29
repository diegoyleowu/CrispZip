# 轻压 LiteUnzip

轻量、原生、无广告的跨平台解压缩小工具（**macOS** + **Windows**）。

## 特性
- **全格式支持**：ZIP、RAR / RAR5、7Z、TAR.GZ / TGZ / BZ2 / XZ、ISO、CAB 等
- **智能防散落不套娃**：包内单文件/单目录直接解出，多文件自动建同名目录，重名自动编号不覆盖，自动清理 `__MACOSX`
- **加密包自动弹窗**：遇到加密的 ZIP / 7Z / RAR 自动弹出密码框
- **拖放即解压 / 拖放即压缩**：拖入压缩包自动解压并预览列表；拖入普通文件/文件夹一键压缩为 ZIP 或 7Z（可选加密，自动剔除 `.DS_Store` 和 `__MACOSX`）

## 下载使用

前往本仓库 **[Releases 页面](../../releases)** 直接下载对应版本：

### Windows 版 (`LiteUnzip-Windows-x64.zip`)
- 绿色免安装，内置官方 7-Zip 引擎（支持完整 RAR/RAR5 与 7Z），无需额外装运行库。
- 解压后双击 **`LiteUnzip.exe`** 即可使用。
- 可选运行同目录下的 **`安装右键菜单.bat`**（免管理员权限），即可在资源管理器右键任意压缩包或文件夹快速调用轻压。

### macOS 版 (`LiteUnzip-macOS.zip`)
- 纯原生 Swift + AppKit，主程序仅 ~230 KB。
- 解压后将 **`轻压.app`** 拖入「应用程序」文件夹即可。
- 推荐安装 `brew install sevenzip unar` 以获得完整加密 RAR5 / 7Z 支持（不装也可使用系统自带 `bsdtar` / `ditto`）。

## 本地编译
- **macOS**：`cd macos && ./build.sh`
- **Windows**：`dotnet publish windows/LiteUnzip.csproj -c Release -r win-x64`

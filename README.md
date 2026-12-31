<div align="center">

# 🗜️ 清压 CrispZip

**极简轻量化 · 零广告零后台 · macOS & Windows 双端原生解压缩工具**

[![License: MIT](https://img.shields.io/badge/License-MIT-blue.svg)](LICENSE)
[![Platform](https://img.shields.io/badge/Platform-macOS%20%7C%20Windows-lightgrey.svg)](https://github.com/diegoyleowu/CrispZip/releases)
[![Release](https://img.shields.io/github/v/release/diegoyleowu/CrispZip?label=Download)](https://github.com/diegoyleowu/CrispZip/releases/latest)

拖进去就解，点一下就压。不弹广告、不驻后台、不套娃、不留垃圾文件。

[立即下载 Releases](https://github.com/diegoyleowu/CrispZip/releases/latest) · [功能亮点](#-核心卖点) · [快速上手](#-下载与使用) · [开源与许可](#-开源协议与第三方许可)

</div>

---

## ✨ 核心卖点

| 痛点 | 清压 CrispZip 的解法 |
|---|---|
| **广告弹窗、全家桶、后台常驻** | **100% 开源纯原生**，零广告、零遥测、零开机自启，关窗即退出 |
| **体积臃肿、启动慢** | **极简轻量化**：macOS 原生 Swift + AppKit（主程序仅 ~230 KB）；Windows 原生 .NET 8 WPF 绿色便携版，解压即用 |
| **格式不全、中文乱码** | **全格式通吃**：支持 **ZIP · RAR / RAR5 · 7Z · TAR.GZ / TGZ · BZ2 · XZ · ISO · CAB**，完整支持加密包自动弹密码框，UTF-8/GBK 中文文件名不乱码 |
| **解压一地鸡毛或层层套娃** | **智能防散落不套娃**：包内只有 1 个文件/文件夹时直接解出；有多个散文件时自动创建同名文件夹，重名自动编号不覆盖 |
| **Mac 压缩包发给 Windows 一堆垃圾** | **自动清理系统垃圾**：压缩时自动剔除 `.DS_Store` 与 `__MACOSX`，解压时同步清理 `__MACOSX`，跨平台协作干干净净 |
| **想先看看包里有什么** | **预览 + 拖放一体**：窗口内实时预览压缩包文件列表与体积，支持拖放自动解压、批量解压、拖放一键加密压缩（ZIP / 7Z） |

---

## 📦 下载与使用

直接前往 **[GitHub Releases 最新版本](https://github.com/diegoyleowu/CrispZip/releases/latest)** 下载：

### 🪟 Windows 版（推荐直接下载 `CrispZip-Setup-x64.exe`）
- **零解压、双击直接安装**：下载 **`CrispZip-Setup-x64.exe`** 双击运行，免管理员权限、免装 .NET 运行库，支持一键勾选「桌面快捷方式」和「资源管理器右键菜单」。
- 已内置 7-Zip 解压引擎（支持 RAR/RAR5/7Z/ZIP 及加密包，附带完整 `7-Zip-License.txt`）。
- 如偏好绿色免安装版，也可下载 `CrispZip-Windows-x64-Portable.zip`。

### 🍎 macOS 版（推荐直接下载 `CrispZip-macOS.dmg`）
- **Universal 通用版（Apple Silicon + Intel，支持 macOS 13.0 及以上，含 macOS 15 Sequoia）**。
- **零解压、双击挂载安装**：下载 **`CrispZip-macOS.dmg`** 双击打开，把 **`清压.app`** 拖进 `Applications` 文件夹即可。
- **首次打开提示“无法验证开发者 / 已损坏”？**（因个人开源软件未购买苹果开发者签名）：
  - 方法 1：前往 **系统设置 → 隐私与安全性**，滑到底部点击 **「仍要打开」**；
  - 方法 2：打开终端执行一句 `xattr -cr /Applications/清压.app` 后即可正常双击打开。
- 设为默认解压：在访达中右键任意 `.rar` / `.7z` / `.zip` → **显示简介 (`⌘I`)** → **打开方式** 选 **「清压」** → 点击 **「全部更改」**。
- 推荐通过 Homebrew 安装可选后端以获得完整加密 RAR5 / 7Z 支持（不装也可直接使用系统自带 `bsdtar` / `ditto`）：
  ```bash
  brew install sevenzip unar
  ```

---

## 🛠️ 从源码构建

### macOS（需 macOS 13+ 与 Xcode Command Line Tools）
```bash
cd macos
./build.sh
```
编译产物自动安装至 `/Applications/清压.app`。

### Windows（需 .NET 8 SDK）
```powershell
dotnet publish windows/CrispZip.csproj -c Release -r win-x64
```

---

## 📄 开源协议与第三方许可

- 本项目原创源码基于 **[MIT License](LICENSE)** 开源，仓库中**不包含**任何第三方闭源或二进制文件。
- **Windows 解压引擎说明**：Windows Release 便携包内置的 `7z.exe` / `7z.dll` 基于 **[7-Zip](https://www.7-zip.org/)**（遵循 **GNU LGPL-2.1 + unRAR 许可**），完整许可文本随安装包一同分发（见压缩包内 `7-Zip-License.txt`）。
- **macOS 可选外部工具**：如用户在本地通过 Homebrew 自行安装 `7zz`（7-Zip, LGPL-2.1）或 `unar`（The Unarchiver, LGPL-2.1），本应用将自动调用以增强 RAR5 / 加密包支持。

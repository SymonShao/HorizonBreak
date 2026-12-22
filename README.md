<img src="docs/icon.png" width="92" alt="远眺应用图标">

# 远眺 · HorizonBreak

一款原生 macOS 休息提醒工具。默认每工作 45 分钟，全屏提醒你起身、看向远方，3 分钟后自动返回。

[下载最新版 DMG](https://github.com/SymonShao/HorizonBreak/releases/latest) · macOS 13 及以上 · Apple Silicon 和 Intel

![远眺全屏倒计时预览](docs/preview.png)

## 安装

1. 从 Releases 下载 DMG，打开后将「远眺」拖入 Applications 文件夹。
2. 从「应用程序」打开「远眺」。此版本仅做本地签名，未经 Apple 公证。若 macOS 拦截，请先确认下载来源和校验值，再到「系统设置 → 隐私与安全性」中选择「仍要打开」。也可以自行编译。
3. 点击「现在休息」预览全屏效果，按 Esc 可提前结束。关闭控制窗口后计时继续，点击 Dock 图标可重新打开。要停止运行，请从菜单栏退出。

同一目录下放好 DMG 和配套的 .sha256 文件后，在终端运行以下命令核对下载完整性。

```sh
shasum -a 256 -c HorizonBreak-*.dmg.sha256
```

## 使用与隐私

- 工作时长可设为 5 至 240 分钟，休息时长可设为 1 至 240 分钟。旧设置低于下限时按下限计时。保存会重新计时。
- 自动休息前第 5、3、1 秒各轻响一次，休息自然结束时播放通知音。按 Esc 提前结束时不播放结束音。声音跟随系统输出音量和静音设置。
- 菜单栏可以暂停、继续、重置计时或立即休息。全屏倒计时支持多台显示器。
- 默认根据系统提供的输入空闲时长估算连续使用时间。空闲达到休息时长后重新计时。长时间看视频或阅读时可在设置中关闭此项。
- 应用不读取输入内容，不调用摄像头，不上传数据。偏好设置保存在本机。
- 锁屏和睡眠会重置计时。全屏休息由单独的进程显示，休息结束即退出。

## 从源码构建

需要 macOS 和包含 Swift 6 编译器的 Xcode 或 Command Line Tools，无第三方依赖。在仓库根目录执行以下命令。

```sh
bash Source/build.sh
open build/远眺.app
```

运行 `bash package.sh` 可在 build 目录创建通用 DMG 和 SHA-256 校验文件。

### C 计时核心对照版

`CSource` 使用 C 处理计时、Objective-C 管理 AppKit 界面，并复用 Swift 的全屏休息进程。此版仅供对比，未包含在正式 DMG 中。两个版本独立保存设置，请避免同时启动。

```sh
bash CSource/build.sh
clang CSource/timer.c CSource/test.c -o build/tests
./build/tests
```

## 许可

源代码采用 [MIT 许可证](LICENSE)。应用图标不包含在代码许可范围内。

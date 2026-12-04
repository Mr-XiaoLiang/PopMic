# PopMic

一个极简的 macOS 菜单栏工具：把小米 RC003-MS 蓝牙语音遥控器变成 Mac 的语音输入设备。

按下遥控器语音键，Mac 上绑定的语音输入法（例如豆包输入法）开始听写；遥控器的麦克风通过虚拟声卡把声音送进输入法，完成语音转文字。

## 功能

- 蓝牙连接 RC003-MS / RC001-MS（HID VID `0x2717` / PID `0x32B8`）。
- 语音键 F5 映射为 Fn，直接触发输入法的语音输入。
- 电源键映射为 Esc，TV 键触发快捷圆盘。
- 按键映射：每个遥控器按键可改为任意标准键盘键，支持录制。
- 快捷圆盘：四方向 + 中心各自绑定动作（启动 App、键盘快捷键、系统操作、打开网址、应用切换器）。
- 状态栏图标、最小设置窗口、开机自启动。
- 音量键保持系统原生功能，不做映射。

## 构建

需要 macOS 14+ 与 Xcode。

```bash
./scripts/package.sh
```

产物：

- `build/PopMic.app` —— 调试运行用，ad-hoc 签名；
- `build/PopMic.pkg` —— 安装包，把 App 安装到 `/Applications`。

**必须运行 `.app`**，不要直接运行 `.build/release/PopMic`——TCC（蓝牙、输入监控、辅助功能）只按签名后的 bundle 记录授权。

首次启动会请求蓝牙、输入监控、辅助功能权限。授权后退出并重新启动。若没有弹出提示，到「系统设置 → 隐私与安全性」手动添加。

> ad-hoc 签名每次重新编译都会改变 CDHash，TCC 可能把新构建当成新 App 而要求重新授权。配置固定签名后可避免。

## 版本规则

版本信息只在 `Resources/Info.plist` 维护，脚本与网页不另写版本号：

- `CFBundleShortVersionString`：对外版本名，例如 `1.0.2`；
- `CFBundleVersion`：构建号，按 `主版本_次版本_修订号` 编码，次版本与修订号各占两位（取值 0–99），例如 `1.0.2` → `10002`。

`scripts/package.sh` 读取这两个字段并校验编码关系，同时把版本名作为 `build/PopMic.pkg` 的版本；`scripts/build-pkg.sh` 从同一文件读取版本名生成 `build/PopMicDrivers.pkg`。App 内「当前版本」与检查更新也读取 `CFBundleShortVersionString`。网页不保存版本号，下载按钮实时读取 GitHub Release，因此发布时使用 `V1.0.2` 形式的标签。

## 虚拟声卡驱动

虚拟声卡不随 `PopMic.pkg` 分发。`PopMic.pkg` 只把 App 安装到 `/Applications`；驱动由独立的 `PopMicDrivers.pkg` 安装到 `/Library/Audio/Plug-Ins/HAL/MiRemoteV2ch.driver`，并在安装后重启 Core Audio。驱动基本不随 App 版本变化，因此该安装包只需生成一次，作为静态文件放在 `website/`，由项目下载网页的固定入口提供，不随 App 版本发布。

### 使用者：安装驱动

在项目下载网页的「虚拟声卡驱动」入口下载 `PopMicDrivers.pkg`，双击安装（需要管理员权限）。该地址固定，不随 App 版本变化。安装完成后重新打开输入法，并把语音麦克风选为 `MiRemoteV 2ch`。未安装驱动时，虚拟音频输出找不到 `MiRemoteV2ch_UID`，语音链路无法工作。

### 维护者：从源码生成驱动安装包

仓库只保留打包后的 `PopMicDrivers.pkg`，不单独收录解压的 `.driver` 目录。首次生成驱动包时，从派生来源 [HD838A/remote-mic-app](https://github.com/HD838A/remote-mic-app) 的固定 BlackHole 源码构建，不要求本机事先安装过驱动：

```bash
# 1. 在 SayAll 仓库中构建驱动（需要 Xcode、git、rg 与网络）
cd /path/to/remote-mic-app
./scripts/build-doubao-driver.sh
# 产出 dist/legacy/MiRemoteV2ch.driver，设备名为 MiRemoteV 2ch

# 2. 用 PopMic 的脚本打成独立安装包
cd /path/to/PopMic
mkdir -p build
cp -R /path/to/remote-mic-app/dist/legacy/MiRemoteV2ch.driver build/
./scripts/build-pkg.sh
# 产出 build/PopMicDrivers.pkg

# 3. 放到网页的静态下载目录
cp build/PopMicDrivers.pkg website/
```

上游脚本按 BlackHole `v0.7.1`、提交 `e2b22aaaba4e507a097131704bf96dabc004d9cf` 克隆源码并应用 `third_party/blackhole/blackhole-device-usb.patch`，同时构建 `brand` 与 `legacy` 两个命名变体。PopMic 的默认设备名和文档均为 `MiRemoteV 2ch`，因此应使用 `dist/legacy/` 下的产物；`brand` 变体的设备名为 `SayAll`。`scripts/build-pkg.sh` 从 `Resources/Info.plist` 读取版本名作为包版本，驱动未变时无需重新生成，也不随 App 发版更换网页上的文件。

若本机已经安装过 SayAll 的兼容驱动，可以跳过第 1 步，直接把 `/Library/Audio/Plug-Ins/HAL/MiRemoteV2ch.driver` 复制到 `build/`。此方式仅适用于已安装驱动的机器，不能作为新用户的获取途径。

### 许可说明

`MiRemoteV2ch.driver` 基于 BlackHole `v0.7.1` 构建，补丁只把实际 Audio Device transport 报告为 USB，并换用独立的 CFPlugIn factory UUID；设备 UID 为 `MiRemoteV2ch_UID`，与 `BlackHole2ch.driver` 并存。BlackHole 源码按 GPL-3.0 授权，驱动包内的 `LICENSE` 另有限制第三方分发使用 BlackHole 名称、商标与品牌资源的条款，且包内仍带 `BlackHole.icns`、上游 README 等资源。公开提供该二进制时，需要同时给出固定版本源码、补丁与构建脚本，并处理包内的品牌资源。

## 使用准备

1. [安装虚拟声卡驱动](#虚拟声卡驱动)。
2. 在豆包输入法里把语音触发键设为 **Fn**，麦克风选为 `MiRemoteV 2ch`。
3. 打开 PopMic，等待连接遥控器。
4. 在设置窗口确认虚拟麦克风、按键映射、圆盘动作。
5. 授权输入监控与辅助功能后重启 App。

## 已知限制

- 屏幕截图为系统级动作，需要辅助功能权限。
- 虚拟声卡是让输入法“听到”声音的必要条件；系统没有公开 API 可绕过。
- 输入法必须支持 Fn 触发语音，并允许选择自定义麦克风。
- 改键值通道只支持单键；组合键仅返回键的 HID 通道可扩展。
- 返回键 `0xF1` 不是标准 HID 用法，映射无效，由 HID 监听按配置发送。

## 来源与许可证

PopMic 派生自开源项目 [HD838A/remote-mic-app](https://github.com/HD838A/remote-mic-app)（无线麦 SayAll），遵循 **GNU General Public License v3.0**。

本仓库的全部源代码同样以 GPL-3.0-only 开源，完整条款见 [`LICENSE.md`](LICENSE.md)。

修改与衍生分发必须保留原项目版权声明与本许可证；不提供任何担保。

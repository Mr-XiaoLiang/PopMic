# PopMic

一个极简的 macOS 菜单栏工具：把小米 RC003-MS 蓝牙语音遥控器变成 Mac 的语音输入设备。

按下遥控器语音键，Mac 上绑定的语音输入法（例如豆包输入法）开始听写；遥控器的麦克风通过虚拟声卡把声音送进输入法，完成语音转文字。

## 功能

- 蓝牙连接 RC003-MS / RC001-MS（HID VID `0x2717` / PID `0x32B8`）。
- 语音键 F5 映射为 Fn，直接触发输入法的语音输入。
- 电源键映射保护，避免遥控器电源键让 Mac 睡眠。
- 状态栏图标显示连接与语音状态。
- 最小设置窗口：虚拟麦克风选择、映射开关、重新连接、音频诊断计数。

普通方向键、确认键、Home、菜单键、音量键保持系统默认行为，不做拦截。

## 构建

需要 macOS 14+ 与 Xcode。

```bash
./scripts/package.sh
```

脚本会编译、打包成 `PopMic.app` 并做 ad-hoc 签名。**必须运行 `.app`，不要直接运行 `.build/release/PopMic`**——TCC（蓝牙、输入监控、辅助功能）只按签名后的 bundle 记录授权，裸二进制不会出现在系统设置的授权列表里。

启动：

```bash
open PopMic.app
```

首次启动会依次请求蓝牙、输入监控、辅助功能权限。授权后**退出并重新启动** App。若系统没有弹出提示，到「系统设置 → 隐私与安全性」中手动添加 `PopMic.app`。

## 驱动安装（PKG 提权）

虚拟声卡驱动通过 PKG 安装，需要管理员权限：

```bash
# 1. 准备驱动二进制（把 MiRemoteV2ch.driver 放到 build/ 目录）
mkdir -p build
cp -R /Library/Audio/Plug-Ins/HAL/MiRemoteV2ch.driver build/

# 2. 构建安装包
./scripts/build-pkg.sh

# 3. 双击或命令行安装
open build/PopMicDrivers.pkg
```

PKG 会把 `MiRemoteV2ch.driver` 安装到 `/Library/Audio/Plug-Ins/HAL/` 并重启 Core Audio。

`MiRemoteV2ch.driver` 是一个基于 BlackHole 构建的虚拟声卡，设备名 `MiRemoteV 2ch`，UID `MiRemoteV2ch_UID`。本仓库不包含该二进制，也不包含 BlackHole 源码或补丁。

## 使用准备

1. 安装虚拟声卡驱动（见上一节）。
2. 在豆包输入法里把语音触发键设为 **Fn**，麦克风选为 `MiRemoteV 2ch`。
3. 打开 PopMic，状态栏出现 🎤 图标，等待连接遥控器。
4. 在设置窗口里确认虚拟麦克风已选中，映射开关已打开。
5. 首次启动需在 系统设置 → 隐私与安全性 → 输入监控 中授权 PopMic，然后重启 App。

## 已知限制

- 不支持 NFC、鼠标控制、多设备档案、文字转录、网络远控。
- 虚拟声卡是让输入法"听到"声音的必要条件；系统没有公开 API 可绕过。
- 输入法必须支持 Fn 触发语音，并允许选择自定义麦克风。
- 遥控器电源键映射为 F20（`0x66 → 0x6F`）；系统键盘电源键不受影响。

## 来源与许可证

PopMic 派生自开源项目 [HD838A/remote-mic-app](https://github.com/HD838A/remote-mic-app)（无线麦 SayAll），遵循 **GNU General Public License v3.0**。

本仓库的全部源代码同样以 GPL-3.0-only 开源，完整条款见 [`LICENSE.md`](LICENSE.md)。

修改与衍生分发必须保留原项目版权声明与本许可证；不提供任何担保。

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

## 驱动安装

虚拟声卡驱动通过独立 PKG 安装：

```bash
mkdir -p build
cp -R /Library/Audio/Plug-Ins/HAL/MiRemoteV2ch.driver build/
./scripts/build-pkg.sh
open build/PopMicDrivers.pkg
```

`MiRemoteV2ch.driver` 是基于 BlackHole 构建的虚拟声卡，设备名 `MiRemoteV 2ch`，UID `MiRemoteV2ch_UID`。本仓库不包含该二进制，也不包含 BlackHole 源码或补丁。

## 使用准备

1. 安装虚拟声卡驱动。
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

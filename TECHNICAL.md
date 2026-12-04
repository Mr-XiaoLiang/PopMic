# PopMic 技术说明

## 架构

```
语音键(F5) --UserKeyMapping--> Fn --> 输入法开始听写
遥控器麦克风 --BLE ATVV--> ADPCM 解码 --> 虚拟声卡 --> 输入法收音 --> 转文字
```

按键与音频是两条独立通道：

- **按键**：`KeyMappingEngine` 写 IOKit `UserKeyMapping`，只作用于 VID `0x2717` / PID `0x32B8` 的遥控器 service。语音键固定映射为 Apple Fn（`0xFF/0x03`），其余按键按配置映射为标准键盘键。退出或关闭开关时恢复原始映射。
- **音频**：`XiaomiBluetoothBridge` 连接 BLE ATVV 服务，接收 16 kHz IMA-ADPCM 帧，`ATVVProtocol` 解码为 PCM，`VirtualAudioOutput` 写入虚拟声卡。

## 按键映射的两条通道

| 通道 | 适用按键 | 能力 |
|---|---|---|
| `UserKeyMapping` 改键值 | 电源、TV、方向、确定、主页、菜单、语音 | 单键映射为标准键盘键 |
| HID 报告监听 | 返回键 `0xF1` | 按配置合成目标键；可扩展组合键 |

`0xF1` 不在标准 HID 键盘用法表里，macOS 忽略它的 `UserKeyMapping`，因此返回键只能由 `HIDBackKeyMonitor` 读取原始报告后合成按键。监听是非独占的（`kIOHIDOptionsTypeNone`），不拦截系统原生行为。

## 源文件

| 文件 | 职责 |
|---|---|
| `main.swift` | AppKit 入口、状态栏图标、菜单 |
| `StatusView.swift` | 设置窗口 |
| `VoiceCoordinator.swift` | BLE、音频、映射、权限、休眠恢复的协调层 |
| `VirtualAudioOutput.swift` | PCM 写入虚拟声卡；按需启动，空闲释放 |
| `KeyMapping.swift` | 映射模型、HID usage 与 keyCode 转换、`KeyMappingEngine` |
| `TargetPickerSheet.swift` | 目标键选择器（预设 + 录制） |
| `QuickActionBinding.swift` | 圆盘动作模型与执行 |
| `QuickActionPanel.swift` | 圆盘浮层 |
| `AppSwitcherSession.swift` | 系统 Command-Tab 切换器会话 |
| `KeyEventMonitor.swift` | 全局按键监听（诊断用，默认关闭） |
| `ShortcutRecorder.swift` | 快捷键录制 |
| `PowerKeyHotKey.swift` | Carbon F20 热键（TV 键触发圆盘） |
| `HIDBackKeyMonitor.swift` | 非独占 HID 监听（返回键） |
| `LoginItemService.swift` | 开机自启动（`SMAppService`） |
| `XiaomiBluetoothBridge.swift` | CoreBluetooth 连接与 ATVV 控制/音频处理 |
| `ATVVProtocol.swift` | ATVV 命令、能力解析、ADPCM 解码 |
| `BluetoothLifecycle.swift`, `RemoteConnectionRecovery.swift` | 扫描/重连策略 |
| `RemoteVoiceFunctionMapper.swift` | IOHIDService 枚举与 `UserKeyMapping` 读写 |
| `AppLogger.swift`, `Localization.swift`, `SupportTypes.swift`, `SystemAudioLifecycle.swift` | 支撑类型 |

## 休眠与唤醒

- 睡眠前关闭圆盘；
- 唤醒后释放音频引擎、重新写入按键映射、重注册 Carbon 热键，延迟 2.5 秒重建 BLE bridge；
- 音频引擎在语音开始时启动、语音结束后 3 秒释放，空闲不占用输出单元。

## 为什么不用 HID 独占

独占会阻止系统原生按键，且与其他 HID 工具冲突。PopMic 只做非独占监听，不改变原生输入。

## 虚拟声卡的必要性

macOS 没有公开 API 允许一个 App 把 PCM 直接注入另一个 App 的听写会话。必须有虚拟音频设备作为中介。

## 构建与打包

```bash
./scripts/package.sh          # build/PopMic.app + build/PopMic.pkg
./scripts/build-pkg.sh        # 虚拟声卡驱动 pkg
```

App 图标由 `Resources/AppIcon.icon`（Icon Composer）经 `actool` 编译为 `Assets.car` 与 `.icns`；状态栏图标为 1x/2x/3x 模板图。

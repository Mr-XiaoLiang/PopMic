# PopMic 技术说明

## 架构

```
遥控器语音键(F5) --HID UserKeyMapping--> Fn --> 豆包输入法开始听写
遥控器麦克风 --BLE ATVV--> ADPCM 解码 --> 虚拟声卡 --> 豆包输入法收音 --> 转文字
```

按键触发与音频传输是两条独立通道：

- **触发**：`RemoteVoiceFunctionMapper` 写 IOKit `UserKeyMapping`，只作用于 VID `0x2717` / PID `0x32B8` 的遥控器 service。F5（`0x07/0x3E`）映射为 Apple Fn（`0xFF/0x03`），电源键（`0x07/0x66`）映射为 F20（`0x07/0x6F`）。退出时恢复。
- **音频**：`XiaomiBluetoothBridge` 连接遥控器 BLE ATVV 服务，接收 16 kHz IMA-ADPCM 音频帧，`ATVVProtocol` 解码为 PCM，`VirtualAudioOutput` 写入虚拟声卡。

## 源文件

| 文件 | 职责 |
|---|---|
| `main.swift` | AppKit 入口、状态栏图标、菜单 |
| `StatusView.swift` | 最小设置窗口（含音频诊断计数） |
| `VoiceCoordinator.swift` | BLE、音频、映射的协调层 |
| `VirtualAudioOutput.swift` | 16 kHz 单声道 PCM 写入虚拟声卡 |
| `XiaomiBluetoothBridge.swift` | CoreBluetooth 连接与 ATVV 控制/音频处理 |
| `ATVVProtocol.swift` | ATVV 命令、能力解析、ADPCM 解码 |
| `BluetoothLifecycle.swift`, `RemoteConnectionRecovery.swift` | 扫描/重连策略 |
| `RemoteVoiceFunctionMapper.swift` | F5→Fn / Power→F20 映射 |
| `AppLogger.swift`, `Localization.swift`, `SupportTypes.swift`, `SystemAudioLifecycle.swift` | 轻量支撑类型 |

## 为什么不用 HID 独占

原项目为了接管普通按键，需要独占 HID 设备并中和原生按键；在 macOS 27 上写批量 `UserKeyMapping` 会导致 HID 报告停投。PopMic 只写两条映射，不读 HID 报告，因此不依赖独占、不受该问题影响。普通键由系统按原生键盘处理。

## 虚拟声卡的必要性

macOS 没有公开 API 允许一个 App 把 PCM 直接注入另一个 App 的听写会话。必须有虚拟音频设备作为中介：输入法从虚拟麦克风读取，App 把解码后的 PCM 写进去。

## 构建命令

```bash
xcrun swift build --disable-keychain --disable-sandbox
xcrun swift build --disable-keychain --disable-sandbox -c release
```

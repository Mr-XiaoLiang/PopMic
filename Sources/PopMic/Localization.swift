import Combine
import Foundation

/// Language preference shown in Settings. `system` follows the macOS preferred
/// language list; the other two values override it for this app only.
enum AppLanguage: String, CaseIterable, Identifiable {
    case system = "system"
    case simplifiedChinese = "zh-Hans"
    case english = "en"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .system: return L10n.text("language.system")
        case .simplifiedChinese: return "简体中文"
        case .english: return "English"
        }
    }
}

enum AppLocale {
    case simplifiedChinese
    case english
}

/// Single source of truth for the in-app language. SwiftUI views observe this
/// object, so changing the preference re-renders every localized label without
/// restarting the app.
final class LocalizationSettings: ObservableObject {
    static let shared = LocalizationSettings()

    private static let preferencesKey = "popmic.languagePreference"

    @Published var preference: AppLanguage = .system

    var locale: AppLocale {
        switch preference {
        case .simplifiedChinese: return .simplifiedChinese
        case .english: return .english
        case .system:
            let preferred = Locale.preferredLanguages.first ?? "en"
            return preferred.hasPrefix("zh") ? .simplifiedChinese : .english
        }
    }

    private init() {
        if let stored = UserDefaults.standard.string(forKey: Self.preferencesKey),
           let value = AppLanguage(rawValue: stored) {
            preference = value
        }
    }
}

/// Convenience lookup for static UI strings.
func L(_ key: String, _ arguments: [String] = []) -> String {
    L10n.text(key, arguments: arguments)
}

enum L10n {
    /// Each key carries both languages, so a language switch never needs to
    /// rebuild the underlying state: only the rendering changes.
    private static let strings: [String: (zh: String, en: String)] = [
        // Connection, Bluetooth and history messages (LocalizedMessage keys)
        "common.status.stopped": ("未连接", "Not connected"),
        "connection.status.searching": ("正在搜索遥控器…", "Searching for remote…"),
        "connection.status.connecting": ("正在连接…", "Connecting…"),
        "connection.status.initializing_voice": ("正在初始化语音…", "Initializing voice…"),
        "connection.status.connected_to_device": ("已连接", "Connected"),
        "connection.status.reconnecting": ("正在重新连接…", "Reconnecting…"),
        "connection.history.status.cancelled": ("已取消", "Cancelled"),
        "connection.history.status.not_found": ("未找到遥控器", "Remote not found"),
        "connection.history.status.waiting": ("等待连接…", "Waiting for connection…"),
        "connection.error.voice_service_timeout": ("语音服务超时", "Voice service timed out"),
        "connection.error.invalid_voice_response": ("语音响应无效", "Invalid voice response"),
        "connection.error.unsupported_16khz_codec": ("不支持 16kHz 编码", "16 kHz codec not supported"),
        "connection.error.unsupported_8khz_codec": ("不支持 8kHz 编码", "8 kHz codec not supported"),
        "connection.error.voice_service_missing": ("未找到语音服务", "Voice service unavailable"),
        "connection.error.voice_channel_incomplete": ("语音通道不完整", "Voice channel incomplete"),
        "connection.error.voice_channel_subscription_inactive": ("语音通道订阅失败", "Voice channel subscription failed"),
        "bluetooth.status.off": ("蓝牙未开启", "Bluetooth is off"),
        "bluetooth.status.permission_denied": ("蓝牙权限被拒绝", "Bluetooth permission denied"),
        "bluetooth.status.unsupported": ("蓝牙不可用", "Bluetooth unavailable"),
        "bluetooth.status.resetting": ("蓝牙正在重置", "Bluetooth is resetting"),
        "bluetooth.status.initializing": ("蓝牙正在初始化", "Bluetooth is initializing"),
        "bluetooth.status.unavailable": ("蓝牙不可用", "Bluetooth unavailable"),

        // Language preference
        "language.system": ("跟随系统", "System"),

        // Menu bar menu
        "menu.settings": ("设置…", "Settings…"),
        "menu.reconnect": ("重新连接", "Reconnect"),
        "menu.reapply": ("重新应用按键映射", "Reapply Key Mapping"),
        "menu.reapply_with_time": ("重新应用按键映射（上次 %@）", "Reapply Key Mapping (last %@)"),
        "menu.lightweight": ("轻量模式", "Lightweight Mode"),
        "menu.quit": ("退出", "Quit"),
        "menu.lightweight.on": ("轻量", "Lightweight"),
        "menu.lightweight.off": ("非轻量", "Standard"),
        "menu.lightweight.tooltip_on": ("当前为轻量模式（未打开过设置窗口）。", "Lightweight mode is active: the settings window has not been opened."),
        "menu.lightweight.tooltip_off": ("已打开过设置窗口，SwiftUI 已载入。点击重启进程以释放内存。", "The settings window has been opened and SwiftUI is loaded. Restart the process to release its memory."),

        // Settings sections
        "section.connection": ("连接与权限", "Connection & Permissions"),
        "section.audio": ("音频", "Audio"),
        "section.keys": ("按键", "Keys"),
        "section.key_mapping": ("按键映射", "Key Mapping"),
        "section.disc": ("快捷圆盘", "Quick Action Disc"),
        "section.diagnostics": ("诊断", "Diagnostics"),
        "section.startup": ("启动", "Startup"),
        "section.about": ("关于", "About"),

        // Permissions
        "permission.input_monitoring": ("输入监控", "Input Monitoring"),
        "permission.accessibility": ("辅助功能", "Accessibility"),
        "permission.granted": ("已授权", "Granted"),
        "permission.denied": ("未授权", "Not Granted"),
        "action.open_input_monitoring": ("打开输入监控设置", "Open Input Monitoring Settings"),
        "action.open_accessibility": ("打开辅助功能设置", "Open Accessibility Settings"),
        "permission.hint": ("按键映射与快捷键注入需要上述权限；授权后请重启 PopMic。", "Key mapping and shortcut injection require these permissions. Restart PopMic after granting them."),

        // Audio and keys
        "audio.device": ("虚拟麦克风", "Virtual Microphone"),
        "audio.driver_missing": ("未检测到虚拟声卡驱动，请安装 PopMicDrivers.pkg。", "Virtual audio driver not found. Install PopMicDrivers.pkg."),
        "toggle.voice_mapping": ("语音键映射 (F5 → Fn)", "Voice Key Mapping (F5 → Fn)"),
        "toggle.quick_menu": ("TV 键打开快捷圆盘（电源键 = Esc）", "TV Key Opens Quick Action Disc (Power Key = Esc)"),
        "action.reapply_mapping": ("重新应用映射", "Reapply Mapping"),
        "mapping.last_apply": ("上次重写 %@", "Last applied at %@"),
        "action.restore_defaults": ("恢复默认映射", "Restore Default Mapping"),

        // Diagnostics and startup
        "toggle.key_monitor": ("监听全局按键", "Monitor Global Keys"),
        "diagnostics.monitor": ("监听状态", "Monitor Status"),
        "diagnostics.hint": ("仅用于排查；平时关闭可降低 CPU 占用。", "For diagnostics only. Keep it disabled to reduce CPU usage."),
        "toggle.launch_at_login": ("开机自动启动", "Launch at Login"),
        "startup.approval_hint": ("需要在“系统设置 → 通用 → 登录项”中允许 PopMic。", "Allow PopMic in System Settings → General → Login Items."),
        "action.open_login_items": ("打开登录项设置", "Open Login Items Settings"),
        "startup.failure_hint": ("无法更新登录项状态，请检查系统设置。", "Could not update the login item. Check System Settings."),

        // About and updates
        "about.version": ("当前版本", "Current Version"),
        "action.check_update": ("检查更新", "Check for Updates"),
        "action.checking_update": ("检查中…", "Checking…"),
        "action.download_update": ("下载新版本", "Download New Version"),
        "action.open_github": ("打开 GitHub 页面", "Open GitHub Page"),
        "update.up_to_date": ("已是最新版本 %@。", "Version %@ is the latest."),
        "update.available": ("发现新版本 %@，点「下载新版本」获取安装包。", "Version %@ is available. Use “Download New Version” to get the installer."),
        "update.failed": ("检查失败：%@。可直接打开 GitHub 发布页查看。", "Update check failed: %@. Open the GitHub releases page to check manually."),
        "error.parse_version": ("无法解析版本信息", "Could not parse version information"),
        "usage.hint": ("在豆包输入法中将语音键设为 Fn，麦克风选为 MiRemoteV 2ch。", "Set Fn as the dictation key in your input method and select MiRemoteV 2ch as the microphone."),

        // Quick action disc editor
        "direction.up": ("上方", "Up"),
        "direction.right": ("右侧", "Right"),
        "direction.down": ("下方", "Down"),
        "direction.left": ("左侧", "Left"),
        "direction.center": ("中心", "Centre"),
        "disc.app_switcher.hint": ("弹出系统切换器，方向键移动高亮，OK 确认。", "Opens the system app switcher; arrow keys move the highlight and OK confirms."),
        "action.choose_app": ("选择 App…", "Choose App…"),
        "shortcuts.not_recorded": ("未录制", "Not Recorded"),
        "action.record": ("录制", "Record"),
        "action.press_key": ("请按键…", "Press a Key…"),
        "action.cancel": ("取消", "Cancel"),
        "action.system_action": ("系统操作", "System Action"),

        // Target picker sheet
        "picker.map_to": ("映射为", "Map to"),
        "picker.record_key": ("录制按键", "Record Key"),
        "picker.press_key": ("请按键盘…", "Press a Key…"),
        "picker.unsupported_key": ("该按键暂不支持映射", "This key cannot be mapped yet"),
        "picker.single_key_only": ("改键值只支持单键；组合键请用返回键或系统操作", "Remapping supports single keys only; use the back key or a system action for combinations"),
        "picker.record_failed": ("无法录制：请授予辅助功能权限", "Cannot record: grant Accessibility permission"),
        "key.group.general": ("通用", "General"),
        "key.group.special": ("特殊", "Special"),
        "key.group.direction": ("方向", "Navigation"),
        "key.group.letters": ("字母", "Letters"),
        "key.group.digits": ("数字", "Digits"),
        "key.group.function": ("功能键", "Function Keys"),

        // Remote keys and mapping targets
        "remote.power": ("电源", "Power"),
        "remote.up": ("上", "Up"),
        "remote.left": ("左", "Left"),
        "remote.ok": ("确定", "OK"),
        "remote.right": ("右", "Right"),
        "remote.down": ("下", "Down"),
        "remote.back": ("返回", "Back"),
        "remote.home": ("主页", "Home"),
        "remote.menu": ("菜单", "Menu"),
        "remote.voice": ("语音", "Voice"),
        "target.passthrough": ("保持原样", "Passthrough"),
        "target.quick_disc": ("快捷圆盘", "Quick Action Disc"),

        // Quick action kinds
        "action.none": ("无", "None"),
        "action.app_switcher": ("应用切换器", "App Switcher"),
        "action.launch_app": ("启动 App", "Launch App"),
        "action.key_shortcut": ("键盘快捷键", "Keyboard Shortcut"),
        "action.open_url": ("打开网址", "Open URL"),
        "binding.no_app": ("未选择 App", "No App Selected"),
        "binding.no_url": ("未设置网址", "No URL Set"),
        "system.f1": ("F1 屏幕亮度 −", "F1 Decrease Brightness"),
        "system.f2": ("F2 屏幕亮度 +", "F2 Increase Brightness"),
        "system.f3": ("F3 调度中心", "F3 Mission Control"),
        "system.f4": ("F4 启动台", "F4 Launchpad"),
        "system.f5": ("F5 键盘亮度 −", "F5 Decrease Keyboard Brightness"),
        "system.f6": ("F6 键盘亮度 +", "F6 Increase Keyboard Brightness"),
        "system.f7": ("F7 上一曲", "F7 Previous Track"),
        "system.f8": ("F8 播放 / 暂停", "F8 Play / Pause"),
        "system.f9": ("F9 下一曲", "F9 Next Track"),
        "system.f10": ("F10 静音", "F10 Mute"),
        "system.f11": ("F11 显示桌面", "F11 Show Desktop"),
        "system.f12": ("F12 音量 +", "F12 Increase Volume"),

        // Dynamic coordinator text
        "common.dash": ("—", "—"),
        "common.raw": ("%@", "%@"),
        "diagnostics.no_key_events": ("尚无按键事件", "No Key Events Yet"),
        "diagnostics.back_key": ("返回 → %@", "Back → %@"),
        "diagnostics.double_tap": ("双击 key=%@", "Double tap key=%@"),
        "diagnostics.long_press": ("长按 key=%@", "Long press key=%@"),
        "diagnostics.monitor.running": ("运行中 (session tap)", "Running (session tap)"),
        "diagnostics.monitor.stopped": ("未启动", "Not Running"),
        "diagnostics.monitor.disabled": ("已关闭", "Disabled"),
        "diagnostics.monitor.failed": ("启动失败，请检查输入监控权限。", "Failed to start. Check Input Monitoring permission."),
        "diagnostics.audio.stats": ("音频: %@ 批 / %@ 样本", "Audio: %@ batches / %@ samples"),
        "error.audio": ("音频错误: %@", "Audio error: %@"),
        "error.record_shortcut": ("无法录制快捷键：请授予输入监控权限", "Cannot record shortcut: grant Input Monitoring permission"),
        "error.mapping": ("映射失败：请授予输入监控权限并重启", "Mapping failed: grant Input Monitoring permission and restart"),
    ]

    private static var isEnglish: Bool {
        LocalizationSettings.shared.locale == .english
    }

    static func text(_ key: String, arguments: [String] = []) -> String {
        guard let entry = strings[key] else { return key }
        let base = isEnglish ? entry.en : entry.zh
        guard !arguments.isEmpty else { return base }
        return String(format: base, arguments: arguments)
    }

    /// Keyboard group identifiers are stable Chinese strings used for sorting;
    /// only their presentation is localized.
    static func groupName(_ group: String) -> String {
        switch group {
        case "通用": return text("key.group.general")
        case "特殊": return text("key.group.special")
        case "方向": return text("key.group.direction")
        case "字母": return text("key.group.letters")
        case "数字": return text("key.group.digits")
        case "功能键": return text("key.group.function")
        default: return group
        }
    }
}

/// A deferred localized message. Storing the key (instead of a rendered
/// string) means a language switch updates existing status text immediately.
struct LocalizedMessage: Equatable {
    let key: String
    let arguments: [String]

    init(_ key: String, arguments: [String] = []) {
        self.key = key
        self.arguments = arguments
    }

    var text: String {
        L10n.text(key, arguments: arguments)
    }
}

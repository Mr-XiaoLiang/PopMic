import Foundation

struct LocalizedMessage: Equatable {
    let key: String
    let arguments: [String]

    init(_ key: String, arguments: [String] = []) {
        self.key = key
        self.arguments = arguments
    }

    var text: String {
        let table: [String: String] = [
            "common.status.stopped": "未连接",
            "connection.status.searching": "正在搜索遥控器…",
            "connection.status.connecting": "正在连接…",
            "connection.status.initializing_voice": "正在初始化语音…",
            "connection.status.connected_to_device": "已连接",
            "connection.status.reconnecting": "正在重新连接…",
            "connection.history.status.cancelled": "已取消",
            "connection.history.status.not_found": "未找到遥控器",
            "connection.history.status.waiting": "等待连接…",
            "connection.error.voice_service_timeout": "语音服务超时",
            "connection.error.invalid_voice_response": "语音响应无效",
            "connection.error.unsupported_16khz_codec": "不支持 16kHz 编码",
            "connection.error.unsupported_8khz_codec": "不支持 8kHz 编码",
            "connection.error.voice_service_missing": "未找到语音服务",
            "connection.error.voice_channel_incomplete": "语音通道不完整",
            "connection.error.voice_channel_subscription_inactive": "语音通道订阅失败",
            "bluetooth.status.off": "蓝牙未开启",
            "bluetooth.status.permission_denied": "蓝牙权限被拒绝",
            "bluetooth.status.unsupported": "蓝牙不可用",
            "bluetooth.status.resetting": "蓝牙正在重置",
            "bluetooth.status.initializing": "蓝牙正在初始化",
            "bluetooth.status.unavailable": "蓝牙不可用",
        ]
        let base = table[key] ?? key
        guard !arguments.isEmpty else { return base }
        return String(format: base, arguments: arguments)
    }
}

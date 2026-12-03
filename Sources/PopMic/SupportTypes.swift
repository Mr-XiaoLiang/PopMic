import Foundation

enum VirtualAudioDeviceDiagnosticKind: String, Equatable {
    case miRemoteV2ch = "miremotev_2ch"
    case blackHole2ch = "blackhole_2ch"
    case other
    case unavailable
}

struct VirtualAudioPlaybackCounters: Equatable {
    var scheduledBuffers = 0
    var scheduledSamples = 0
    var playedBuffers = 0
    var playedSamples = 0
    var interruptedBuffers = 0
    var interruptedSamples = 0
    /// 真正进入设备缓冲的样本数。与 `scheduledSamples` 的区别是它统计写点（增益之后），
    /// 因此可以定位「入队成功但送进设备的内容被改写」这一类失败。
    var writtenSamples = 0
    /// 写点里被 `VirtualAudioOutputLevelPolicy.clampedSample` 硬限幅削平的样本数。
    /// 用户音量超过 100% 时它必然不为零；这是唯一能证明设备收到的信号已经失真的量。
    var clippedSamples = 0
}

struct VirtualAudioOutputDiagnosticSnapshot: Equatable {
    var selectedDeviceKind: VirtualAudioDeviceDiagnosticKind = .unavailable
    var actualDeviceKind: VirtualAudioDeviceDiagnosticKind = .unavailable
    var engineRunning = false
    var playerPlaying = false
    var boundToSelectedDevice: Bool?
    var pendingBuffers = 0
    var pendingSamples = 0
    /// 写点实际使用的用户音量（百分比）。设备里收到的信号 = 原始样本 × 这个值 / 100，再限幅。
    var outputLevelPercent = 0
    var counters = VirtualAudioPlaybackCounters()
}


enum VoiceKeyMode: String, Codable, CaseIterable, Identifiable {
    case function = "fn"
    var id: String { rawValue }
    var usesHardwareMapping: Bool { true }
}

import AVFoundation
import AudioExceptionGuard
import CoreAudio
import Foundation

/// Minimal virtual microphone writer.
/// Enqueues 16 kHz mono PCM into a Core Audio device chosen by UID.
final class VirtualAudioOutput {
    private let engine = AVAudioEngine()
    private let player = AVAudioPlayerNode()
    private let queue = DispatchQueue(label: "popmic.audio.queue", qos: .userInteractive)
    private let sourceFormat = AVAudioFormat(
        commonFormat: .pcmFormatFloat32,
        sampleRate: 16_000,
        channels: 1,
        interleaved: false
    )!

    private var configured = false
    private var generation: UInt64 = 0

    var onError: ((String) -> Void)?

    func selectDevice(uid: String) -> Bool {
        guard let deviceID = Self.deviceID(forUID: uid) else {
            onError?("Virtual audio device not found: \(uid)")
            return false
        }
        var configuredSuccess = false
        queue.sync {
            // Device selection must happen while the engine is stopped.
            if engine.isRunning { engine.stop() }
            if !configured {
                engine.attach(player)
                engine.connect(player, to: engine.mainMixerNode, format: sourceFormat)
                configured = true
            }
            guard let outputUnit = engine.outputNode.audioUnit else {
                onError?("Cannot access output audio unit")
                return
            }
            var localID = deviceID
            let status = AudioUnitSetProperty(
                outputUnit,
                kAudioOutputUnitProperty_CurrentDevice,
                kAudioUnitScope_Global,
                0,
                &localID,
                UInt32(MemoryLayout<AudioDeviceID>.size)
            )
            guard status == noErr else {
                onError?("AudioUnitSetProperty failed: \(status)")
                return
            }
            // Configure only. The engine starts on demand when a voice session
            // begins, which keeps an idle PopMic from holding an audio unit and
            // its buffers alive.
            engine.prepare()
            configuredSuccess = true
        }
        return configuredSuccess
    }

    /// Starts the engine and player for an incoming voice session.
    func ensureRunning() {
        queue.async {
            guard self.configured else { return }
            if !self.engine.isRunning {
                do {
                    try self.engine.start()
                } catch {
                    self.onError?("AVAudioEngine start failed: \(error.localizedDescription)")
                    return
                }
            }
            if !self.player.isPlaying {
                RemoteMicTryPlayAudioPlayerNode(self.player)
            }
        }
    }

    /// Stops the engine after a session drains, releasing its resources.
    func suspend() {
        queue.async {
            self.player.stop()
            if self.engine.isRunning { self.engine.stop() }
        }
    }

    func enqueue(samples: [Int16]) {
        guard configured, !samples.isEmpty else { return }
        let current = generation
        queue.async {
            guard current == self.generation else { return }
            guard let buffer = self.makeBuffer(samples) else { return }
            self.player.scheduleBuffer(buffer, completionHandler: nil)
        }
    }

    func reset() {
        // Drop any in-flight stale batches by bumping generation, but keep the
        // player running. Stopping/resetting the player would leave it silent
        // because enqueue only schedules buffers and never calls play again.
        generation &+= 1
    }

    private func makeBuffer(_ samples: [Int16]) -> AVAudioPCMBuffer? {
        guard let buffer = AVAudioPCMBuffer(
            pcmFormat: sourceFormat,
            frameCapacity: AVAudioFrameCount(samples.count)
        ) else { return nil }
        buffer.frameLength = AVAudioFrameCount(samples.count)
        guard let floats = buffer.floatChannelData?[0] else { return nil }
        for (index, sample) in samples.enumerated() {
            floats[index] = Float(sample) / 32768.0
        }
        return buffer
    }

    static func availableInputDevices() -> [(id: AudioDeviceID, uid: String, name: String)] {
        var size: UInt32 = 0
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDevices,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        guard AudioObjectGetPropertyDataSize(
            AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &size
        ) == noErr else { return [] }
        let count = Int(size) / MemoryLayout<AudioDeviceID>.size
        var ids = [AudioDeviceID](repeating: 0, count: count)
        guard AudioObjectGetPropertyData(
            AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &size, &ids
        ) == noErr else { return [] }
        var seenUIDs = Set<String>()
        return ids.compactMap { id -> (AudioDeviceID, String, String)? in
            // Only devices that actually expose input channels can feed an input method.
            guard inputChannelCount(id) > 0,
                  let uid = stringProperty(id, selector: kAudioDevicePropertyDeviceUID),
                  let name = stringProperty(id, selector: kAudioObjectPropertyName),
                  // AVAudioEngine publishes a process-private aggregate while alive;
                  // it is a routing detail, not a user-selectable microphone.
                  !uid.hasPrefix("CADefaultDeviceAggregate-"),
                  seenUIDs.insert(uid).inserted
            else { return nil }
            return (id, uid, name)
        }
        .sorted { $0.2.localizedStandardCompare($1.2) == .orderedAscending }
    }

    private static func inputChannelCount(_ deviceID: AudioDeviceID) -> Int {
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyStreamConfiguration,
            mScope: kAudioObjectPropertyScopeInput,
            mElement: kAudioObjectPropertyElementMain
        )
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(deviceID, &address, 0, nil, &size) == noErr,
              size >= UInt32(MemoryLayout<AudioBufferList>.size) else { return 0 }
        let raw = UnsafeMutableRawPointer.allocate(
            byteCount: Int(size),
            alignment: MemoryLayout<AudioBufferList>.alignment
        )
        defer { raw.deallocate() }
        guard AudioObjectGetPropertyData(deviceID, &address, 0, nil, &size, raw) == noErr else {
            return 0
        }
        let list = UnsafeMutableAudioBufferListPointer(
            raw.assumingMemoryBound(to: AudioBufferList.self)
        )
        return list.reduce(0) { $0 + Int($1.mNumberChannels) }
    }

    static func deviceID(forUID uid: String) -> AudioDeviceID? {
        availableInputDevices().first { $0.uid == uid }?.id
    }

    private static func stringProperty(_ id: AudioDeviceID, selector: AudioObjectPropertySelector) -> String? {
        var address = AudioObjectPropertyAddress(
            mSelector: selector,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(id, &address, 0, nil, &size) == noErr else { return nil }
        var value = CFString?.none
        let status = withUnsafeMutablePointer(to: &value) { ptr in
            AudioObjectGetPropertyData(id, &address, 0, nil, &size, ptr)
        }
        guard status == noErr, let string = value else { return nil }
        return string as String
    }
}

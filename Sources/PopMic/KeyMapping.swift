import CoreGraphics
import Foundation

/// Physical remote buttons that can be remapped.
/// Volume keys are intentionally absent: the user keeps them native.
enum RemoteKey: String, CaseIterable, Identifiable, Codable {
    case power, up, left, ok, right, down, back, home, menu, tv, voice

    var id: String { rawValue }

    /// HID keyboard-page usage reported by RC003.
    var usage: UInt16 {
        switch self {
        case .power: return 0x66
        case .up: return 0x52
        case .left: return 0x50
        case .ok: return 0x28
        case .right: return 0x4F
        case .down: return 0x51
        case .back: return 0xF1
        case .home: return 0x4A
        case .menu: return 0x65
        case .tv: return 0x35
        case .voice: return 0x3E
        }
    }

    var displayName: String {
        switch self {
        case .power: return L("remote.power")
        case .up: return L("remote.up")
        case .left: return L("remote.left")
        case .ok: return L("remote.ok")
        case .right: return L("remote.right")
        case .down: return L("remote.down")
        case .back: return L("remote.back")
        case .home: return L("remote.home")
        case .menu: return L("remote.menu")
        case .tv: return "TV"
        case .voice: return L("remote.voice")
        }
    }

    var isRemappable: Bool {
        self != .voice // the voice key must stay on Fn for dictation
    }
}

/// A target keyboard key expressed as a HID usage.
struct KeyboardTarget: Identifiable, Equatable {
    let usage: UInt16?
    let label: String
    let group: String

    var id: String { "\(usage ?? 0xFFFF)-\(label)" }
    var isPassthrough: Bool { usage == nil }

    static var passthrough: KeyboardTarget {
        KeyboardTarget(usage: nil, label: L("target.passthrough"), group: "通用")
    }
    static let fn = KeyboardTarget(usage: 0x0300, label: "Fn", group: "通用") // placeholder; mapped specially

    static var all: [KeyboardTarget] {
        var items: [KeyboardTarget] = [passthrough]
        items += [
            KeyboardTarget(usage: 0x29, label: "Esc", group: "特殊"),
            KeyboardTarget(usage: 0x28, label: "Return", group: "特殊"),
            KeyboardTarget(usage: 0x2B, label: "Tab", group: "特殊"),
            KeyboardTarget(usage: 0x2C, label: "Space", group: "特殊"),
            KeyboardTarget(usage: 0x2A, label: "Delete", group: "特殊"),
        ]
        items += [
            KeyboardTarget(usage: 0x52, label: "↑", group: "方向"),
            KeyboardTarget(usage: 0x51, label: "↓", group: "方向"),
            KeyboardTarget(usage: 0x50, label: "←", group: "方向"),
            KeyboardTarget(usage: 0x4F, label: "→", group: "方向"),
            KeyboardTarget(usage: 0x4A, label: "Home", group: "方向"),
            KeyboardTarget(usage: 0x4D, label: "End", group: "方向"),
            KeyboardTarget(usage: 0x4B, label: "Page Up", group: "方向"),
            KeyboardTarget(usage: 0x4E, label: "Page Down", group: "方向"),
            KeyboardTarget(usage: 0x49, label: "Insert", group: "方向"),
        ]
        // Letters
        let letters = Array("ABCDEFGHIJKLMNOPQRSTUVWXYZ")
        for (index, letter) in letters.enumerated() {
            items.append(KeyboardTarget(usage: UInt16(0x04 + index), label: String(letter), group: "字母"))
        }
        // Digits 1..9 then 0
        for index in 0..<9 {
            items.append(KeyboardTarget(usage: UInt16(0x1E + index), label: "\(index + 1)", group: "数字"))
        }
        items.append(KeyboardTarget(usage: 0x27, label: "0", group: "数字"))
        // Function keys
        for index in 0..<12 {
            items.append(KeyboardTarget(usage: UInt16(0x3A + index), label: "F\(index + 1)", group: "功能键"))
        }
        return items
    }

    static func label(for usage: UInt16?) -> String {
        guard let usage else { return L("target.passthrough") }
        // F20 is reserved for opening the radial disc, not a user-facing key.
        if usage == 0x6F { return L("target.quick_disc") }
        return all.first { $0.usage == usage && !$0.isPassthrough }?.label ?? "0x\(String(usage, radix: 16))"
    }

    static func target(for usage: UInt16?) -> KeyboardTarget {
        guard let usage else { return .passthrough }
        return all.first { $0.usage == usage && !$0.isPassthrough } ?? .passthrough
    }

    /// HID keyboard-page usage → macOS virtual key code, for keys the HID
    /// fallback has to synthesize (e.g. the back button).
    static let macOSKeyCode: [UInt16: CGKeyCode] = [
        0x04: 0, 0x05: 11, 0x06: 8, 0x07: 2, 0x08: 14, 0x09: 3, 0x0A: 5,
        0x0B: 4, 0x0C: 34, 0x0D: 38, 0x0E: 40, 0x0F: 37, 0x10: 46, 0x11: 45,
        0x12: 31, 0x13: 35, 0x14: 12, 0x15: 15, 0x16: 1, 0x17: 17, 0x18: 32,
        0x19: 9, 0x1A: 13, 0x1B: 7, 0x1C: 16, 0x1D: 6,
        0x1E: 18, 0x1F: 19, 0x20: 20, 0x21: 21, 0x22: 23, 0x23: 22,
        0x24: 26, 0x25: 28, 0x26: 25, 0x27: 29,
        0x28: 36, 0x29: 53, 0x2A: 51, 0x2B: 48, 0x2C: 49,
        0x4F: 124, 0x50: 123, 0x51: 125, 0x52: 126,
        0x4A: 115, 0x4D: 119, 0x4B: 116, 0x4E: 121, 0x49: 114,
        0x3A: 122, 0x3B: 120, 0x3C: 99, 0x3D: 118, 0x3E: 96, 0x3F: 97,
        0x40: 98, 0x41: 100, 0x42: 101, 0x43: 109, 0x44: 103, 0x45: 111,
    ]

    static func keyCode(forHIDUsage usage: UInt16) -> CGKeyCode? {
        macOSKeyCode[usage]
    }

    static let hidUsageByKeyCode: [CGKeyCode: UInt16] = {
        var result: [CGKeyCode: UInt16] = [:]
        for (usage, code) in macOSKeyCode where result[code] == nil {
            result[code] = usage
        }
        return result
    }()
}

/// One remote button's target. `nil` target means "leave native behavior".
struct KeyMapping: Codable, Equatable {
    var remote: RemoteKey
    var targetUsage: UInt16?
}

/// Applies a mapping table to the remote's IOHIDService UserKeyMapping.
final class KeyMappingEngine {
    private let serviceProvider: () -> [RemoteVoiceMappingService]
    private var originals: [UInt64: [HIDUsageMapping]] = [:]

    init(serviceProvider: @escaping () -> [RemoteVoiceMappingService] = {
        RemoteVoiceFunctionMapper.systemServices(vendor: 0x2717, products: [0x32B8])
    }) {
        self.serviceProvider = serviceProvider
    }

    static func sourceUsage(_ usage: UInt16) -> UInt64 {
        UInt64(7) << 32 | UInt64(usage)
    }

    static func destinationUsage(_ usage: UInt16) -> UInt64 {
        UInt64(7) << 32 | UInt64(usage)
    }

    /// Voice always maps to Apple Fn so dictation keeps working.
    static let fnDestination: UInt64 = UInt64(0xFF) << 32 | 3

    @discardableResult
    func apply(_ mappings: [KeyMapping]) -> Bool {
        let services = serviceProvider()
        guard !services.isEmpty else { return false }

        let managedSources = Set(mappings.map { Self.sourceUsage($0.remote.usage) })
        var anyApplied = false

        for service in services {
            guard let registryID = service.registryID else { continue }
            if originals[registryID] == nil {
                originals[registryID] = service.readMappings()
            }
            let current = service.readMappings()
            var desired = current.filter { !managedSources.contains($0.source) }
            for mapping in mappings {
                // 0xF1 is not a standard keyboard usage; macOS ignores its
                // UserKeyMapping entry, so the back button is handled by the
                // HID report listener instead.
                guard mapping.remote != .back else { continue }
                let source = Self.sourceUsage(mapping.remote.usage)
                if mapping.remote == .voice {
                    desired.append(HIDUsageMapping(source: source, destination: Self.fnDestination))
                } else if let target = mapping.targetUsage {
                    desired.append(HIDUsageMapping(
                        source: source,
                        destination: Self.destinationUsage(target)
                    ))
                }
            }
            if service.setMappings(desired) { anyApplied = true }
        }
        return anyApplied
    }

    func restore() {
        let services = serviceProvider()
        for service in services {
            guard let registryID = service.registryID,
                  let original = originals[registryID] else { continue }
            _ = service.setMappings(original)
        }
        originals.removeAll()
    }

    /// Default table: power=Esc, TV=F20 (disc), back=Backspace, voice=Fn,
    /// everything else passes through.
    static func defaults() -> [KeyMapping] {
        [
            KeyMapping(remote: .power, targetUsage: 0x29),
            KeyMapping(remote: .tv, targetUsage: 0x6F), // F20 opens the disc
            KeyMapping(remote: .back, targetUsage: 0x2A),
            KeyMapping(remote: .voice, targetUsage: nil),
            KeyMapping(remote: .up, targetUsage: nil),
            KeyMapping(remote: .down, targetUsage: nil),
            KeyMapping(remote: .left, targetUsage: nil),
            KeyMapping(remote: .right, targetUsage: nil),
            KeyMapping(remote: .ok, targetUsage: nil),
            KeyMapping(remote: .home, targetUsage: nil),
            KeyMapping(remote: .menu, targetUsage: nil),
        ]
    }
}

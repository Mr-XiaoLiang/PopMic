import Foundation
import OSLog

final class AppLogger {
    static let shared = AppLogger()

    private let logger = Logger(subsystem: "com.popmic.app", category: "voice")

    func write(_ message: String) {
        logger.info("\(message, privacy: .public)")
    }

    func writeSynchronously(_ message: String, at date: Date = Date()) {
        write(message)
    }

    static func errorFields(_ error: Error) -> String {
        let cocoaError = error as NSError
        return errorFields(domain: cocoaError.domain, code: cocoaError.code)
    }

    static func errorFields(domain: String, code: Int, fieldPrefix: String = "error") -> String {
        let prefix = stableToken(fieldPrefix)
        return "\(prefix)_domain=\(stableToken(domain)) \(prefix)_code=\(code)"
    }

    static func optionalErrorFields(_ error: Error?) -> String {
        guard let error else { return "error_domain=none error_code=0" }
        return errorFields(error)
    }

    private static func stableToken(_ value: String) -> String {
        let token = String(value.unicodeScalars.map { scalar -> Character in
            switch scalar.value {
            case 48...57, 65...90, 97...122, 45, 46, 95:
                return Character(String(scalar))
            default:
                return "_"
            }
        })
        return token.isEmpty ? "unknown" : token
    }
}

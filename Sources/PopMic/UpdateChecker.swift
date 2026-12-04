import AppKit
import Foundation

/// Checks the latest GitHub release for PopMic.
enum UpdateChecker {
    static let repositoryURL = URL(string: "https://github.com/Mr-XiaoLiang/PopMic")!
    static let releasesURL = URL(string: "https://github.com/Mr-XiaoLiang/PopMic/releases")!
    private static let apiURL = URL(
        string: "https://api.github.com/repos/Mr-XiaoLiang/PopMic/releases/latest"
    )!

    enum CheckResult {
        case upToDate(String)
        case updateAvailable(version: String, pageURL: URL, downloadURL: URL?)
        case failed(String)
    }

    static var currentVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0.0.0"
    }

    static func check(completion: @escaping @MainActor (CheckResult) -> Void) {
        var request = URLRequest(url: apiURL)
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.setValue("PopMic", forHTTPHeaderField: "User-Agent")
        request.timeoutInterval = 10

        URLSession.shared.dataTask(with: request) { data, _, error in
            let result: CheckResult
            if let error {
                result = .failed(error.localizedDescription)
            } else if let data,
                      let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                      let tag = json["tag_name"] as? String {
                let remote = Self.normalized(tag)
                let page = (json["html_url"] as? String).flatMap(URL.init(string:)) ?? releasesURL
                // Prefer a direct .pkg asset so the button downloads instead of
                // just opening the release page.
                var download: URL?
                if let assets = json["assets"] as? [[String: Any]] {
                    for asset in assets {
                        guard let name = asset["name"] as? String,
                              name.lowercased().hasSuffix(".pkg"),
                              let link = asset["browser_download_url"] as? String else { continue }
                        download = URL(string: link)
                        break
                    }
                }
                if Self.isNewer(remote, than: currentVersion) {
                    result = .updateAvailable(version: remote, pageURL: page, downloadURL: download)
                } else {
                    result = .upToDate(currentVersion)
                }
            } else {
                result = .failed(L("error.parse_version"))
            }
            Task { @MainActor in completion(result) }
        }.resume()
    }

    static func openReleasesPage() {
        NSWorkspace.shared.open(releasesURL)
    }

    static func openRepositoryPage() {
        NSWorkspace.shared.open(repositoryURL)
    }

    private static func normalized(_ tag: String) -> String {
        var value = tag.trimmingCharacters(in: .whitespacesAndNewlines)
        if value.lowercased().hasPrefix("v") { value.removeFirst() }
        return value
    }

    /// Numeric dotted comparison; non-numeric components are treated as 0.
    static func isNewer(_ remote: String, than local: String) -> Bool {
        let remoteParts = remote.split(separator: ".").map { Int($0) ?? 0 }
        let localParts = local.split(separator: ".").map { Int($0) ?? 0 }
        let count = max(remoteParts.count, localParts.count)
        for index in 0..<count {
            let r = index < remoteParts.count ? remoteParts[index] : 0
            let l = index < localParts.count ? localParts[index] : 0
            if r > l { return true }
            if r < l { return false }
        }
        return false
    }
}

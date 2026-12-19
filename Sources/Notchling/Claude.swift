import Foundation
import Security

enum Keychain {
    private static let service = "app.notchling"
    private static let account = "anthropic-api-key"

    private static var base: [CFString: Any] {
        [kSecClass: kSecClassGenericPassword, kSecAttrService: service, kSecAttrAccount: account]
    }

    static func save(_ value: String) {
        delete()
        var q = base
        q[kSecValueData] = Data(value.utf8)
        SecItemAdd(q as CFDictionary, nil)
    }

    static func read() -> String? {
        var q = base
        q[kSecReturnData] = true
        q[kSecMatchLimit] = kSecMatchLimitOne
        var out: CFTypeRef?
        guard SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess, let d = out as? Data else { return nil }
        return String(data: d, encoding: .utf8)
    }

    static func delete() { SecItemDelete(base as CFDictionary) }
}

enum Credential {
    case apiKey(String, source: String)
    case bearer(String)

    @MainActor var label: String {
        switch self {
        case .apiKey(_, let source): tr("API key (\(source))", "API kulcs (\(source))")
        case .bearer: tr("ant sign-in (Claude Console)", "ant bejelentkezés (Claude Console)")
        }
    }
}

enum ClaudeAuth {
    /// Keychain key → ANTHROPIC_API_KEY → `ant auth login` session.
    static func resolve() async -> Credential? {
        if let k = Keychain.read(), !k.isEmpty { return .apiKey(k, source: "Keychain") }
        if let k = ProcessInfo.processInfo.environment["ANTHROPIC_API_KEY"], !k.isEmpty {
            return .apiKey(k, source: "env")
        }
        if let t = await antAccessToken() { return .bearer(t) }
        return nil
    }

    private static func antPath() -> String? {
        let home = NSHomeDirectory()
        return ["/opt/homebrew/bin/ant", "/usr/local/bin/ant", "\(home)/go/bin/ant", "\(home)/.local/bin/ant"]
            .first { FileManager.default.isExecutableFile(atPath: $0) }
    }

    private static func antAccessToken() async -> String? {
        guard let path = antPath() else { return nil }
        return await Task.detached {
            let p = Process()
            p.executableURL = URL(fileURLWithPath: path)
            p.arguments = ["auth", "print-credentials", "--access-token"]
            let out = Pipe()
            p.standardOutput = out
            p.standardError = FileHandle.nullDevice
            do { try p.run() } catch { return nil }
            let data = out.fileHandleForReading.readDataToEndOfFile()
            p.waitUntilExit()
            guard p.terminationStatus == 0,
                  let s = String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines),
                  !s.isEmpty, !s.contains(" ") else { return nil }
            return s
        }.value
    }
}


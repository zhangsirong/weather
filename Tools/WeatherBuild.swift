// macOS only. Build and run with Tools/install-weather-build.sh.
// No credential is read from a command line argument, environment variable or project file.
import AppKit
import CryptoKit
import Security

private let item: [String: Any] = [
    kSecClass as String: kSecClassGenericPassword,
    kSecAttrService as String: "com.zhang.myweather.build.qweather",
    kSecAttrAccount as String: "release"
]

private struct Credential: Codable {
    let host: String
    let key: String

    var valid: Bool {
        host.range(of: #"\A[a-z0-9-]{1,63}(\.[a-z0-9-]{1,63})?\.qweatherapi\.com\z"#, options: .regularExpression) != nil &&
        key.range(of: #"\A[A-Za-z0-9_-]{16,128}\z"#, options: .regularExpression) != nil
    }

    func store() throws {
        let attributes = [kSecValueData as String: try JSONEncoder().encode(self)]
        var status = SecItemUpdate(item as CFDictionary, attributes as CFDictionary)
        if status == errSecItemNotFound {
            var new = item
            new[kSecValueData as String] = attributes[kSecValueData as String]
            new[kSecAttrLabel as String] = "小猪天气 · 和风打包凭据"
            status = SecItemAdd(new as CFDictionary, nil)
        }
        guard status == errSecSuccess else { throw BuildError.keychain }
    }

    static func load() throws -> Self {
        var query = item
        query[kSecReturnData as String] = true
        var output: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &output) == errSecSuccess,
              let data = output as? Data,
              let credential = try? JSONDecoder().decode(Credential.self, from: data),
              credential.valid else { throw BuildError.keychain }
        return credential
    }
}

private enum BuildError: Error { case keychain, arguments, verify }

private final class Setup: NSObject, NSWindowDelegate {
    let host = NSTextField(frame: NSRect(x: 20, y: 121, width: 400, height: 27))
    let key = NSSecureTextField(frame: NSRect(x: 20, y: 81, width: 400, height: 27))
    let status = NSTextField(labelWithString: "只保存到当前 Mac 钥匙串，用于主程序与组件打包。")
    let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 440, height: 202),
                          styleMask: [.titled,.closable], backing: .buffered, defer: false)
    func start() {
        window.title = "小猪天气 · 本机打包配置"
        window.delegate = self
        window.center()
        host.placeholderString = "和风 API Host（域名）"
        key.placeholderString = "专用 API KEY"
        status.frame = NSRect(x:20, y:157, width:400, height:24)
        let button = NSButton(title:"保存到登录钥匙串",target:self,action:#selector(store))
        button.frame = NSRect(x:125, y:22, width:190, height:38)
        for view in [host,key,status,button] as [NSView] { window.contentView?.addSubview(view) }
        window.makeKeyAndOrderFront(nil)
        window.makeFirstResponder(host)
        NSApp.activate(ignoringOtherApps:true)
    }

    @objc func store() {
        let data = Credential(host:host.stringValue.lowercased().trimmingCharacters(in:.whitespacesAndNewlines),
                              key:key.stringValue.trimmingCharacters(in:.whitespacesAndNewlines))
        guard data.valid else { status.stringValue = "域名或密钥格式有误，请核对。"; return }
        do {
            try data.store()
            key.stringValue = ""
            let saved = try Credential.load()
            guard saved.key == data.key && saved.host == data.host else { throw BuildError.verify }
            print("Saved the build credential to the login keychain.")
            NSApp.terminate(nil)
        } catch { status.stringValue = "无法读写本机钥匙串，请检查钥匙串是否已解锁。" }
    }
    func windowWillClose(_ notification: Notification) { NSApp.terminate(nil) }
}

private func seal(_ credential: Credential, args: [String]) throws {
    guard args.count == 7, ["com.zhang.myweather", "com.zhang.myweather.widgets",
            "com.zhang.myweather.Repair", "com.zhang.myweather.Repair.widgets"].contains(args[2]),
          !args[3].isEmpty, !args[4].isEmpty else { throw BuildError.arguments }
    let binding = Data(args[2...4].joined(separator: "|").utf8)
    let key = SymmetricKey(size: .bits256)
    let message = try JSONEncoder().encode(credential)
    let box = try AES.GCM.seal(message, using: key, authenticating: binding)
    guard let payload = box.combined,
          try AES.GCM.open(box, using: key, authenticating: binding) == message else { throw BuildError.verify }
    let values = key.withUnsafeBytes { $0.map { String($0) }.joined(separator: ",") }
    let header = "static const unsigned char ZSRWeatherMaterial[] = {" + values + "};\n"
    try Data(header.utf8).write(to:URL(fileURLWithPath:args[5]),options:.atomic)
    try payload.write(to:URL(fileURLWithPath:args[6]),options:.atomic)
}

// Inspect without printing any matches or the expected secret.
private func verify(_ credential: Credential, paths: [String]) throws {
    guard !paths.isEmpty else { throw BuildError.arguments }
    let patterns = [credential.key, Data(credential.key.utf8).base64EncodedString(), credential.host]
    for path in paths {
        let bytes = try Data(contentsOf:URL(fileURLWithPath:path),options:.mappedIfSafe)
        guard patterns.allSatisfy({bytes.range(of:Data($0.utf8)) == nil}) else { throw BuildError.verify }
    }
    print("Plaintext check passed for \(paths.count) files.")
}

do {
    let args = CommandLine.arguments
    switch args.dropFirst().first {
    case "--setup":
        let app = NSApplication.shared
        app.setActivationPolicy(.regular)
        let controller = Setup()
        controller.start()
        app.run()
    case "--seal": try seal(Credential.load(),args:args)
    case "--verify": try verify(Credential.load(),paths:Array(args.dropFirst(2)))
    case "--ready": _ = try Credential.load()
    default: throw BuildError.arguments
    }
} catch {
    fputs("error: PigWeather build configuration unavailable or invalid. Check the login keychain and build inputs.\n",stderr)
    exit(1)
}

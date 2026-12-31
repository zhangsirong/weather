import CryptoKit
import Foundation

/// Both targets use the same code, with independently sealed resources.
@objc(ZSRWeatherVault)
final class WeatherServiceVault: NSObject {
    @objc(openMaterial:)
    static func openMaterial(_ material: Data) -> Data? {
        let bundle = Bundle.main
        guard let id = bundle.bundleIdentifier,
              let version = bundle.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String,
              let build = bundle.object(forInfoDictionaryKey: "CFBundleVersion") as? String,
              let url = bundle.url(forResource: "PigWeatherService", withExtension: "bin"),
              let payload = try? Data(contentsOf: url) else { return nil }
        let binding = Data([id, version, build].joined(separator: "|").utf8)
        return decode(payload, material: material, binding: binding)
    }

    static func decode(_ payload: Data, material: Data, binding: Data) -> Data? {
        guard material.count == 32, let box = try? AES.GCM.SealedBox(combined: payload) else { return nil }
        return try? AES.GCM.open(box, using: SymmetricKey(data: material), authenticating: binding)
    }
}

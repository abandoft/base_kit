import Foundation
import CoreFoundation

enum ApplePreferences {
    private enum Invalid: LocalizedError {
        case store, value, appGroup

        var errorDescription: String? {
            switch self {
            case .store: return "Could not open the UserDefaults store."
            case .value: return "Invalid preference value."
            case .appGroup: return "Expected an iOS App Group identifier such as group.com.example.shared."
            }
        }
    }

    private static func suiteName(_ args: [String: Any]) throws -> String? {
        if let suite = args["suite"] as? String {
            #if os(iOS)
            guard suite.hasPrefix("group."), suite != "group." else { throw Invalid.appGroup }
            #endif
            return suite
        }
        guard let name = args["storeName"] as? String else { return nil }
        #if os(iOS)
        guard let bundle = Bundle.main.bundleIdentifier else { throw Invalid.store }
        return "com.abandoft.base_kit.\(bundle).\(name)"
        #else
        return name
        #endif
    }

    static func handle(_ method: String, _ args: [String: Any]) throws -> Any? {
        let name = try suiteName(args)
        let store: UserDefaults
        if let name = name {
            guard let suite = UserDefaults(suiteName: name) else { throw Invalid.store }
            store = suite
        } else { store = .standard }
        let prefix = args["keyPrefix"] as? String ?? ""
        if method == "preferences.write" {
            guard let key = args["key"] as? String, let wire = args["value"] as? String else { throw Invalid.value }
            store.set(try decode(wire), forKey: key)
            return nil
        }
        let requested = args["keys"] as? [String]
        if method == "preferences.read", args["lookup"] as? Bool == true, let key = requested?.first {
            // A single lookup also sees defaults registered by the host app.
            guard let raw = store.object(forKey: key), let value = try encode(raw) else { return [String: String]() }
            return [key: value]
        }
        let domain = name ?? Bundle.main.bundleIdentifier
        let saved = domain.flatMap { store.persistentDomain(forName: $0) } ?? [:]
        let keys = requested ?? Array(saved.keys)
        var values: [String: String] = [:]
        for key in keys where key.hasPrefix(prefix) {
            guard let raw = saved[key], let value = try encode(raw) else { continue }
            if method == "preferences.clear" { store.removeObject(forKey: key) }
            else { values[key] = value }
        }
        return method == "preferences.read" ? values : nil
    }

    private static func decode(_ wire: String) throws -> Any {
        let body = String(wire.dropFirst())
        switch wire.first {
        case "s": return body
        case "b": return body == "1"
        case "i": if let v = Int64(body) { return NSNumber(value: v) }
        case "d": if let v = Double(body) { return NSNumber(value: v) }
        case "l": return try JSONDecoder().decode([String].self, from: Data(body.utf8))
        default: break
        }
        throw Invalid.value
    }

    private static func encode(_ value: Any) throws -> String? {
        if let string = value as? String { return "s" + string }
        if let list = value as? [String] { return "l" + String(decoding: try JSONEncoder().encode(list), as: UTF8.self) }
        guard let n = value as? NSNumber else { return nil }
        if CFGetTypeID(n) == CFBooleanGetTypeID() { return n.boolValue ? "b1" : "b0" }
        if ["f", "d"].contains(String(cString: n.objCType)) {
            let d = n.doubleValue
            return "d" + (d.isNaN ? "NaN" : d == .infinity ? "Infinity" : d == -.infinity ? "-Infinity" : String(d))
        }
        return "i" + n.stringValue
    }
}

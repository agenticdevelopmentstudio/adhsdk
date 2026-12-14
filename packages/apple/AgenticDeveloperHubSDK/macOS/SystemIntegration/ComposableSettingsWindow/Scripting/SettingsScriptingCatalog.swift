import AppKit
import AgenticDeveloperHubSDKCore

/// A settings panel scripts never see: privacy UI (the permissions panel, the
/// Secrets panel, the browser's privacy panel, the Coding Partner's
/// permissions, the hub accounts). The scripting catalog never builds one, so
/// nothing it shows becomes a `setting` element.
@MainActor
public protocol UnscriptableSettingsPanel: AnyObject {}

/// Which settings scripts may never read or set, whatever panel shows them:
/// every `isSecure` setting and the privacy settings the scripting design
/// leaves out (agent and session privacy, the privacy words, the Secrets
/// window's locks, browser automation, the Coding Partner's permissions).
public enum SettingsScriptingPolicy {

    /// Refused by exact name.
    public static let privateNames: Set<String> = [
        "browser.accepts_cookies",
        "browser.fraud_warning",
        "browser.history_retention",
        "browser.lockdown_mode",
        "browser.media_capture",
        "browser.private_browsing",
        "browser.records_history",
        "browser.upgrades_to_https",
        "partner.permission_mode",
        "ai_api_key"
    ]

    /// Refused by prefix: every key in these families is a privacy setting.
    public static let privatePrefixes: [String] = [
        "browser.privacy.",
        "browser.agent_privacy.",
        "browser.agent.",
        "browser.automation.",
        "secrets.",
        "privacy.",
        "partner.allowed_tools"
    ]

    public static func isPrivate(name: String, isSecure: Bool = false) -> Bool {
        isSecure || privateNames.contains(name) || privatePrefixes.contains { name.hasPrefix($0) }
    }
}

/// Every setting the settings window's panels show, learned by building them.
///
/// The panels name their settings in many shapes (a view model over a
/// `UserSetting`, closures over a store, a font pair), so rather than ask each
/// one, the catalog builds every scriptable panel once, on the first script
/// that asks, with `SettingsStore.readObserver` pointed at itself, and keeps
/// each `UserSettings.shared` read it hears whose value is plain (a boolean,
/// number, text or a list of them). Reads and writes then go straight to
/// `UserSettings.shared`, so every observer of the setting (the panel's row
/// included, on its next refresh) sees a script's change as it sees the
/// panel's.
@MainActor
public final class SettingsScriptingCatalog: SettingsReadObserving {

    public static let shared = SettingsScriptingCatalog()

    /// One setting, type-erased.
    public struct Entry {
        public let name: String
        public let isSecure: Bool
        public internal(set) var title: String?
        let read: @MainActor () -> Any
        let write: @MainActor (Any) throws -> Void
        let defaultValue: Any
        let choices: [Any]
        public var isRefused: Bool { SettingsScriptingPolicy.isPrivate(name: name, isSecure: isSecure) }
    }

    private(set) var entries: [String: Entry] = [:]
    private var order: [String] = []
    private var captureDepth = 0
    private var titles: [String] = []
    private var pendingTitles: [String: String] = [:]

    /// Builds every scriptable panel, through `capture`. Set by the settings
    /// feature; run once, and again after a panel is added.
    var loader: (() -> Void)?
    var needsLoad = true

    init() {}

    // MARK: - Capturing

    /// Runs `body` with reads recorded.
    public func capture(_ body: () -> Void) {
        if captureDepth == 0 { SettingsStore.readObserver = self }
        captureDepth += 1
        defer {
            captureDepth -= 1
            if captureDepth == 0 { SettingsStore.readObserver = nil }
        }
        body()
    }

    /// Whether reads are being recorded now.
    public var isCapturing: Bool { captureDepth > 0 }

    /// Runs `body` with every read in it titled `title`: the row's label.
    public func withTitle(_ title: String, _ body: () -> Void) {
        titles.append(title)
        defer { titles.removeLast() }
        body()
    }

    /// The row's label for `name`, from a view model that names its setting.
    public func noteTitle(_ title: String, for name: String) {
        guard !title.isEmpty else { return }
        if entries[name] != nil {
            if entries[name]?.title == nil { entries[name]?.title = title }
        } else {
            pendingTitles[name] = title
        }
    }

    public func didRead<Value: Codable & Sendable>(_ key: any StorableSetting<Value>, from store: SettingsStore) {
        guard captureDepth > 0, store === UserSettings.shared else { return }
        record(key)
    }

    /// Adds `key` when its value encodes; returns whether it is there now. A
    /// plain value reads as itself, anything else (a record, a list of
    /// records) as its JSON text, and is set from JSON text.
    @discardableResult
    public func record<Value: Codable & Sendable>(_ key: any StorableSetting<Value>) -> Bool {
        let name = key.name
        if var entry = entries[name] {
            if entry.title == nil, let title = titles.last {
                entry.title = title
                entries[name] = entry
            }
            return true
        }
        guard let defaultJSON = SettingScriptValue.json(key.defaultValue) else { return false }
        entries[name] = Entry(
            name: name,
            isSecure: key.isSecure,
            title: titles.last ?? pendingTitles.removeValue(forKey: name),
            read: { SettingScriptValue.script(UserSettings.shared.get(key)) ?? "" },
            write: { input in
                let value = try SettingScriptValue.decode(input, as: Value.self, like: defaultJSON, name: name)
                UserSettings.shared.set(value, for: key)
            },
            defaultValue: SettingScriptValue.scriptObject(defaultJSON),
            choices: SettingScriptValue.choices(of: Value.self))
        order.append(name)
        return true
    }

    // MARK: - Reading

    /// Builds the panels once (again after a panel is added). Also run by the
    /// settings feature before its window shows, so no panel's view loads
    /// unheard.
    func loadIfNeeded() {
        guard needsLoad, let loader else { return }
        needsLoad = false
        loader()
    }

    /// The settings scripts may read and set, in the order first built.
    public func scriptableEntries() -> [Entry] {
        loadIfNeeded()
        return order.compactMap { entries[$0] }.filter { !$0.isRefused }
    }

    /// Any setting by name, refused ones included, or one the policy refuses
    /// though no panel was built for it (so a script naming it is refused by
    /// name rather than told it does not exist).
    public func entry(named name: String) -> Entry? {
        loadIfNeeded()
        return entries[name]
    }
}

/// Converts a setting's value to and from what a script sees: through JSON,
/// so every `Codable` setting reads as the boolean, number, text or list its
/// encoding is, and an enum as its raw value.
public enum SettingScriptValue {

    /// The value as a JSON object (`NSNumber`, `String`, `NSNull`, array or
    /// dictionary), or nil when it does not encode.
    public static func json<V: Encodable>(_ value: V) -> Any? {
        guard let data = try? JSONEncoder().encode([value]),
              let array = try? JSONSerialization.jsonObject(with: data) as? [Any] else { return nil }
        return array.first
    }

    /// A boolean, number, text, nothing, or a list of those.
    public static func isPlain(_ json: Any) -> Bool {
        switch json {
        case is NSNull, is NSNumber, is String: return true
        case let array as [Any]: return array.allSatisfy { !($0 is [Any]) && isPlain($0) }
        default: return false
        }
    }

    /// The JSON object as a script value: nothing becomes empty text, a
    /// plain list a list, and a record, or a list holding a record or a list,
    /// its whole JSON text, which is what setting it takes back.
    public static func scriptObject(_ json: Any) -> Any {
        switch json {
        case is NSNull: return ""
        case let number as NSNumber: return number
        case let text as String: return text
        case let array as [Any] where isPlain(array): return array.map(scriptObject)
        default:
            let data = try? JSONSerialization.data(withJSONObject: json, options: [.sortedKeys])
            return data.flatMap { String(data: $0, encoding: .utf8) } ?? ""
        }
    }

    /// A script value as the Apple Event descriptor a property typed `any`
    /// must answer: Cocoa Scripting has no class to convert an `any` value
    /// through, and throws on a bare string or number. A boolean stays a
    /// boolean, a whole number that fits an integer, other numbers reals.
    public static func descriptor(_ value: Any) -> NSAppleEventDescriptor {
        switch value {
        case let number as NSNumber:
            if CFGetTypeID(number) == CFBooleanGetTypeID() {
                return NSAppleEventDescriptor(boolean: number.boolValue)
            }
            let double = number.doubleValue
            if double == double.rounded(), abs(double) <= Double(Int32.max) {
                return NSAppleEventDescriptor(int32: Int32(double))
            }
            return NSAppleEventDescriptor(double: double)
        case let text as String:
            return NSAppleEventDescriptor(string: text)
        case let array as [Any]:
            let list = NSAppleEventDescriptor.list()
            for (index, item) in array.enumerated() {
                list.insert(descriptor(item), at: index + 1)
            }
            return list
        default:
            return NSAppleEventDescriptor(string: "")
        }
    }

    public static func script<V: Encodable>(_ value: V) -> Any? {
        json(value).map(scriptObject)
    }

    /// Every value an enum setting can take, as a script sees it; empty for
    /// a setting whose type is not `CaseIterable`.
    public static func choices<V>(of type: V.Type) -> [Any] {
        guard let cases = (type as? any CaseIterable.Type)?.allCasesAsArray else { return [] }
        return cases.compactMap { ($0 as? any Encodable).flatMap { script($0) } }
    }

    /// A script's value as `V`. Tried as given, then (for text where the
    /// setting is not text) as the JSON the text spells, and for a boolean
    /// setting a number as zero or not. Fails naming the setting and, for an
    /// enum, the values it takes.
    public static func decode<V: Decodable>(
        _ input: Any, as type: V.Type, like defaultJSON: Any, name: String
    ) throws -> V {
        let value = ScriptDescriptorValue.decode(input) ?? NSNull()
        var candidates: [Any] = [value]
        let settingIsText = defaultJSON is String
        let settingIsBool = (defaultJSON as? NSNumber).map(isBoolean) ?? false
        if let text = value as? String, !settingIsText,
           let parsed = try? JSONSerialization.jsonObject(with: Data(text.utf8), options: [.fragmentsAllowed]) {
            candidates.append(parsed)
        }
        if settingIsBool, let number = value as? NSNumber, !isBoolean(number) {
            candidates.append(number.doubleValue != 0)
        }
        if let number = value as? Double, number.rounded() == number, abs(number) < 1e15 {
            candidates.append(Int(number))
        }
        for candidate in candidates {
            guard JSONSerialization.isValidJSONObject([candidate]),
                  let data = try? JSONSerialization.data(withJSONObject: [candidate]),
                  let decoded = try? JSONDecoder().decode([V].self, from: data).first else { continue }
            return decoded
        }
        let allowed = choices(of: V.self).compactMap { "\($0)" }
        let reason = allowed.isEmpty
            ? "That value is not a \(kind(of: defaultJSON))."
            : "It takes one of: \(allowed.joined(separator: ", "))."
        throw ScriptingError.failed(class: "setting", operation: "set the value of “\(name)”", reason: reason)
    }

    static func isBoolean(_ number: NSNumber) -> Bool {
        CFGetTypeID(number) == CFBooleanGetTypeID()
    }

    static func kind(of json: Any) -> String {
        switch json {
        case let number as NSNumber: return isBoolean(number) ? "boolean" : "number"
        case is String: return "text"
        case let array as [Any]: return isPlain(array) ? "list" : "JSON text of a list"
        case is [String: Any]: return "JSON text of a record"
        default: return "value of this setting's kind"
        }
    }
}

private extension CaseIterable {
    static var allCasesAsArray: [Any] { allCases.map { $0 as Any } }
}

/// An application property over an option setting, read and set as the
/// option's raw value (`set appearance mode to "dark"`).
@MainActor
public enum ScriptableOptionSetting {

    public static func value<Option: RawRepresentable<String>>(of setting: UserSetting<Option>) -> String {
        setting.currentValue.rawValue
    }

    /// Sets the option a script named, or reports to the running command why
    /// not (naming the term and the values it takes); returns whether it was set.
    @discardableResult
    public static func assign<Option: RawRepresentable<String> & CaseIterable>(
        _ value: Any?, to setting: UserSetting<Option>, term: String
    ) -> Bool {
        guard let text = ScriptDescriptorValue.decode(value) as? String,
              let option = Option(rawValue: text.trimmingCharacters(in: .whitespaces)) else {
            let allowed = Option.allCases.map(\.rawValue).joined(separator: ", ")
            ScriptingError.failed(class: "application", operation: "set the \(term)",
                                  reason: "It takes one of: \(allowed).")
                .report(to: NSScriptCommand.current())
            return false
        }
        setting.value = option
        return true
    }
}

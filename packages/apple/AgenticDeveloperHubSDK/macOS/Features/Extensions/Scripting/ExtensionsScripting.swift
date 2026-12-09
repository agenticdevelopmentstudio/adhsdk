import AppKit
import AgenticDeveloperHubSDKCore

/// One installed VS Code extension for Cocoa Scripting: `VSC extension
/// "ms-python.python"`. Its id is the folded `publisher.name`; `enabled` is
/// the Extensions settings panel's switch, and `delete` is its Uninstall
/// button without the confirmation alert.
@MainActor
@objc(ScriptableVSCExtension)
public final class ScriptableVSCExtension: NSObject {

    static let className = "VSC extension"

    let identifier: String
    private let registry: ExtensionRegistry

    init(identifier: String, registry: ExtensionRegistry) {
        self.identifier = identifier
        self.registry = registry
        super.init()
    }

    private var manifest: ExtensionManifest? {
        registry.extensions.first { $0.identifier == identifier }?.manifest
    }

    @objc var uniqueID: String { identifier }
    @objc var name: String { manifest?.name ?? identifier }
    @objc var displayName: String { manifest?.displayName ?? manifest?.name ?? identifier }
    @objc var publisher: String { manifest?.publisher ?? "" }
    @objc var version: String { manifest?.version ?? "" }
    @objc var enabled: Bool { registry.isEnabled(identifier) }

    func setEnabled(_ isOn: Bool) { registry.setEnabled(isOn, for: identifier) }

    public override nonisolated var objectSpecifier: NSScriptObjectSpecifier? {
        applicationElementSpecifier(key: ExtensionsCoordinator.ScriptingKey.extensions) { self.uniqueID }
    }
}

extension ExtensionsCoordinator {

    public enum ScriptingKey {
        public static let extensions = "scriptingVSCExtensions"
    }

    /// The `VSC extension` elements, for `registerScripting(with:)`.
    func registerExtensionScripting(with router: ScriptingRouter) {
        let registry = self.registry
        router.register(ScriptableElementCollection(
            key: ScriptingKey.extensions,
            className: ScriptableVSCExtension.className,
            elements: {
                registry.extensions.map { ScriptableVSCExtension(identifier: $0.identifier, registry: registry) }
            },
            lookup: { id in
                let folded = id.lowercased()
                guard registry.extensions.contains(where: { $0.identifier == folded }) else { return nil }
                return ScriptableVSCExtension(identifier: folded, registry: registry)
            },
            delete: { element in
                guard let ext = element as? ScriptableVSCExtension else { return }
                do { try registry.uninstall(ext.identifier) } catch {
                    throw ScriptingError.failed(class: ScriptableVSCExtension.className,
                                                operation: "uninstall “\(ext.displayName)”",
                                                reason: error.localizedDescription)
                }
            },
            properties: [
                .readOnly("uniqueID"), .readOnly("name"), .readOnly("displayName"),
                .readOnly("publisher"), .readOnly("version"),
                .readWrite("enabled", as: Bool.self, apply: { element, value in
                    guard let isOn = ScriptDescriptorValue.decode(value) as? Bool else {
                        throw ScriptingError.wrongType(class: ScriptableVSCExtension.className, key: "enabled")
                    }
                    (element as? ScriptableVSCExtension)?.setEnabled(isOn)
                })
            ]))
    }
}

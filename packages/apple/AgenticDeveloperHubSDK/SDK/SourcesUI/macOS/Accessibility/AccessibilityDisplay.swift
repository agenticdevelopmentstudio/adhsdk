import AppKit
import CoreImage

/// The system's accessibility display settings that the apps respond to.
///
/// Each one is a public `NSWorkspace` property (System Settings >
/// Accessibility > Display): `accessibilityDisplayShouldReduceMotion`,
/// `…ReduceTransparency`, `…IncreaseContrast`, `…DifferentiateWithoutColor`
/// and `…InvertColors`.
public struct AccessibilityDisplayOptions: Equatable, Sendable {
    public var reduceMotion: Bool
    public var reduceTransparency: Bool
    public var increaseContrast: Bool
    public var differentiateWithoutColor: Bool
    public var invertColors: Bool

    public init(
        reduceMotion: Bool = false,
        reduceTransparency: Bool = false,
        increaseContrast: Bool = false,
        differentiateWithoutColor: Bool = false,
        invertColors: Bool = false
    ) {
        self.reduceMotion = reduceMotion
        self.reduceTransparency = reduceTransparency
        self.increaseContrast = increaseContrast
        self.differentiateWithoutColor = differentiateWithoutColor
        self.invertColors = invertColors
    }

    /// Every setting off.
    public static let standard = AccessibilityDisplayOptions()
}

/// Where the apps read the accessibility display settings, and the one place
/// they hear that one changed.
///
/// The answer is the system's, through `NSWorkspace`, unless something stands
/// in front of it:
///
/// - `override`, which a unit test sets to drive a view's response without
///   touching the machine's settings;
/// - a launch argument (`-ADHAccessibilityReduceMotion YES`, and the same for
///   `ReduceTransparency`, `IncreaseContrast`, `DifferentiateWithoutColor` and
///   `InvertColors`), read from the argument domain only, so a driven check
///   can photograph an app with a setting on without changing the owner's
///   System Settings. An argument turns a setting on; it never turns the
///   system's off.
///
/// Every response observes `didChangeNotification`, which is posted when the
/// system's settings change (`startObservingSystem()`, once per process) and
/// when `override` is set.
@MainActor
public enum AccessibilityDisplay {

    public static let didChangeNotification =
        Notification.Name("AgenticDeveloperHubSDKUI.AccessibilityDisplay.didChange")

    /// A test's answer in place of the system's; `nil` asks the system.
    public static var override: AccessibilityDisplayOptions? {
        didSet {
            guard override != oldValue else { return }
            NotificationCenter.default.post(name: didChangeNotification, object: nil)
        }
    }

    /// The settings in effect now.
    public static var current: AccessibilityDisplayOptions {
        if let override { return override }
        return system().merging(arguments: argumentDomain())
    }

    /// The system's settings, as `NSWorkspace` reports them.
    public static func system(_ workspace: NSWorkspace = .shared) -> AccessibilityDisplayOptions {
        AccessibilityDisplayOptions(
            reduceMotion: workspace.accessibilityDisplayShouldReduceMotion,
            reduceTransparency: workspace.accessibilityDisplayShouldReduceTransparency,
            increaseContrast: workspace.accessibilityDisplayShouldIncreaseContrast,
            differentiateWithoutColor: workspace.accessibilityDisplayShouldDifferentiateWithoutColor,
            invertColors: workspace.accessibilityDisplayShouldInvertColors)
    }

    /// The launch arguments' keys, by setting.
    public enum ArgumentKey {
        public static let reduceMotion = "ADHAccessibilityReduceMotion"
        public static let reduceTransparency = "ADHAccessibilityReduceTransparency"
        public static let increaseContrast = "ADHAccessibilityIncreaseContrast"
        public static let differentiateWithoutColor = "ADHAccessibilityDifferentiateWithoutColor"
        public static let invertColors = "ADHAccessibilityInvertColors"
    }

    private static func argumentDomain() -> [String: Any] {
        UserDefaults.standard.volatileDomain(forName: UserDefaults.argumentDomain)
    }

    private static var observer: NSObjectProtocol?

    /// Forwards the system's change notification as `didChangeNotification`.
    /// Later calls do nothing.
    public static func startObservingSystem() {
        guard observer == nil else { return }
        observer = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.accessibilityDisplayOptionsDidChangeNotification,
            object: nil, queue: .main
        ) { _ in
            MainActor.assumeIsolated {
                NotificationCenter.default.post(name: didChangeNotification, object: nil)
            }
        }
    }

    /// Calls `apply` with the settings now, then again each time they change,
    /// for as long as the returned token is kept.
    public static func observe(
        _ apply: @escaping @MainActor (AccessibilityDisplayOptions) -> Void
    ) -> AccessibilityDisplayObservation {
        startObservingSystem()
        apply(current)
        let token = NotificationCenter.default.addObserver(
            forName: didChangeNotification, object: nil, queue: nil
        ) { _ in
            MainActor.assumeIsolated { apply(current) }
        }
        return AccessibilityDisplayObservation(token: token)
    }
}

/// Keeps an `AccessibilityDisplay.observe` closure alive; dropping it stops
/// the calls.
@MainActor
public final class AccessibilityDisplayObservation {
    private var token: NSObjectProtocol?

    init(token: NSObjectProtocol) {
        self.token = token
    }

    public func cancel() {
        if let token { NotificationCenter.default.removeObserver(token) }
        token = nil
    }

    isolated deinit {
        cancel()
    }
}

extension AccessibilityDisplayOptions {
    /// These settings with every one a launch argument turns on also on.
    func merging(arguments: [String: Any]) -> AccessibilityDisplayOptions {
        func on(_ key: String) -> Bool {
            switch arguments[key] {
            case let flag as Bool: return flag
            case let text as String: return ["yes", "true", "1"].contains(text.lowercased())
            case let number as NSNumber: return number.boolValue
            default: return false
            }
        }
        typealias Key = AccessibilityDisplay.ArgumentKey
        var result = self
        result.reduceMotion = reduceMotion || on(Key.reduceMotion)
        result.reduceTransparency = reduceTransparency || on(Key.reduceTransparency)
        result.increaseContrast = increaseContrast || on(Key.increaseContrast)
        result.differentiateWithoutColor = differentiateWithoutColor || on(Key.differentiateWithoutColor)
        result.invertColors = invertColors || on(Key.invertColors)
        return result
    }
}

/// What the apps do under Reduce Motion: the change happens, at once.
@MainActor
public enum ReducedMotion {
    /// Whether motion is reduced now.
    public static var isOn: Bool { AccessibilityDisplay.current.reduceMotion }

    /// Runs `changes` in an animation group of `duration`, or of no duration
    /// under Reduce Motion, so every `animator()` change lands at once.
    /// `completion` runs either way, as AppKit's completion handler does (on
    /// the main thread).
    public static func animate(
        duration: TimeInterval,
        timingFunction: CAMediaTimingFunction? = nil,
        allowsImplicitAnimation: Bool = false,
        _ changes: (NSAnimationContext) -> Void,
        completion: (@Sendable () -> Void)? = nil
    ) {
        let reduced = isOn
        NSAnimationContext.runAnimationGroup({ context in
            context.duration = reduced ? 0 : duration
            if let timingFunction { context.timingFunction = timingFunction }
            context.allowsImplicitAnimation = reduced ? false : allowsImplicitAnimation
            changes(context)
        }, completionHandler: completion)
    }
}

extension NSSplitViewItem {
    /// Collapses or expands the pane, sliding unless motion is reduced.
    @MainActor
    public func setCollapsedRespectingReduceMotion(_ collapsed: Bool) {
        if ReducedMotion.isOn {
            isCollapsed = collapsed
        } else {
            animator().isCollapsed = collapsed
        }
    }
}

/// What the apps do under Reduce Transparency: a surface the reader made
/// translucent is drawn opaque.
@MainActor
public enum ReducedTransparency {
    /// Whether transparency is reduced now.
    public static var isOn: Bool { AccessibilityDisplay.current.reduceTransparency }

    /// `requested`, or fully opaque under Reduce Transparency.
    public static func opacity(_ requested: Double) -> Double {
        isOn ? 1 : requested
    }
}

// MARK: - Invert Colors

/// Keeps a photograph the right way round under Invert Colors.
///
/// macOS has no `accessibilityIgnoresInvertColors`; the system inverts the
/// whole screen. A view holding a picture of something real (an avatar, a
/// user's image) inverts it back with a `CIColorInvert` layer filter while
/// the setting is on, so the two inversions cancel. Interface glyphs are left
/// alone: they are meant to invert with the rest.
@MainActor
public enum InvertColorsExemption {
    /// The filter a view carries while Invert Colors is on: one
    /// `CIColorInvert`, or nothing.
    public static func filters(for options: AccessibilityDisplayOptions) -> [Any] {
        guard options.invertColors, let invert = CIFilter(name: "CIColorInvert") else { return [] }
        return [invert]
    }

    private static var observations: [ObjectIdentifier: AccessibilityDisplayObservation] = [:]

    /// Makes `view` counter-invert its content while Invert Colors is on,
    /// following the setting as it changes, until the view goes away.
    public static func exempt(_ view: NSView) {
        view.wantsLayer = true
        view.layerUsesCoreImageFilters = true
        let key = ObjectIdentifier(view)
        observations[key] = AccessibilityDisplay.observe { [weak view] options in
            guard let view else {
                InvertColorsExemption.observations[key] = nil
                return
            }
            view.layer?.filters = filters(for: options)
        }
    }
}

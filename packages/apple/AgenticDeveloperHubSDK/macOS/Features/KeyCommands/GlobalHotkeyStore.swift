import AgenticDeveloperHubSDKDatabase
import Foundation
@preconcurrency import KeyboardShortcuts

/// Where `KeyCommandRegistry` hands a global command's chord, and how it takes
/// one back.
///
/// `KeyboardShortcuts` keeps every chord it registers in
/// `UserDefaults.standard` and offers no other store, so the registry never
/// calls it directly: production goes through ``KeyboardShortcutsHotkeyStore``,
/// and a copy run under a test home through ``InertHotkeyStore``, which writes
/// nothing and registers nothing, so a scripted copy can never change the
/// owner's saved shortcuts or take a system-wide chord from the owner's own
/// copy (`dependency-injection`).
@MainActor
public protocol GlobalHotkeyStore: AnyObject {
    /// Register `shortcut` for `name` (persisting it where the store keeps
    /// chords), or with `nil` remove the chord the user switched off.
    func setShortcut(_ shortcut: KeyboardShortcuts.Shortcut?, for name: KeyboardShortcuts.Name)

    /// The chord `name` holds now, if any.
    func shortcut(for name: KeyboardShortcuts.Name) -> KeyboardShortcuts.Shortcut?

    /// Stop the system-wide hotkey for `name` firing, keeping what is saved
    /// for it: a section withdrawn at quit must never erase a user's chord.
    func release(_ name: KeyboardShortcuts.Name)

    /// Run `action` when `name`'s chord is pressed.
    func onKeyDown(for name: KeyboardShortcuts.Name, action: @escaping () -> Void)
}

/// The store a fresh registry uses: inert under a test home, otherwise
/// `KeyboardShortcuts`.
@MainActor
public enum GlobalHotkeyStores {
    public static func standard(
        environment: [String: String] = ProcessInfo.processInfo.environment
    ) -> GlobalHotkeyStore {
        AppStorageLocation.isTestHome(environment: environment)
            ? InertHotkeyStore()
            : KeyboardShortcutsHotkeyStore()
    }
}

/// `KeyboardShortcuts` itself: chords saved in `UserDefaults.standard`.
@MainActor
public final class KeyboardShortcutsHotkeyStore: GlobalHotkeyStore {
    public init() {}

    public func setShortcut(_ shortcut: KeyboardShortcuts.Shortcut?, for name: KeyboardShortcuts.Name) {
        // Setting what is already saved would rewrite the same value; register
        // it instead, so a launch that changes nothing writes nothing.
        if let shortcut, KeyboardShortcuts.getShortcut(for: name) == shortcut {
            if !KeyboardShortcuts.isEnabled(for: name) {
                KeyboardShortcuts.enable([name])
            }
            return
        }
        KeyboardShortcuts.setShortcut(shortcut, for: name)
    }

    public func shortcut(for name: KeyboardShortcuts.Name) -> KeyboardShortcuts.Shortcut? {
        KeyboardShortcuts.getShortcut(for: name)
    }

    /// `disable` unregisters the hotkey and leaves the saved chord alone,
    /// where `setShortcut(nil, …)` would delete it.
    public func release(_ name: KeyboardShortcuts.Name) {
        KeyboardShortcuts.disable([name])
    }

    public func onKeyDown(for name: KeyboardShortcuts.Name, action: @escaping () -> Void) {
        KeyboardShortcuts.onKeyDown(for: name, action: action)
    }
}

/// A store that keeps chords in memory and registers no hotkey: a test home's,
/// and a unit test's.
@MainActor
public final class InertHotkeyStore: GlobalHotkeyStore {
    public private(set) var shortcuts: [String: KeyboardShortcuts.Shortcut] = [:]
    public private(set) var released: [String] = []
    private var handlers: [String: [() -> Void]] = [:]

    public init() {}

    public func setShortcut(_ shortcut: KeyboardShortcuts.Shortcut?, for name: KeyboardShortcuts.Name) {
        shortcuts[name.rawValue] = shortcut
    }

    public func shortcut(for name: KeyboardShortcuts.Name) -> KeyboardShortcuts.Shortcut? {
        shortcuts[name.rawValue]
    }

    public func release(_ name: KeyboardShortcuts.Name) {
        released.append(name.rawValue)
    }

    public func onKeyDown(for name: KeyboardShortcuts.Name, action: @escaping () -> Void) {
        handlers[name.rawValue, default: []].append(action)
    }

    /// Fire `name`'s handlers, as a key press would (for tests).
    public func press(_ name: KeyboardShortcuts.Name) {
        handlers[name.rawValue]?.forEach { $0() }
    }
}

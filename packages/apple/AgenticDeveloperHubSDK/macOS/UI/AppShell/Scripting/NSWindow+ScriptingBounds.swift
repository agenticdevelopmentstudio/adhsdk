import AppKit

/// A window's `bounds` for scripts, read and write, behind the Standard
/// Suite's `bounds` property (`StandardSuite.sdef-fragment`).
///
/// AppKit reads `boundsAsQDRect` for scripts but declares no setter for it in
/// any public header, so the Standard Suite's `bounds` was read-only in every
/// app and no script could move or resize a window. This key is ours and does
/// both, with public API only (`NSWindow.setFrame(_:display:)`, which neither
/// activates the application nor orders the window in).
///
/// The value is AppleScript's rectangle: QuickDraw global coordinates, the
/// origin at the top left of the primary screen and y growing downward, as
/// `{left, top, right, bottom}`. Cocoa Scripting hands a `rectangle` over as
/// the descriptor's bytes, four `Int16`s in the order top, left, bottom,
/// right; a list of four numbers is accepted too.
@MainActor
extension NSWindow {

    /// The window's frame as QuickDraw rectangle bytes (top, left, bottom,
    /// right). Typed `Any` because Cocoa Scripting hands the setter rectangle
    /// bytes or, from some callers, a list of four numbers, and a bridged
    /// `Data` setter would trap on the list. Anything else is ignored.
    @objc public var scriptingBounds: Any {
        get {
            let rect = Self.scriptingRect(fromFrame: frame, primaryHeight: Self.primaryScreenHeight)
            return Self.quickDrawData(rect)
        }
        set {
            let rect: ScriptingRect?
            switch newValue {
            case let data as Data: rect = Self.scriptingRect(fromData: data)
            case let list as [NSNumber]: rect = Self.scriptingRect(fromList: list)
            default: rect = nil
            }
            guard let rect else { return }
            setFrame(Self.frame(fromScriptingRect: rect, primaryHeight: Self.primaryScreenHeight), display: true)
        }
    }

    /// The height of the screen whose top left is QuickDraw's origin.
    static var primaryScreenHeight: CGFloat {
        NSScreen.screens.first?.frame.height ?? 0
    }
}

/// A rectangle in QuickDraw global coordinates.
public struct ScriptingRect: Equatable, Sendable {
    public var left: Int
    public var top: Int
    public var right: Int
    public var bottom: Int

    public init(left: Int, top: Int, right: Int, bottom: Int) {
        self.left = left
        self.top = top
        self.right = right
        self.bottom = bottom
    }
}

extension NSWindow {

    /// A Cocoa frame (bottom-left origin) as a QuickDraw rectangle.
    nonisolated static func scriptingRect(fromFrame frame: NSRect, primaryHeight: CGFloat) -> ScriptingRect {
        let top = primaryHeight - frame.maxY
        return ScriptingRect(
            left: Int(frame.minX.rounded()),
            top: Int(top.rounded()),
            right: Int(frame.maxX.rounded()),
            bottom: Int((top + frame.height).rounded()))
    }

    /// A QuickDraw rectangle as a Cocoa frame.
    nonisolated static func frame(fromScriptingRect rect: ScriptingRect, primaryHeight: CGFloat) -> NSRect {
        let width = CGFloat(max(rect.right - rect.left, 0))
        let height = CGFloat(max(rect.bottom - rect.top, 0))
        return NSRect(x: CGFloat(rect.left), y: primaryHeight - CGFloat(rect.bottom), width: width, height: height)
    }

    /// Rectangle bytes, four `Int16`s: top, left, bottom, right.
    nonisolated static func quickDrawData(_ rect: ScriptingRect) -> Data {
        func clamp(_ value: Int) -> Int16 { Int16(clamping: value) }
        var shorts = [clamp(rect.top), clamp(rect.left), clamp(rect.bottom), clamp(rect.right)]
        return Data(bytes: &shorts, count: MemoryLayout<Int16>.size * 4)
    }

    /// Rectangle bytes read back, or `nil` when they are not eight bytes.
    nonisolated static func scriptingRect(fromData data: Data) -> ScriptingRect? {
        guard data.count == MemoryLayout<Int16>.size * 4 else { return nil }
        let shorts = data.withUnsafeBytes { Array($0.bindMemory(to: Int16.self)) }
        return ScriptingRect(left: Int(shorts[1]), top: Int(shorts[0]), right: Int(shorts[3]), bottom: Int(shorts[2]))
    }

    /// `{left, top, right, bottom}`, or `nil` unless exactly four numbers.
    nonisolated static func scriptingRect(fromList list: [NSNumber]) -> ScriptingRect? {
        guard list.count == 4 else { return nil }
        return ScriptingRect(
            left: list[0].intValue, top: list[1].intValue, right: list[2].intValue, bottom: list[3].intValue)
    }
}

import Testing
import AppKit
import Foundation
@testable import AgenticDeveloperHubSDKMacOS

/// A feature with one read-write application key, `answer`.
@MainActor
private final class AnswerFeature: AppFeature {
    var stored: Any? = 41
    var writes: [Any?] = []

    override init() {
        super.init()
        unregister()
        scriptingKeys = ["answer"]
    }

    override func value(forScriptingKey key: String) -> Any? { key == "answer" ? stored : nil }

    override func setValue(_ value: Any?, forScriptingKey key: String) {
        writes.append(value)
        stored = value
    }
}

/// A delegate with its errors captured instead of sent to a script command.
@MainActor
private func makeDelegate(registering features: [AppFeature] = []) -> (ScriptingAppDelegate, ErrorLog) {
    let delegate = ScriptingAppDelegate()
    let log = ErrorLog()
    delegate.reportScriptingError = { log.errors.append($0) }
    for feature in features { delegate.scriptingRouter.register(feature) }
    return (delegate, log)
}

@MainActor
private final class ErrorLog {
    var errors: [ScriptingError] = []
}

/// Cases 1.3.1–1.3.6 and 1.3.13–1.3.16: the application-level routing every
/// app delegate inherits from the toolkit.
@Suite("ScriptingAppDelegate")
@MainActor
struct ScriptingAppDelegateTests {

    // 1.3.1, 1.3.2
    @Test("1.3.2: value(forUndefinedKey:) is answered by the feature that registers the key")
    func routesValueForUndefinedKey() {
        let feature = AnswerFeature()
        let (delegate, log) = makeDelegate(registering: [feature])

        #expect(delegate.value(forKey: "answer") as? Int == 41)
        #expect(log.errors.isEmpty)
    }

    // 1.3.3
    @Test("1.3.3: setValue(_:forUndefinedKey:) is written through the feature that registers the key")
    func routesSetValue() {
        let feature = AnswerFeature()
        let (delegate, log) = makeDelegate(registering: [feature])

        delegate.setValue(99, forKey: "answer")

        #expect(feature.writes.count == 1)
        #expect(feature.stored as? Int == 99)
        #expect(log.errors.isEmpty)
    }

    // 1.3.4
    @Test("1.3.4: forwardingTarget(for:) hands the router a selector it answers")
    func forwardsSelectorsTheRouterAnswers() {
        let (delegate, _) = makeDelegate()
        let selector = #selector(ScriptingRouter.value(forScriptingKey:))

        #expect(!ScriptingAppDelegate.instancesRespond(to: selector))
        #expect(delegate.forwardingTarget(for: selector) as AnyObject? === delegate.scriptingRouter)
    }

    // 1.3.5, 1.3.16
    @Test("1.3.5/1.3.16: delegateHandlesKey is false for an unregistered key, true for a registered one")
    func delegateHandlesKey() {
        let store = RegistryTestStore()
        let feature = RegistryTestFeature(store: store, key: "widgets", className: "widget")
        let (delegate, _) = makeDelegate(registering: [AnswerFeature(), feature])
        let app = NSApplication.shared

        #expect(delegate.application(app, delegateHandlesKey: "answer"))
        #expect(delegate.application(app, delegateHandlesKey: "widgets"))
        #expect(delegate.application(app, delegateHandlesKey: "appCommands"))
        #expect(!delegate.application(app, delegateHandlesKey: "nobodyRegistersThis"))
    }

    // 1.6.x: count windows / every window
    @Test("the application's windows are the ones on screen; a closed or never-shown window is not counted")
    func windowsLeaveOutClosedWindows() {
        let (delegate, _) = makeDelegate()
        #expect(delegate.application(NSApplication.shared, delegateHandlesKey: "orderedWindows"))

        let shown = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 10, height: 10),
                             styleMask: [.titled], backing: .buffered, defer: true)
        let closed = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 10, height: 10),
                              styleMask: [.titled], backing: .buffered, defer: true)
        closed.isReleasedWhenClosed = false
        shown.isReleasedWhenClosed = false
        shown.orderBack(nil)
        defer { shown.close() }

        let windows = ScriptingAppDelegate.scriptableWindows([shown, closed])
        #expect(windows.map(ObjectIdentifier.init) == [ObjectIdentifier(shown)])
    }

    @Test("while the app is hidden its windows are still counted")
    func windowsOfAHiddenAppAreCounted() {
        let first = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 10, height: 10),
                             styleMask: [.titled], backing: .buffered, defer: true)
        let second = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 10, height: 10),
                              styleMask: [.titled], backing: .buffered, defer: true)
        // Neither is visible, as AppKit reports every window of a hidden app.
        let windows = ScriptingAppDelegate.scriptableWindows([first, second], appIsHidden: true)
        #expect(windows.map(ObjectIdentifier.init) == [ObjectIdentifier(first), ObjectIdentifier(second)])
        #expect(ScriptingAppDelegate.scriptableWindows([first, second], appIsHidden: false).isEmpty)
    }

    // 1.3.6
    @Test("1.3.6: the delegate is the toolkit's ScriptingHost and answers its router")
    func isScriptingHost() {
        let (delegate, _) = makeDelegate()
        let host: ScriptingHost = delegate

        #expect(host.scriptingRouter === delegate.scriptingRouter)
    }

    // 1.5.6 / 1.5.8 / 1.5.9: the Standard Suite commands find the router the
    // way they do in a running app, through `NSApp.scriptingHost` as an
    // existential, not through the concrete delegate type.
    @Test("the commands' lookup through an existential host answers the delegate's router")
    func existentialHostAnswersTheRouter() {
        let (delegate, _) = makeDelegate()
        let object: AnyObject = delegate
        let host = object as? ScriptingHost

        #expect(host?.scriptingRouter === delegate.scriptingRouter)
        #expect(host?.scriptingRouter.collection(forKey: "appCommands") != nil)
    }

    // 1.3.13
    @Test("1.3.13: an unregistered key reads as an unknown-key error, never a crash")
    func unknownKeyFallsThroughWithoutCrash() {
        let (delegate, log) = makeDelegate()

        #expect(delegate.value(forKey: "nobodyRegistersThis") == nil)
        #expect(log.errors == [.unknownProperty(class: "application", key: "nobodyRegistersThis")])
        #expect(log.errors.first?.scriptErrorNumber == NSUnknownKeyScriptError)
    }

    // 1.3.14
    @Test("1.3.14: a set of an unregistered key is refused, never a crash")
    func unknownSetIsRefused() {
        let feature = AnswerFeature()
        let (delegate, log) = makeDelegate(registering: [feature])

        delegate.setValue(1, forKey: "nobodyRegistersThis")

        #expect(feature.writes.isEmpty)
        #expect(log.errors == [.unknownProperty(class: "application", key: "nobodyRegistersThis")])
    }

    // 1.3.15
    @Test("1.3.15: a selector nobody handles has no forwarding target")
    func unknownSelectorHasNoTarget() {
        let (delegate, _) = makeDelegate()

        #expect(delegate.forwardingTarget(for: NSSelectorFromString("noSuchScriptingSelector:")) == nil)
    }

    @Test("element lookups by id, name and index answer from the registry")
    func elementLookupsRouteToRegistry() {
        let widgets = [RegistryTestWidget(id: "a", name: "Alpha"), RegistryTestWidget(id: "b", name: "Beta")]
        let feature = RegistryTestFeature(store: RegistryTestStore(widgets), key: "widgets", className: "widget")
        let (delegate, log) = makeDelegate(registering: [feature])

        #expect(delegate.value(withUniqueID: "b", inPropertyWithKey: "widgets") as AnyObject? === widgets[1])
        #expect(delegate.value(withUniqueID: "zzz", inPropertyWithKey: "widgets") == nil)
        #expect(delegate.value(withName: "Alpha", inPropertyWithKey: "widgets") as AnyObject? === widgets[0])
        #expect(delegate.value(at: 1, inPropertyWithKey: "widgets") as AnyObject? === widgets[1])
        #expect(delegate.value(at: 5, inPropertyWithKey: "widgets") == nil)
        #expect(log.errors.isEmpty)
    }

    @Test("removeValue(at:) deletes through the registry; a refusal is reported, not raised")
    func removeRoutesToRegistry() {
        let widgets = [RegistryTestWidget(id: "a", name: "Alpha"), RegistryTestWidget(id: "b", name: "Beta")]
        let store = RegistryTestStore(widgets)
        let feature = RegistryTestFeature(store: store, key: "widgets", className: "widget")
        let (delegate, log) = makeDelegate(registering: [feature])

        delegate.removeValue(at: 0, fromPropertyWithKey: "widgets")
        #expect(store.widgets.map(\.uniqueID) == ["b"])

        delegate.removeValue(at: 9, fromPropertyWithKey: "widgets")
        #expect(log.errors == [.noSuchElement(class: "widget", id: "index 10")])
    }

    @Test("inserting an object the collection did not make is refused, not raised")
    func insertOfForeignObjectRefused() {
        let store = RegistryTestStore()
        let feature = RegistryTestFeature(store: store, key: "widgets", className: "widget")
        let (delegate, log) = makeDelegate(registering: [feature])

        delegate.insertValue(RegistryTestWidget(id: "x", name: "X"), inPropertyWithKey: "widgets")

        #expect(store.widgets.isEmpty)
        #expect(log.errors == [.unsupported(class: "widget", operation: "insert (use make)")])
    }
}

import Testing
import AppKit
import Foundation
@testable import AgenticDeveloperHubSDKMacOS

/// Cases 1.5.6–1.5.10 (unit part): `make`, `delete`, `duplicate` and `move`
/// go through the element registry, and what the model does not support is
/// refused with an error naming the class. The command classes resolve the
/// class, key and receivers from the Apple Event and call
/// `StandardScriptOperations`; these tests call it directly, so no event is
/// needed.
@Suite("Standard Suite commands")
@MainActor
struct StandardScriptCommandsTests {

    private func routerWithWidgets(_ widgets: [RegistryTestWidget] = []) -> (ScriptingRouter, RegistryTestStore) {
        let store = RegistryTestStore(widgets)
        let router = ScriptingRouter()
        router.register(store.collection())
        return (router, store)
    }

    // 1.5.6
    @Test("1.5.6: make goes through the registry and answers the new element")
    func makeGoesThroughRegistry() throws {
        let (router, store) = routerWithWidgets()

        let outcome = StandardScriptOperations.make(
            router: router, className: "widget", properties: ["content": "from a script"])

        guard case .handled(let value) = outcome else {
            Issue.record("expected handled, got \(outcome)")
            return
        }
        let made = try #require(value as? RegistryTestWidget)
        #expect(made.content == "from a script")
        #expect(store.widgets.count == 1)
        #expect(store.widgets.first === made)
    }

    // 1.5.6 (a refusal from the registry)
    @Test("1.5.6: make with a read-only property is refused through the command, nothing made")
    func makeRefusalReachesTheCommand() {
        let (router, store) = routerWithWidgets()

        let outcome = StandardScriptOperations.make(
            router: router, className: "widget", properties: ["kind": "fancy"])

        guard case .failed(let error) = outcome else {
            Issue.record("expected failed, got \(outcome)")
            return
        }
        #expect(error == .readOnlyProperty(class: "widget", key: "kind"))
        #expect(store.widgets.isEmpty)
    }

    // 1.5.7 (live: `delete notation id "…"` answered "No notation with id
    // “<NSApplication …>”" because the command read its receivers, which Cocoa
    // sets to the container, rather than its key specifier)
    @Test("1.5.7: delete acts on what the key specifier names, never the container")
    func deleteActsOnTheKeySpecifiersElement() {
        let widget = RegistryTestWidget(id: "a", name: "a")
        let (router, store) = routerWithWidgets([widget])
        let specifier = ResolvedTestSpecifier(resolvingTo: widget)

        let targets = StandardScriptOperations.targets(of: specifier)
        let outcome = StandardScriptOperations.delete(router: router, key: "widgets", receivers: targets)

        guard case .handled = outcome else {
            Issue.record("expected handled, got \(outcome)")
            return
        }
        #expect((targets as? RegistryTestWidget) === widget)
        #expect(store.widgets.isEmpty)
        #expect(StandardScriptOperations.targets(of: nil) == nil)
    }

    // 1.5.7
    @Test("1.5.7: delete goes through the registry, for one element and for a list")
    func deleteGoesThroughRegistry() {
        let widgets = ["a", "b", "c"].map { RegistryTestWidget(id: $0, name: $0) }
        let (router, store) = routerWithWidgets(widgets)

        let one = StandardScriptOperations.delete(router: router, key: "widgets", receivers: widgets[0])
        let list = StandardScriptOperations.delete(
            router: router, key: "widgets", receivers: [widgets[1], widgets[2]])

        guard case .handled = one, case .handled = list else {
            Issue.record("expected both handled, got \(one) and \(list)")
            return
        }
        #expect(store.widgets.isEmpty)
        #expect(store.deleted.count == 3)

        let again = StandardScriptOperations.delete(router: router, key: "widgets", receivers: widgets[0])
        guard case .failed(let error) = again else {
            Issue.record("expected the second delete to fail, got \(again)")
            return
        }
        #expect(error == .noSuchElement(class: "widget", id: "a"))
    }

    // 1.5.8, 1.5.10
    @Test("1.5.8/1.5.10: duplicate on a collection whose model cannot duplicate is refused, naming the class")
    func duplicateUnsupportedRefused() {
        let widget = RegistryTestWidget(id: "a", name: "A")
        let (router, store) = routerWithWidgets([widget])

        let outcome = StandardScriptOperations.duplicate(router: router, key: "widgets", receivers: widget)

        guard case .failed(let error) = outcome else {
            Issue.record("expected failed, got \(outcome)")
            return
        }
        #expect(error == .unsupported(class: "widget", operation: "duplicate"))
        #expect(error.scriptErrorNumber == NSOperationNotSupportedForKeyScriptError)
        #expect(error.message.contains("widget"))
        #expect(store.widgets.count == 1)
    }

    // 1.5.9, 1.5.10
    @Test("1.5.9/1.5.10: move on a collection whose model cannot move is refused, naming the class")
    func moveUnsupportedRefused() {
        let widgets = [RegistryTestWidget(id: "a", name: "A"), RegistryTestWidget(id: "b", name: "B")]
        let (router, store) = routerWithWidgets(widgets)

        let outcome = StandardScriptOperations.move(
            router: router, key: "widgets", receivers: widgets[0], toIndex: 1)

        guard case .failed(let error) = outcome else {
            Issue.record("expected failed, got \(outcome)")
            return
        }
        #expect(error == .unsupported(class: "widget", operation: "move"))
        #expect(error.scriptErrorNumber == NSOperationNotSupportedForKeyScriptError)
        #expect(store.widgets.map(\.uniqueID) == ["a", "b"])
    }

    @Test("duplicate and move go through the registry where the model supports them")
    func duplicateAndMoveWhenSupported() throws {
        var items = [RegistryTestWidget(id: "a", name: "A"), RegistryTestWidget(id: "b", name: "B")]
        let router = ScriptingRouter()
        router.register(ScriptableElementCollection(
            key: "widgets", className: "widget",
            elements: { items },
            duplicate: { element in
                let copy = RegistryTestWidget(id: "copy", name: (element as? RegistryTestWidget)?.name ?? "")
                items.append(copy)
                return copy
            },
            move: { element, index in
                guard let widget = element as? RegistryTestWidget else { return }
                items.removeAll { $0 === widget }
                items.insert(widget, at: min(index, items.count))
            }))

        let duplicated = StandardScriptOperations.duplicate(router: router, key: "widgets", receivers: items[0])
        guard case .handled(let copy) = duplicated else {
            Issue.record("expected handled, got \(duplicated)")
            return
        }
        #expect((copy as? RegistryTestWidget)?.uniqueID == "copy")

        let moved = StandardScriptOperations.move(router: router, key: "widgets", receivers: items[0], toIndex: 3)
        guard case .handled = moved else {
            Issue.record("expected handled, got \(moved)")
            return
        }
        #expect(items.map(\.uniqueID) == ["b", "copy", "a"])
    }

    /// A collection of `ids` whose `move` removes and inserts at the index given.
    private func movableWidgets(_ ids: [String]) -> (ScriptingRouter, () -> [String], [RegistryTestWidget]) {
        let widgets = ids.map { RegistryTestWidget(id: $0, name: $0.uppercased()) }
        var items = widgets
        let router = ScriptingRouter()
        router.register(ScriptableElementCollection(
            key: "widgets", className: "widget",
            elements: { items },
            move: { element, index in
                guard let widget = element as? RegistryTestWidget else { return }
                items.removeAll { $0 === widget }
                items.insert(widget, at: min(index, items.count))
            }))
        return (router, { items.map(\.uniqueID) }, widgets)
    }

    @Test("move to after a later element lands right after it, not one slot further")
    func moveAfterALaterElement() {
        let (router, order, widgets) = movableWidgets(["a", "b", "c", "d"])
        // `move item 1 to after item 3`: insertion index 3.
        _ = StandardScriptOperations.move(router: router, key: "widgets", receivers: widgets[0], toIndex: 3)
        #expect(order() == ["b", "c", "a", "d"])
    }

    @Test("moving several elements keeps their order")
    func moveSeveralKeepsOrder() {
        let (router, order, widgets) = movableWidgets(["a", "b", "c", "d"])
        _ = StandardScriptOperations.move(
            router: router, key: "widgets", receivers: [widgets[2], widgets[3]], toIndex: 0)
        #expect(order() == ["c", "d", "a", "b"])

        let (endRouter, endOrder, endWidgets) = movableWidgets(["a", "b", "c", "d"])
        _ = StandardScriptOperations.move(
            router: endRouter, key: "widgets", receivers: [endWidgets[0], endWidgets[1]], toIndex: 4)
        #expect(endOrder() == ["c", "d", "a", "b"])
    }

    @Test("move to a sibling (`move tab 3 to tab 1`) goes in front of it, on a collection with no moveInto")
    func moveToASibling() {
        let (router, order, widgets) = movableWidgets(["a", "b", "c"])
        let outcome = StandardScriptOperations.move(
            router: router, key: "widgets", receivers: widgets[2], toIndex: nil, into: widgets[0])
        guard case .handled = outcome else {
            Issue.record("expected handled, got \(outcome)")
            return
        }
        #expect(order() == ["c", "a", "b"])
    }

    @Test("move to before/after an element named through another container is a position next to it")
    func moveBesideAnElementNamedElsewhere() {
        let (router, order, widgets) = movableWidgets(["a", "b", "c", "d"])
        // `move tab "d" to before project tab 1 of project window id "…"`.
        let before = StandardScriptOperations.move(
            router: router, key: "widgets", receivers: widgets[3], toIndex: nil,
            into: NSObject(), beside: (widgets[0], false))
        guard case .handled = before else {
            Issue.record("expected handled, got \(before)")
            return
        }
        #expect(order() == ["d", "a", "b", "c"])
        _ = StandardScriptOperations.move(
            router: router, key: "widgets", receivers: widgets[3], toIndex: nil,
            into: NSObject(), beside: (widgets[1], true))
        #expect(order() == ["a", "b", "d", "c"])
    }

    @Test("move to a position in another collection is refused")
    func moveIntoAnotherKeyRefused() {
        let (router, order, widgets) = movableWidgets(["a", "b"])
        let outcome = StandardScriptOperations.move(
            router: router, key: "widgets", receivers: widgets[0], toIndex: 1, toKey: "gadgets")
        guard case .failed(let error) = outcome else {
            Issue.record("expected failed, got \(outcome)")
            return
        }
        #expect(error == .wrongType(class: "widget", key: "to"))
        #expect(order() == ["a", "b"])
    }

    @Test("a class or key no collection claims falls back to Cocoa's own command")
    func unclaimedFallsBack() {
        let (router, _) = routerWithWidgets()

        let outcomes: [StandardScriptOutcome] = [
            StandardScriptOperations.make(router: router, className: "ghost", properties: [:]),
            StandardScriptOperations.delete(router: router, key: "ghosts", receivers: nil),
            StandardScriptOperations.duplicate(router: router, key: nil, receivers: nil),
            StandardScriptOperations.move(router: nil, key: "widgets", receivers: nil, toIndex: 0)
        ]

        for outcome in outcomes {
            guard case .notClaimed = outcome else {
                Issue.record("expected notClaimed, got \(outcome)")
                continue
            }
        }
    }

    @Test("set writes a declared writable property through the registry")
    func setWritableProperty() {
        let widgets = [RegistryTestWidget(id: "a", name: "A")]
        let (router, _) = routerWithWidgets(widgets)

        let outcome = StandardScriptOperations.set(
            router: router, key: "widgets", receivers: widgets[0], property: "content", value: "hello")

        guard case .handled = outcome else {
            Issue.record("expected handled, got \(outcome)")
            return
        }
        #expect(widgets[0].content == "hello")
    }

    @Test("set refuses a read-only property, a wrong type and an unknown key, writing nothing")
    func setRefusals() {
        let widgets = [RegistryTestWidget(id: "a", name: "A")]
        let (router, _) = routerWithWidgets(widgets)
        let cases: [(String, Any, ScriptingError)] = [
            ("kind", "fancy", .readOnlyProperty(class: "widget", key: "kind")),
            ("content", 5, .wrongType(class: "widget", key: "content")),
            // `set … to missing value`: ScriptSetCommand passes NSNull, so
            // the type check refuses it rather than Cocoa writing nil.
            ("content", NSNull(), .wrongType(class: "widget", key: "content")),
            ("colour", "red", .unknownProperty(class: "widget", key: "colour"))
        ]
        for (property, value, expected) in cases {
            let outcome = StandardScriptOperations.set(
                router: router, key: "widgets", receivers: widgets[0], property: property, value: value)
            guard case .failed(let error) = outcome else {
                Issue.record("expected failed for \(property), got \(outcome)")
                continue
            }
            #expect(error == expected)
        }
        #expect(widgets[0].kind == "plain")
        #expect(widgets[0].content == "")
    }

    @Test("missing value is never coerced, so the property's type check sees it")
    func missingValueIsNotCoerced() {
        let coerced = ScriptSetCommand.coerced(NSNull(), toTypeOf: "content", in: nil)
        #expect(coerced is NSNull)
    }

    @Test("set leaves an unregistered key, or an element the collection does not hold, to Cocoa")
    func setUnclaimed() {
        let widgets = [RegistryTestWidget(id: "a", name: "A")]
        let (router, _) = routerWithWidgets(widgets)
        let stranger = RegistryTestWidget(id: "z", name: "Z")
        let outcomes = [
            StandardScriptOperations.set(
                router: router, key: "gadgets", receivers: widgets[0], property: "content", value: "x"),
            StandardScriptOperations.set(
                router: router, key: "widgets", receivers: stranger, property: "kind", value: "x"),
            StandardScriptOperations.set(
                router: nil, key: "widgets", receivers: widgets[0], property: "content", value: "x")
        ]
        for outcome in outcomes {
            guard case .notClaimed = outcome else {
                Issue.record("expected notClaimed, got \(outcome)")
                continue
            }
        }
        #expect(widgets[0].content == "")
    }

    @Test("the command classes are registered under the names the sdef uses")
    func commandClassNames() {
        #expect(NSClassFromString("ScriptMakeCommand") === ScriptMakeCommand.self)
        #expect(NSClassFromString("ScriptDeleteCommand") === ScriptDeleteCommand.self)
        #expect(NSClassFromString("ScriptDuplicateCommand") === ScriptDuplicateCommand.self)
        #expect(NSClassFromString("ScriptMoveCommand") === ScriptMoveCommand.self)
        #expect(NSClassFromString("ScriptSetCommand") === ScriptSetCommand.self)
        #expect(ScriptSetCommand.superclass() === NSSetCommand.self)
        #expect(ScriptMakeCommand.superclass() === NSCreateCommand.self)
        #expect(ScriptMoveCommand.superclass() === NSMoveCommand.self)
    }
}

/// A specifier that resolves to a fixed object, standing in for the one Cocoa
/// builds from `notation id "…"`, so no scripting dictionary is needed.
private final class ResolvedTestSpecifier: NSScriptObjectSpecifier, @unchecked Sendable {
    private var resolved: AnyObject?

    convenience init(resolvingTo object: AnyObject) {
        self.init(containerSpecifier: NSScriptObjectSpecifier(), key: "widgets")
        resolved = object
    }

    override var objectsByEvaluatingSpecifier: Any? { resolved }
}

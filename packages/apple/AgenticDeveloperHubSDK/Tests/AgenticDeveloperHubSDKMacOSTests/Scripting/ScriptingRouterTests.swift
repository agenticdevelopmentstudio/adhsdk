import Testing
import AppKit
import Foundation
import AgenticDeveloperHubSDKCore
import AgenticDeveloperHubSDKDatabase
@testable import AgenticDeveloperHubSDKMacOS

// MARK: - Fixtures shared by the scripting registry tests

/// One element of a test collection: an id, a name, a writable `content` and a
/// read-only `kind`.
@objc(RegistryTestWidget)
final class RegistryTestWidget: NSObject {
    @objc var uniqueID: String
    @objc var name: String
    @objc var content: String = ""
    @objc private(set) var kind: String = "plain"

    init(id: String, name: String) {
        self.uniqueID = id
        self.name = name
    }
}

/// An element with neither `uniqueID` nor `name`, to show lookups miss rather
/// than raise.
@objc(RegistryTestBareElement)
final class RegistryTestBareElement: NSObject {}

/// A model behind a collection, recording what the registry asked of it.
@MainActor
final class RegistryTestStore {
    var widgets: [RegistryTestWidget]
    var madeWith: [[String: Any]] = []
    var deleted: [RegistryTestWidget] = []

    init(_ widgets: [RegistryTestWidget] = []) { self.widgets = widgets }

    /// The `widgets` collection (class `widget`): make and delete supported,
    /// duplicate and move not, `content` writable, `kind` read-only.
    ///
    /// The closures hold the store strongly: tests register
    /// `RegistryTestStore().collection()` with no other reference to the
    /// store, and an `unowned` capture crashed on the first lookup once that
    /// temporary was freed. The store never holds its collection, so there is
    /// no cycle.
    func collection(key: String = "widgets", className: String = "widget") -> ScriptableElementCollection {
        ScriptableElementCollection(
            key: key,
            className: className,
            elements: { self.widgets },
            make: { properties in
                self.madeWith.append(properties)
                let widget = RegistryTestWidget(id: "new-\(self.widgets.count)", name: "New")
                if let content = properties["content"] as? String { widget.content = content }
                self.widgets.append(widget)
                return widget
            },
            delete: { element in
                guard let widget = element as? RegistryTestWidget else { return }
                self.deleted.append(widget)
                self.widgets.removeAll { $0 === widget }
            },
            properties: [.readOnly("kind"), .readWrite("content", as: String.self), .readOnly("name")])
    }
}

/// A feature that registers one collection, the way a real feature does.
@MainActor
final class RegistryTestFeature: AppFeature {
    let store: RegistryTestStore
    let key: String
    let className: String

    init(store: RegistryTestStore, key: String, className: String) {
        self.store = store
        self.key = key
        self.className = className
        super.init()
        // `AppFeature.init` registers with the shared registry; a test feature
        // must not stay there for other tests to find.
        unregister()
        featureName = "RegistryTestFeature-\(key)"
    }

    override func registerScripting(with router: ScriptingRouter) {
        router.register(store.collection(key: key, className: className))
    }
}

@MainActor
func expectScriptingError(_ expected: ScriptingError, _ body: () throws -> Void) {
    do {
        try body()
        Issue.record("expected \(expected), nothing was thrown")
    } catch let error as ScriptingError {
        #expect(error == expected)
    } catch {
        Issue.record("expected \(expected), got \(error)")
    }
}

// MARK: - The registry

/// Cases 1.4.1–1.4.23: the element registry serves a collection, ID and name
/// lookup, make, delete and set from a `ScriptableElementCollection` alone.
@Suite("ScriptingRouter element registry")
@MainActor
struct ScriptingRouterTests {

    // 1.4.1
    @Test("1.4.1: a collection a feature registers is served without router code for it")
    func servesRegisteredCollection() throws {
        let store = RegistryTestStore([RegistryTestWidget(id: "a", name: "A")])
        let feature = RegistryTestFeature(store: store, key: "widgets", className: "widget")
        let router = ScriptingRouter()

        router.register(feature)

        #expect(router.handles(key: "widgets"))
        #expect(router.collection(forClassName: "widget")?.key == "widgets")
        let served = try #require(router.value(forScriptingKey: "widgets") as? [RegistryTestWidget])
        #expect(served.map(\.uniqueID) == ["a"])
    }

    // 1.4.2
    @Test("1.4.2: collections registered by several features are all served")
    func servesSeveralFeatures() throws {
        let first = RegistryTestFeature(store: RegistryTestStore([RegistryTestWidget(id: "a", name: "A")]),
                                        key: "widgets", className: "widget")
        let second = RegistryTestFeature(store: RegistryTestStore([RegistryTestWidget(id: "b", name: "B")]),
                                         key: "gadgets", className: "gadget")
        let router = ScriptingRouter()

        router.register(first)
        router.register(second)

        #expect(try router.elements(forKey: "widgets").count == 1)
        #expect(try router.elements(forKey: "gadgets").count == 1)
        #expect(router.element(forKey: "gadgets", uniqueID: "b") != nil)
        #expect(router.element(forKey: "widgets", uniqueID: "b") == nil)
    }

    // 1.4.3
    @Test("1.4.3: a collection with no elements answers an empty list")
    func emptyCollection() throws {
        let router = ScriptingRouter()
        router.register(RegistryTestStore().collection())

        #expect(try router.elements(forKey: "widgets").isEmpty)
        #expect((router.value(forScriptingKey: "widgets") as? [AnyObject])?.isEmpty == true)
    }

    // 1.4.4
    @Test("1.4.4: a collection with one element answers it")
    func oneElement() throws {
        let widget = RegistryTestWidget(id: "a", name: "A")
        let router = ScriptingRouter()
        router.register(RegistryTestStore([widget]).collection())

        let elements = try router.elements(forKey: "widgets")
        #expect(elements.count == 1)
        #expect(elements.first === widget)
    }

    // 1.4.5
    @Test("1.4.5: a collection with several elements answers them in order")
    func severalElements() throws {
        let widgets = ["a", "b", "c"].map { RegistryTestWidget(id: $0, name: $0.uppercased()) }
        let router = ScriptingRouter()
        router.register(RegistryTestStore(widgets).collection())

        let elements = try router.elements(forKey: "widgets").compactMap { $0 as? RegistryTestWidget }
        #expect(elements.map(\.uniqueID) == ["a", "b", "c"])
    }

    // 1.4.6
    @Test("1.4.6: lookup by a unique ID that exists answers that element")
    func uniqueIDHit() {
        let widgets = ["a", "b"].map { RegistryTestWidget(id: $0, name: $0) }
        let router = ScriptingRouter()
        router.register(RegistryTestStore(widgets).collection())

        #expect(router.element(forKey: "widgets", uniqueID: "b") === widgets[1])
    }

    // 1.4.7
    @Test("1.4.7: lookup by a unique ID that does not exist answers nil, not another element")
    func uniqueIDMiss() {
        let router = ScriptingRouter()
        router.register(RegistryTestStore([RegistryTestWidget(id: "a", name: "A")]).collection())

        #expect(router.element(forKey: "widgets", uniqueID: "zzz") == nil)
        #expect(router.element(forKey: "nobody", uniqueID: "a") == nil)
    }

    // 1.4.7 (a specifier of the wrong type)
    @Test("1.4.7: a unique ID that is not a string matches nothing and does not crash")
    func uniqueIDWrongType() {
        let router = ScriptingRouter()
        let store = RegistryTestStore([RegistryTestWidget(id: "7", name: "Seven")])
        router.register(store.collection())
        router.register(ScriptableElementCollection(
            key: "bare", className: "bare", elements: { [RegistryTestBareElement()] }))

        #expect(router.element(forKey: "widgets", uniqueID: NSNumber(value: 7)) == nil)
        #expect(router.element(forKey: "bare", uniqueID: "anything") == nil)
        #expect(router.element(forKey: "bare", named: "anything") == nil)
    }

    // 1.4.8
    @Test("1.4.8: lookup by a name that exists answers that element")
    func nameHit() {
        let widgets = [RegistryTestWidget(id: "a", name: "Alpha"), RegistryTestWidget(id: "b", name: "Beta")]
        let router = ScriptingRouter()
        router.register(RegistryTestStore(widgets).collection())

        #expect(router.element(forKey: "widgets", named: "Beta") === widgets[1])
    }

    // 1.4.9
    @Test("1.4.9: lookup by a name that does not exist answers nil")
    func nameMiss() {
        let router = ScriptingRouter()
        router.register(RegistryTestStore([RegistryTestWidget(id: "a", name: "Alpha")]).collection())

        #expect(router.element(forKey: "widgets", named: "Gamma") == nil)
        #expect(router.element(forKey: "widgets", named: NSNumber(value: 1)) == nil)
    }

    // 1.4.10
    @Test("1.4.10: when two elements share a name, the first in order wins")
    func nameDuplicatesFirstWins() {
        let widgets = [RegistryTestWidget(id: "a", name: "Same"), RegistryTestWidget(id: "b", name: "Same")]
        let router = ScriptingRouter()
        router.register(RegistryTestStore(widgets).collection())

        #expect(router.element(forKey: "widgets", named: "Same") === widgets[0])
    }

    // 1.4.11
    @Test("1.4.11: make with properties sets them on the new element")
    func makeSetsProperties() throws {
        let store = RegistryTestStore()
        let router = ScriptingRouter()
        router.register(store.collection())

        let made = try #require(try router.make(className: "widget", properties: ["content": "hello"])
            as? RegistryTestWidget)

        #expect(made.content == "hello")
        #expect(store.widgets.contains { $0 === made })
        #expect(store.madeWith.first?["content"] as? String == "hello")
    }

    // 1.4.12
    @Test("1.4.12: make with no properties makes an element")
    func makeNoProperties() throws {
        let store = RegistryTestStore()
        let router = ScriptingRouter()
        router.register(store.collection())

        let made = try router.make(className: "widget")

        #expect(store.widgets.count == 1)
        #expect(store.widgets.first === made)
        #expect(store.madeWith.first?.isEmpty == true)
    }

    @Test("make hands the collection the container its location named, after checking the properties")
    func makeHandsTheContainer() throws {
        let store = RegistryTestStore()
        let router = ScriptingRouter()
        router.register(store.collection())
        let container = NSObject()

        _ = try router.make(className: "widget", properties: ["content": "x"], container: container)

        #expect(store.madeWith.first?[ScriptingRouter.makeContainerKey] as AnyObject? === container)
        #expect(store.madeWith.first?["content"] as? String == "x")
    }

    @Test("make with no container hands the collection no container key")
    func makeWithoutContainer() throws {
        let store = RegistryTestStore()
        let router = ScriptingRouter()
        router.register(store.collection())

        _ = try router.make(className: "widget", properties: ["content": "x"])

        #expect(store.madeWith.first?[ScriptingRouter.makeContainerKey] == nil)
    }

    // 1.4.13
    @Test("1.4.13: make with an unknown property is refused before anything is made")
    func makeUnknownPropertyRefused() {
        let store = RegistryTestStore()
        let router = ScriptingRouter()
        router.register(store.collection())

        expectScriptingError(.unknownProperty(class: "widget", key: "colour")) {
            _ = try router.make(className: "widget", properties: ["colour": "red"])
        }
        #expect(store.widgets.isEmpty)
        #expect(store.madeWith.isEmpty)
    }

    // 1.4.14
    @Test("1.4.14: make setting a read-only property is refused before anything is made")
    func makeReadOnlyRefused() {
        let store = RegistryTestStore()
        let router = ScriptingRouter()
        router.register(store.collection())

        expectScriptingError(.readOnlyProperty(class: "widget", key: "kind")) {
            _ = try router.make(className: "widget", properties: ["content": "x", "kind": "fancy"])
        }
        #expect(store.widgets.isEmpty)
        #expect(ScriptingError.readOnlyProperty(class: "widget", key: "kind").scriptErrorNumber
            == Int(errOSACantAssign))
    }

    // 1.4.15
    @Test("1.4.15: make for a class whose model cannot make is refused, naming the class")
    func makeUnsupportedRefused() {
        let router = ScriptingRouter()
        router.register(ScriptableElementCollection(key: "fixed", className: "fixture", elements: { [] }))

        expectScriptingError(.unsupported(class: "fixture", operation: "make")) {
            _ = try router.make(className: "fixture")
        }
        let error = ScriptingError.unsupported(class: "fixture", operation: "make")
        #expect(error.scriptErrorNumber == NSOperationNotSupportedForKeyScriptError)
        #expect(error.message.contains("fixture"))
    }

    // 1.4.16
    @Test("1.4.16: delete an existing element removes it")
    func deleteExisting() throws {
        let widget = RegistryTestWidget(id: "a", name: "A")
        let store = RegistryTestStore([widget, RegistryTestWidget(id: "b", name: "B")])
        let router = ScriptingRouter()
        router.register(store.collection())

        try router.delete(widget, fromKey: "widgets")

        #expect(store.deleted.first === widget)
        #expect(store.widgets.map(\.uniqueID) == ["b"])
    }

    // 1.4.17
    @Test("1.4.17: delete an unknown or already-deleted element is an error")
    func deleteUnknownRefused() throws {
        let widget = RegistryTestWidget(id: "a", name: "A")
        let store = RegistryTestStore([widget])
        let router = ScriptingRouter()
        router.register(store.collection())
        try router.delete(widget, fromKey: "widgets")

        expectScriptingError(.noSuchElement(class: "widget", id: "a")) {
            try router.delete(widget, fromKey: "widgets")
        }
        expectScriptingError(.noSuchElement(class: "widget", id: "stranger")) {
            try router.delete(RegistryTestWidget(id: "stranger", name: "S"), fromKey: "widgets")
        }
        #expect(store.deleted.count == 1)
    }

    // 1.4.18
    @Test("1.4.18: set on a read-write property writes it")
    func setReadWrite() throws {
        let widget = RegistryTestWidget(id: "a", name: "A")
        let router = ScriptingRouter()
        router.register(RegistryTestStore([widget]).collection())

        try router.setValue("written", forProperty: "content", of: widget, inKey: "widgets")

        #expect(widget.content == "written")
    }

    // 1.4.19
    @Test("1.4.19: set on a read-only property is refused and leaves it alone")
    func setReadOnlyRefused() {
        let widget = RegistryTestWidget(id: "a", name: "A")
        let router = ScriptingRouter()
        router.register(RegistryTestStore([widget]).collection())

        expectScriptingError(.readOnlyProperty(class: "widget", key: "kind")) {
            try router.setValue("fancy", forProperty: "kind", of: widget, inKey: "widgets")
        }
        expectScriptingError(.unknownProperty(class: "widget", key: "colour")) {
            try router.setValue("red", forProperty: "colour", of: widget, inKey: "widgets")
        }
        #expect(widget.kind == "plain")
    }

    // 1.4.20
    @Test("1.4.20: set with a value of the wrong type is refused and leaves it alone")
    func setWrongTypeRefused() {
        let widget = RegistryTestWidget(id: "a", name: "A")
        widget.content = "before"
        let router = ScriptingRouter()
        router.register(RegistryTestStore([widget]).collection())

        expectScriptingError(.wrongType(class: "widget", key: "content")) {
            try router.setValue(42, forProperty: "content", of: widget, inKey: "widgets")
        }
        #expect(widget.content == "before")
    }

    // 1.4.21
    @Test("1.4.21: an element class nobody registered is refused")
    func unregisteredClassRefused() {
        let router = ScriptingRouter()

        expectScriptingError(.unknownCollection("ghost")) { _ = try router.make(className: "ghost") }
        expectScriptingError(.unknownCollection("ghosts")) { _ = try router.elements(forKey: "ghosts") }
        expectScriptingError(.unknownCollection("ghosts")) {
            try router.delete(RegistryTestWidget(id: "a", name: "A"), fromKey: "ghosts")
        }
        #expect(!router.handles(key: "ghosts"))
        #expect(router.value(forScriptingKey: "ghosts") == nil)
    }

    // 1.4.22
    @Test("1.4.22: the router keeps no per-collection lookup method")
    func noPerCollectionSelectors() {
        for name in [
            "valueInSessionsWithUniqueID:",
            "valueInTerminalSessionsWithUniqueID:",
            "valueInNotationsWithUniqueID:",
            "valueInScriptingSettingsWithName:",
            "registerNameLookupForKey:_:"
        ] {
            #expect(ScriptingRouter.instancesRespond(to: NSSelectorFromString(name)) == false, "\(name)")
        }
        var count: UInt32 = 0
        let methods = class_copyMethodList(ScriptingRouter.self, &count)
        defer { free(methods) }
        let names = (0..<Int(count)).compactMap { methods?[$0] }.map { NSStringFromSelector(method_getName($0)) }
        #expect(!names.contains { $0.hasPrefix("valueIn") }, "\(names)")
    }

    @Test("the app commands are a collection every router serves")
    func servesAppCommands() {
        let router = ScriptingRouter()

        #expect(router.handles(key: "appCommands"))
        #expect(router.collection(forClassName: "command")?.key == "appCommands")
        expectScriptingError(.unsupported(class: "command", operation: "make")) {
            _ = try router.make(className: "command")
        }
    }

    @Test("feature scripting keys still route through the router")
    func featureKeysStillRoute() {
        final class KeyedFeature: AppFeature {
            var written: Any?
            override func value(forScriptingKey key: String) -> Any? { key == "answer" ? 42 : nil }
            override func setValue(_ value: Any?, forScriptingKey key: String) { written = value }
        }
        let feature = KeyedFeature()
        feature.unregister()
        feature.scriptingKeys = ["answer"]
        let router = ScriptingRouter()
        router.register(feature)

        #expect(router.handles(key: "answer"))
        #expect(router.value(forScriptingKey: "answer") as? Int == 42)
        #expect(router.setValue(7, forScriptingKey: "answer"))
        #expect(feature.written as? Int == 7)
        #expect(!router.setValue(7, forScriptingKey: "widgets"))
    }

    /// A collection that wraps each element afresh on every read (a project
    /// tab, a pane) still claims the element a script resolved a moment
    /// earlier: one class and one `uniqueID` are one element.
    @Test func aFreshWrapperWithTheSameIDIsTheSameElement() throws {
        let collection = ScriptableElementCollection(
            key: "widgets", className: "widget",
            elements: { [RegistryTestWidget(id: "w1", name: "One")] },
            properties: [.readWrite("name", as: String.self, apply: { _, _ in })])
        let router = ScriptingRouter()
        router.register(collection)

        let resolved = RegistryTestWidget(id: "w1", name: "One")
        #expect(collection.contains(resolved))
        #expect(!collection.contains(RegistryTestWidget(id: "w2", name: "One")))
        #expect(!collection.contains(RegistryTestWidget(id: "", name: "One")))
        #expect(!ScriptableElementCollection.isSame(resolved, RegistryTestBareElement()))
        try router.setValue("Renamed", forProperty: "name", of: resolved, inKey: "widgets")
    }
}

// MARK: - Notations made and deleted by script

/// `NotationsFeature`'s scripted `make` and `delete` over a real
/// `NotationsStore` and a real git repository: the save resolves the branch's
/// fork point with git, so a fake would test nothing that matters.
@MainActor
@Suite("Notations made and deleted by script")
struct NotationsScriptingTests {

    private struct Fixture {
        let repository: GitTestRepository
        let store: NotationsStore
        let project: GitRepo
        let feature: NotationsFeature
    }

    private static func fixture() async throws -> Fixture {
        let repository = try await GitTestRepository.make(prefix: "notations-scripting")
        try repository.write("seed\n", to: "README.md")
        try await repository.run(["add", "README.md"])
        try await repository.commit("seed", at: 1_700_000_000)
        try await repository.run(["branch", "feature"])
        let store = try NotationsStore(path: repository.url(".git/Notations.db").path)
        let project = GitRepo(path: repository.root.path, name: "repo")
        let feature = NotationsFeature(
            store: store, commandRegistry: CommandRegistry(),
            registerTools: { _ in }, callerPlace: { _ in nil },
            projectAtPath: { NotationsPlace.project(containing: $0, in: [project]) },
            projectIDForWindow: { _ in nil }, goToProject: { _ in },
            git: NotationsGit(client: GitClient(configuration: .tests)))
        feature.unregister()
        return Fixture(repository: repository, store: store, project: project, feature: feature)
    }

    private func make(_ fixture: Fixture, content: String = "x") throws -> ScriptableNotation {
        try fixture.feature.makeScriptedNotation(
            ["projectPath": fixture.repository.root.path, "branch": "feature", "content": content])
    }

    @Test("a notation deleted while its save is pending leaves no row behind")
    func deleteWhileSavePending() async throws {
        let fixture = try await Self.fixture()
        defer { fixture.repository.tearDown() }

        let made = try make(fixture)
        fixture.feature.deleteScriptedNotation(made.notationID)
        await NotationsSaveQueue.shared.drain()

        #expect(try await fixture.store.all().isEmpty)
        #expect(fixture.feature.scriptableNotation(uniqueID: made.notationID.uuidString) == nil)
    }

    @Test("delete notation takes a notation named as an object, and leaves text to the archived-only path")
    func deleteNotationCommandNamesObjects() async throws {
        let fixture = try await Self.fixture()
        defer { fixture.repository.tearDown() }
        let made = try make(fixture)

        let named = DeleteNotationCommand.notations(named: made, in: fixture.feature)
        #expect(named?.map(ObjectIdentifier.init) == [ObjectIdentifier(made)])
        #expect(DeleteNotationCommand.notations(named: made.notationID.uuidString, in: fixture.feature) == nil)
        #expect(DeleteNotationCommand.notations(named: nil, in: fixture.feature) == nil)
        fixture.feature.deleteScriptedNotation(made.notationID)
        await NotationsSaveQueue.shared.drain()
    }

    @Test("a made notation is readable by the id make answered as soon as its save finishes")
    func madeNotationReadableOnceSaved() async throws {
        let fixture = try await Self.fixture()
        defer { fixture.repository.tearDown() }

        let made = try make(fixture, content: "saved")
        await NotationsSaveQueue.shared.drain()

        // No refresh awaited: the save's own finish put the row in the snapshot.
        let found = fixture.feature.scriptableNotation(uniqueID: made.notationID.uuidString)
        #expect(found?.content == "saved")
        #expect(found?.branch == "feature")
        #expect(fixture.feature.scriptingSnapshot.count == 1)
    }

    @Test("make never overwrites a notation its snapshot had not yet seen")
    func makeKeepsANotationTheSnapshotMissed() async throws {
        let fixture = try await Self.fixture()
        defer { fixture.repository.tearDown() }
        _ = try make(fixture, content: "first")
        await NotationsSaveQueue.shared.drain()

        // A second feature over the same store has not read it yet.
        let stale = NotationsFeature(
            store: fixture.store, commandRegistry: CommandRegistry(),
            registerTools: { _ in }, callerPlace: { _ in nil },
            projectAtPath: { [project = fixture.project] in NotationsPlace.project(containing: $0, in: [project]) },
            projectIDForWindow: { _ in nil }, goToProject: { _ in },
            git: NotationsGit(client: GitClient(configuration: .tests)))
        stale.unregister()
        _ = try stale.makeScriptedNotation(
            ["projectPath": fixture.repository.root.path, "branch": "feature", "content": "second"])
        await NotationsSaveQueue.shared.drain()

        let rows = try await fixture.store.all()
        #expect(rows.map(\.content) == ["first"])
    }
}

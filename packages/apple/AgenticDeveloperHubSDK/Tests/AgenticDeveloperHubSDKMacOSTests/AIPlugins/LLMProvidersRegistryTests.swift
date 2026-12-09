import AppKit
import Foundation
import Testing
@testable import AIPluginKit
@testable import AgenticDeveloperHubSDKCore
@testable import AgenticDeveloperHubSDKAgents
@testable import AgenticDeveloperHubSDKMacOS

/// A gate a fake registry call waits at until the test opens it.
private final class Gate: @unchecked Sendable {
    private let lock = NSLock()
    private var isOpen = false
    private var waiters: [CheckedContinuation<Void, Never>] = []

    func wait() async {
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            lock.lock()
            if isOpen {
                lock.unlock()
                continuation.resume()
            } else {
                waiters.append(continuation)
                lock.unlock()
            }
        }
    }

    func open() {
        lock.lock()
        isOpen = true
        let pending = waiters
        waiters = []
        lock.unlock()
        for waiter in pending { waiter.resume() }
    }
}

/// A registry the panel reads, whose probes and tests the test controls.
private final class FakeRegistry: ModelRegistryPanelSource, @unchecked Sendable {
    private let lock = NSLock()
    private var storedEntries: [ModelEntry]
    private var storedStatuses: [UUID: ModelStatus] = [:]
    private var storedConsumers: [UUID: [String]] = [:]
    private var reachabilities: [UUID: ModelReachability] = [:]
    private var reachabilityGates: [Int: Gate] = [:]
    private var reachabilityAnswers: [Int: ModelReachability] = [:]
    private(set) var probed: [UUID] = []
    private(set) var assigned: [(role: String, id: UUID?)] = []
    private(set) var upserts = 0
    var testResult = ModelTestResult(isOK: true, latencyMs: 100, message: "ok")
    var testGate: Gate?
    /// When set, `assignRole` throws it and changes nothing.
    var assignRefusal: (any Error)? {
        get { locked { refusal } }
        set { locked { refusal = newValue } }
    }
    private var refusal: (any Error)?
    let changes: AsyncStream<Void>
    private let continuation: AsyncStream<Void>.Continuation

    init(_ entries: [ModelEntry]) {
        storedEntries = entries
        (changes, continuation) = AsyncStream<Void>.makeStream()
    }

    private func locked<T>(_ body: () -> T) -> T {
        lock.lock()
        defer { lock.unlock() }
        return body()
    }

    var entries: [ModelEntry] {
        get { locked { storedEntries } }
        set { locked { storedEntries = newValue } }
    }
    var probeCount: Int { locked { probed.count } }
    func probes(of id: UUID) -> Int { locked { probed.filter { $0 == id }.count } }
    var assignments: [(role: String, id: UUID?)] { locked { assigned } }
    var upsertCount: Int { locked { upserts } }

    func setReachability(_ value: ModelReachability, for id: UUID) { locked { reachabilities[id] = value } }
    func setStatus(_ status: ModelStatus?, for id: UUID) { locked { storedStatuses[id] = status } }
    func setConsumers(_ names: [String], for id: UUID) { locked { storedConsumers[id] = names } }
    /// The `call`th probe (1-based) waits at `gate` and answers `answer`.
    func gateProbe(_ call: Int, at gate: Gate, answer: ModelReachability) {
        locked {
            reachabilityGates[call] = gate
            reachabilityAnswers[call] = answer
        }
    }
    func signalChange() { continuation.yield() }

    func list() throws -> [ModelEntry] { entries }
    func get(_ id: UUID) throws -> ModelEntry? { entries.first { $0.id == id } }
    func upsert(_ entry: ModelEntry, secrets: [String: String]?) throws {
        locked {
            upserts += 1
            if let index = storedEntries.firstIndex(where: { $0.id == entry.id }) {
                storedEntries[index] = entry
            } else {
                storedEntries.append(entry)
            }
        }
    }
    func assignRole(_ role: String, to entryId: UUID?) throws {
        if let assignRefusal { throw assignRefusal }
        locked {
            assigned.append((role, entryId))
            for index in storedEntries.indices {
                storedEntries[index].roles.removeAll { $0 == role }
                if storedEntries[index].id == entryId { storedEntries[index].roles.append(role) }
            }
        }
    }
    func status(for id: UUID) throws -> ModelStatus? { locked { storedStatuses[id] } }
    func consumers(of id: UUID) throws -> [String] { locked { storedConsumers[id] ?? [] } }
    func reachability(_ id: UUID) async -> ModelReachability {
        let (gate, answer, fallback) = locked { () -> (Gate?, ModelReachability?, ModelReachability) in
            probed.append(id)
            let call = probed.count
            return (reachabilityGates[call], reachabilityAnswers[call], reachabilities[id] ?? .reachable)
        }
        if let gate { await gate.wait() }
        return answer ?? fallback
    }
    func test(_ id: UUID) async -> ModelTestResult {
        if let testGate { await testGate.wait() }
        let result = testResult
        setStatus(ModelStatus(result, testedAt: Date()), for: id)
        return result
    }
}

@Suite("LLM Providers panel over the model registry", .exclusiveAccess(to: .userSettings))
@MainActor
struct LLMProvidersRegistryTests {

    private static let note = "Rooster's notifications agent uses this one."

    private func entry(
        _ name: String, roles: [String] = [], enabled: Bool = true, budget: Int? = nil
    ) -> ModelEntry {
        ModelEntry(
            configuration: AIProviderConfiguration(name: name, pluginIdentifier: "com.x.p", templateId: "t"),
            thinkingBudgetTokens: budget, roles: roles, enabled: enabled)
    }

    private func model(
        _ registry: FakeRegistry, notes: [String: String] = [:], empty: String = "Add one."
    ) -> (ModelRegistryPanelModel, () -> Int) {
        let model = ModelRegistryPanelModel(source: registry, roleNotes: notes, emptyMessage: empty)
        let refusals = RefusalCounter()
        model.onRefusal = { refusals.count += 1 }
        return (model, { refusals.count })
    }

    private final class RefusalCounter { var count = 0 }

    /// Lets queued main-actor work run until `condition` holds (or 2 s pass).
    private func waitUntil(_ condition: () -> Bool) async {
        let deadline = Date().addingTimeInterval(2)
        while !condition() && Date() < deadline {
            await Task.yield()
            try? await Task.sleep(nanoseconds: 1_000_000)
        }
    }

    private func pluginManager() -> AIPluginManager {
        AIPluginManager(searchPaths: [], appName: "Test")
    }

    private func reset(_ configurations: [AIProviderConfiguration] = []) {
        UserSettings.aiProviderConfigurations.value = configurations
        UserSettings.selectedAIProviderConfigurationId.value = ""
    }

    private func viewModel() -> LLMProvidersListViewModel {
        LLMProvidersListViewModel(pluginManager: pluginManager())
    }

    // MARK: - 010

    @Test("010: no options keeps Connections; options head the list Models with Roles first")
    func header() throws {
        let one = entry("Claude")
        reset([one.configuration])
        defer { reset() }

        let plain = AIPanelViewController(pluginManager: pluginManager())
        #expect(plain.sidebarTitle == "Connections")
        plain.loadViewIfNeeded()
        #expect(plain.rolesPanel == nil)
        #expect(plain.panels.map(\.descriptor.title) == ["Claude"])
        let plainEditor = LLMProviderEditorView(configuration: one.configuration, viewModel: viewModel())
        #expect(plainEditor.registrySections == nil)

        let registry = FakeRegistry([one])
        let (registryModel, _) = model(registry)
        let panel = AIPanelViewController(pluginManager: pluginManager(), registryModel: registryModel)
        #expect(panel.sidebarTitle == "Models")
        panel.loadViewIfNeeded()
        #expect(panel.panels.map(\.descriptor.title) == ["Roles", "Claude"])
        #expect(panel.panels.first === panel.rolesPanel)
    }

    // MARK: - 011

    @Test("011: the Roles row's subtitle is the union of held roles in catalog order")
    func rolesSubtitle() {
        let cases: [([[String]], String)] = [
            ([["smart"]], "Default"),
            ([["smart", "fast"]], "Default · Fast"),
            ([["local"], ["fast"]], "Fast · Local"),
            ([[]], "none assigned")
        ]
        for (roles, expected) in cases {
            let entries = roles.enumerated().map { entry("E\($0.offset)", roles: $0.element) }
            #expect(ModelRegistryPanelText.rolesSubtitle(entries) == expected)
            let (registryModel, _) = model(FakeRegistry(entries))
            let page = ModelRolesPanelViewController(model: registryModel, onAddModel: {}, onAppear: {})
            #expect(page.descriptor.subtitle == expected)
        }
    }

    // MARK: - 012–014

    @Test("012: the Roles page lists the catalog, shows holders and notes, and assigns")
    func rolesPage() async throws {
        let modelA = entry("A", roles: ["smart"])
        let modelB = entry("B")
        let registry = FakeRegistry([modelA, modelB])
        let (registryModel, _) = model(registry, notes: ["smart": Self.note])
        let page = ModelRolesPanelViewController(model: registryModel, onAddModel: {}, onAppear: {})
        page.loadViewIfNeeded()

        let rows = registryModel.roleRows
        #expect(rows.map(\.name) == ["Default", "Fast", "Local", "Embedding"])
        #expect(rows[0].selected == modelA.id)
        #expect(rows[0].explanation == "Chat and most agent work.\n" + Self.note)
        for row in rows { #expect(row.choices.map(\.id).contains(modelB.id)) }

        let defaultPopup = try #require(page.popups["smart"])
        #expect(defaultPopup.popUpButton.titleOfSelectedItem == "A")
        let fast = try #require(page.popups["fast"])
        #expect(fast.popUpButton.itemTitles.contains("B"))
        fast.popUpButton.selectItem(withTitle: "B")
        fast.popUpButton.sendAction(fast.popUpButton.action, to: fast.popUpButton.target)

        #expect(registry.assignments.count == 1)
        #expect(registry.assignments.first?.role == "fast")
        #expect(registry.assignments.first?.id == modelB.id)
        await waitUntil { page.descriptor.subtitle == "Default · Fast" }
        #expect(page.descriptor.subtitle == "Default · Fast")
    }

    @Test("013: an unheld role reads Not assigned and None; choosing None unassigns")
    func unassignedRole() throws {
        let modelA = entry("A", roles: ["smart"])
        let registry = FakeRegistry([modelA])
        let (registryModel, _) = model(registry)
        let page = ModelRolesPanelViewController(model: registryModel, onAddModel: {}, onAppear: {})
        page.loadViewIfNeeded()

        let embedding = try #require(registryModel.roleRows.first { $0.id == "embedding" })
        #expect(embedding.explanation == "Not assigned. Nothing uses it yet.")
        #expect(page.popups["embedding"]?.popUpButton.titleOfSelectedItem == "None")

        let smart = try #require(page.popups["smart"])
        smart.popUpButton.selectItem(withTitle: "None")
        smart.popUpButton.sendAction(smart.popUpButton.action, to: smart.popUpButton.target)
        #expect(registry.assignments.first?.role == "smart")
        #expect(registry.assignments.first.map { $0.id == nil } == true)
    }

    @Test("a refused role choice puts the popup back on the role's holder")
    func refusedRoleChoiceReverts() async throws {
        let modelA = entry("A", roles: ["smart"])
        let modelB = entry("B")
        let registry = FakeRegistry([modelA, modelB])
        registry.assignRefusal = CocoaError(.featureUnsupported)
        let (registryModel, refusals) = model(registry)
        let page = ModelRolesPanelViewController(model: registryModel, onAddModel: {}, onAppear: {})
        page.loadViewIfNeeded()

        let smart = try #require(page.popups["smart"])
        smart.popUpButton.selectItem(withTitle: "B")
        smart.popUpButton.sendAction(smart.popUpButton.action, to: smart.popUpButton.target)
        #expect(refusals() == 1)
        await waitUntil { smart.popUpButton.titleOfSelectedItem == "A" }
        #expect(smart.popUpButton.titleOfSelectedItem == "A")
    }

    @Test("014: a role outside the catalog gets a fifth row")
    func customRole() {
        let (registryModel, _) = model(FakeRegistry([entry("A", roles: ["cheap"])]))
        #expect(registryModel.roleRows.map(\.name) == ["Default", "Fast", "Local", "Embedding", "cheap"])
    }

    // MARK: - 015–016

    @Test("015: dots follow probes; a change probes the enabled entries again; disabled is never probed")
    func dots() async {
        let upper = entry("Up")
        let down = entry("Down")
        let off = entry("Off", enabled: false)
        let registry = FakeRegistry([upper, down, off])
        registry.setReachability(.unreachable("LM Studio · not running"), for: down.id)
        let (registryModel, _) = model(registry)

        let tasks = registryModel.probeAll()
        #expect(registryModel.probes[upper.id] == .probing)
        #expect(registryModel.rowSubtitle(for: upper.id, base: "Anthropic") == "○ Anthropic")
        for task in tasks { await task.value }

        #expect(registryModel.rowSubtitle(for: upper.id, base: "Anthropic") == "● Anthropic")
        #expect(registryModel.rowSubtitle(for: down.id, base: "Local") == "○ LM Studio · not running")
        #expect(registryModel.rowSubtitle(for: off.id, base: "Local") == "Local")

        registryModel.startObserving()
        registry.signalChange()
        await waitUntil { registry.probeCount >= 4 }
        await waitUntil { registryModel.probes.values.allSatisfy { $0 != .probing } }
        #expect(registry.probes(of: upper.id) == 2)
        #expect(registry.probes(of: down.id) == 2)
        #expect(registry.probes(of: off.id) == 0)
    }

    @Test("016: a probe answering after its row was removed, or after a newer probe, is ignored")
    func staleProbes() async throws {
        let row = entry("R")
        let registry = FakeRegistry([row])
        let (registryModel, _) = model(registry)

        let older = Gate()
        let newer = Gate()
        registry.gateProbe(1, at: older, answer: .unreachable("old"))
        registry.gateProbe(2, at: newer, answer: .reachable)
        // The registry calls run on the concurrent pool, in no set order: the
        // second probe could take call 1 and park at the gate opened last, so
        // the older probe makes its call before the newer one begins.
        let first = registryModel.probe(row.id)
        await waitUntil { registry.probeCount == 1 }
        try #require(registry.probeCount == 1, "the older probe never called the registry")
        let second = registryModel.probe(row.id)
        await waitUntil { registry.probeCount == 2 }
        try #require(registry.probeCount == 2, "the newer probe never called the registry")
        newer.open()
        await second.value
        older.open()
        await first.value
        #expect(registryModel.probes[row.id] == .reachable)

        let gone = Gate()
        registry.gateProbe(3, at: gone, answer: .unreachable("late"))
        let late = registryModel.probe(row.id)
        await waitUntil { registry.probeCount == 3 }
        registry.entries = []
        registryModel.reload()
        gone.open()
        await late.value
        #expect(registryModel.probes[row.id] == nil)
    }

    // MARK: - 017

    @Test("017: the caption names who uses the entry")
    func caption() {
        let used = entry("Used")
        let unused = entry("Unused")
        let registry = FakeRegistry([used, unused])
        registry.setConsumers(["Rooster", "Stenographer"], for: used.id)
        let (registryModel, _) = model(registry)
        #expect(registryModel.caption(for: used.id)
            == "Shared with every Agentic Developer app on this Mac · used by: Rooster, Stenographer")
        let sections = ModelRegistryEditorSections(entryID: unused.id, model: registryModel, onSelectRoles: {})
        #expect(sections.caption.stringValue == "Shared with every Agentic Developer app on this Mac")
    }

    // MARK: - 018

    @Test("018: Extended thinking writes 8000 or none; a budget outside the range is refused")
    func thinking() {
        let subject = entry("T")
        let registry = FakeRegistry([subject])
        let (registryModel, refusals) = model(registry)
        let sections = ModelRegistryEditorSections(entryID: subject.id, model: registryModel, onSelectRoles: {})
        let toggle = sections.thinkingSwitch.toggle
        #expect(sections.budgetRow.textField.isEnabled == false)

        toggle.state = .on
        toggle.sendAction(toggle.action, to: toggle.target)
        sections.refresh()
        #expect(registry.entries[0].thinkingBudgetTokens == 8000)
        #expect(sections.budgetRow.textField.isEnabled)

        toggle.state = .off
        toggle.sendAction(toggle.action, to: toggle.target)
        sections.refresh()
        #expect(registry.entries[0].thinkingBudgetTokens == nil)
        #expect(sections.budgetRow.textField.isEnabled == false)

        toggle.state = .on
        toggle.sendAction(toggle.action, to: toggle.target)
        sections.refresh()
        let writes = registry.upsertCount
        for refused in ["500", "64001"] {
            sections.budgetRow.textField.stringValue = refused
            sections.budgetRow.commit()
            #expect(sections.budgetRow.textField.stringValue == "8000")
        }
        #expect(registry.upsertCount == writes)
        #expect(refusals() == 2)

        sections.budgetRow.textField.stringValue = "2048"
        sections.budgetRow.commit()
        #expect(registry.entries[0].thinkingBudgetTokens == 2048)
        #expect(sections.budgetRow.textField.stringValue == "2048")
    }

    // MARK: - 019–020

    @Test("019: the Status line reads the stored status")
    func statusLines() {
        let subject = entry("S")
        let registry = FakeRegistry([subject])
        let (registryModel, _) = model(registry)
        #expect(registryModel.statusLine(for: subject.id) == "Not tested")
        let cases: [(ModelStatus, String)] = [
            (ModelStatus(isOK: true, latencyMs: 412, message: "", tools: true, thinking: true, testedAt: Date()),
             "✓ reachable · 412 ms · tools ✓ · thinking ✓"),
            (ModelStatus(isOK: true, latencyMs: 412, message: "", tools: nil, thinking: true, testedAt: Date()),
             "✓ reachable · 412 ms · thinking ✓"),
            (ModelStatus(isOK: false, latencyMs: 0, message: "401 invalid x-api-key", testedAt: Date()),
             "✗ 401 invalid x-api-key")
        ]
        for (status, expected) in cases {
            registry.setStatus(status, for: subject.id)
            #expect(registryModel.statusLine(for: subject.id) == expected)
        }
    }

    @Test("020: Test shows Testing… with the button off until the result, which a reopened editor keeps")
    func testFlow() async {
        let subject = entry("S")
        let registry = FakeRegistry([subject])
        let gate = Gate()
        registry.testGate = gate
        registry.testResult = ModelTestResult(isOK: true, latencyMs: 250, message: "", tools: true)
        let (registryModel, _) = model(registry)
        let sections = ModelRegistryEditorSections(entryID: subject.id, model: registryModel, onSelectRoles: {})

        sections.testPressed(nil)
        await waitUntil { registryModel.testing.contains(subject.id) }
        sections.refresh()
        #expect(sections.statusLabel.stringValue == "Testing…")
        #expect(sections.testButton.isEnabled == false)

        gate.open()
        await waitUntil { registryModel.testing.isEmpty }
        sections.refresh()
        #expect(sections.statusLabel.stringValue == "✓ reachable · 250 ms · tools ✓")
        #expect(sections.testButton.isEnabled)

        let reopened = ModelRegistryEditorSections(entryID: subject.id, model: registryModel, onSelectRoles: {})
        #expect(reopened.statusLabel.stringValue == "✓ reachable · 250 ms · tools ✓")
        registryModel.reload()
        #expect(registryModel.statusLine(for: subject.id) == "✓ reachable · 250 ms · tools ✓")
    }

    // MARK: - 021

    @Test("021: the editor's Roles row lists the entry's roles; clicking it selects the Roles row")
    func editorRoles() {
        let holder = entry("H", roles: ["fast", "smart"])
        let none = entry("N")
        reset([holder.configuration, none.configuration])
        defer { reset() }
        let registry = FakeRegistry([holder, none])
        let (registryModel, _) = model(registry)
        var clicked = 0
        let sections = ModelRegistryEditorSections(
            entryID: holder.id, model: registryModel, onSelectRoles: { clicked += 1 })
        #expect(sections.rolesRow.value == "Default, Fast")
        #expect(registryModel.editorRoles(for: none.id) == "None")
        sections.rolesClicked(NSClickGestureRecognizer())
        #expect(clicked == 1)

        let panel = AIPanelViewController(pluginManager: pluginManager(), registryModel: registryModel)
        panel.loadViewIfNeeded()
        panel.selectConfiguration(named: "N")
        #expect(panel.selectRoles())
        #expect(panel.selectedPanel === panel.rolesPanel)
    }

    @Test("selectConfiguration(id:) selects that entry's row; an unknown id selects nothing")
    func selectConfigurationByID() {
        let first = entry("A")
        let second = entry("B")
        reset([first.configuration, second.configuration])
        defer { reset() }
        let (registryModel, _) = model(FakeRegistry([first, second]))
        let panel = AIPanelViewController(pluginManager: pluginManager(), registryModel: registryModel)
        #expect(panel.selectConfiguration(id: second.id))
        #expect(panel.selectedPanel?.descriptor.title == "B")
        #expect(!panel.selectConfiguration(id: UUID()))
        #expect(panel.selectedPanel?.descriptor.title == "B")
    }

    @Test("A rename keeps the renamed entry's row highlighted when the Roles row heads the list")
    func renameKeepsRowWithRolesRow() {
        let first = entry("A")
        let second = entry("B")
        reset([first.configuration, second.configuration])
        defer { reset() }
        let (registryModel, _) = model(FakeRegistry([first, second]))
        let panel = AIPanelViewController(pluginManager: pluginManager(), registryModel: registryModel)
        panel.loadViewIfNeeded()
        panel.listViewController.loadViewIfNeeded()
        #expect(panel.selectConfiguration(id: second.id))
        panel.viewModel.selectedId = second.id
        #expect(panel.listViewController.selectedItem?.id == "2")

        panel.viewModel.rename(second.id, to: "B renamed")

        // Row 0 is Roles, row 1 is A, row 2 is the renamed B.
        #expect(panel.listViewController.selectedItem?.id == "2")
    }

    // MARK: - 022

    @Test("022: an empty registry shows the empty state; Add Model… runs the add flow")
    func emptyState() throws {
        reset()
        defer { reset() }
        let message = "Add one so the agents on this Mac can talk to it."
        let registry = FakeRegistry([])
        let (registryModel, _) = model(registry, empty: message)

        let panel = AIPanelViewController(pluginManager: pluginManager(), registryModel: registryModel)
        panel.loadViewIfNeeded()
        let rolesPanel = try #require(panel.rolesPanel)
        #expect(panel.panels.count == 1)
        rolesPanel.loadViewIfNeeded()
        #expect(rolesPanel.showsEmptyState)
        #expect(rolesPanel.descriptor.subtitle == "none assigned")
        #expect(rolesPanel.addModelButton?.title == "Add Model…")
        #expect(registryModel.emptyMessage == message)

        var adds = 0
        let page = ModelRolesPanelViewController(model: registryModel, onAddModel: { adds += 1 }, onAppear: {})
        page.loadViewIfNeeded()
        let button = try #require(page.addModelButton)
        button.sendAction(button.action, to: button.target)
        #expect(adds == 1)

        registry.entries = [entry("New")]
        registryModel.reload()
        page.rebuild()
        #expect(page.showsEmptyState == false)
        #expect(page.popups.count == 4)
    }

    @Test("022: the empty state's message wraps onto more lines rather than clipping")
    func emptyStateMessageWraps() throws {
        reset()
        defer { reset() }
        let message = "Add one so the agents on this Mac can talk to it. Rooster's notifications agent, "
            + "and every other app that reads this registry, picks its model from here."
        let (registryModel, _) = model(FakeRegistry([]), empty: message)
        let page = ModelRolesPanelViewController(model: registryModel, onAddModel: {}, onAppear: {})
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 700, height: 500),
                              styleMask: [.titled], backing: .buffered, defer: false)
        defer { window.orderOut(nil) }
        window.contentView = page.view
        window.contentView?.layoutSubtreeIfNeeded()

        let label = try #require(textField(in: page.view) { $0.stringValue == message })
        let oneLine = label.attributedStringValue.size()
        // The message is longer than the column it wraps in, so one line cannot hold it.
        #expect(oneLine.width > ModelRolesPanelViewController.emptyMessageWidth)
        #expect(label.frame.width > 0)
        // The text wraps at the preferred width; the field adds its cell's
        // 2-point inset on each side around it.
        #expect(label.frame.width <= ModelRolesPanelViewController.emptyMessageWidth + 4.5)
        #expect(label.frame.height >= oneLine.height * 1.8, "the message is laid out on one clipped line")
        let needed = label.cell?.cellSize(forBounds: NSRect(
            x: 0, y: 0, width: label.frame.width, height: .greatestFiniteMagnitude)).height ?? 0
        #expect(label.frame.height >= needed - 0.5, "the label is shorter than its wrapped text")
        // The frame alone does not prove it: a single-line cell measures its
        // wrapped height but draws only the first line, clipped, in a frame
        // tall enough for all of them. So the lower half must carry ink.
        #expect(inkPixels(inLowerHalfOf: label) > 0, "only the first line is drawn")
    }

    /// How many pixels of `field`'s lower half its text draws on.
    private func inkPixels(inLowerHalfOf field: NSTextField) -> Int {
        guard let rep = field.bitmapImageRepForCachingDisplay(in: field.bounds) else { return 0 }
        field.cacheDisplay(in: field.bounds, to: rep)
        var count = 0
        // Bitmap rows run top to bottom.
        for row in (rep.pixelsHigh / 2)..<rep.pixelsHigh {
            for column in 0..<rep.pixelsWide where (rep.colorAt(x: column, y: row)?.alphaComponent ?? 0) > 0.3 {
                count += 1
            }
        }
        return count
    }

    private func textField(in view: NSView, where matches: (NSTextField) -> Bool) -> NSTextField? {
        if let field = view as? NSTextField, matches(field) { return field }
        for sub in view.subviews {
            if let found = textField(in: sub, where: matches) { return found }
        }
        return nil
    }
}

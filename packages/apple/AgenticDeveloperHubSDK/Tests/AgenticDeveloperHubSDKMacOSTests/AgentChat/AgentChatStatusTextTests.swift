// Tests/AgenticDeveloperHubSDKMacOSTests/AgentChat/AgentChatStatusTextTests.swift
//
// The agent-chat-window recipe's text vectors (agent-chat-window-001…010):
// the status row and what the config bar and the title say about the model.
import Foundation
import Testing
import AIPluginKit
import AgenticDeveloperHubSDKAgents
import AgenticDeveloperHubSDKCore
@testable import AgenticDeveloperHubSDKMacOS

private enum StatusFixture {
    static let locale = Locale(identifier: "en_US")
    static let utc = TimeZone(identifier: "UTC") ?? .gmt
    /// 2027-01-15 10:41 UTC.
    static let started = Date(timeIntervalSince1970: 1_800_009_660)
    static let usage = ChatUsage(inputTokens: 1234, outputTokens: 340)

    static func text(_ status: ChatSessionStatus?, responding: Bool = false) -> String? {
        // The short time's space before AM is U+202F in current ICU; the
        // vectors are written with a plain space.
        AgentChatStatusText.text(status: status, isResponding: responding, locale: locale, timeZone: utc)?
            .replacingOccurrences(of: "\u{202F}", with: " ")
    }

    static func entry(_ name: String, roles: [String] = [], enabled: Bool = true) -> ModelEntry {
        ModelEntry(
            configuration: AIProviderConfiguration(name: name, pluginIdentifier: "p", templateId: "t"),
            roles: roles, enabled: enabled)
    }
}

@Suite("Agent chat status text")
struct AgentChatStatusTextTests {

    // agent-chat-window-001
    @Test func idleLineHasEveryPart() {
        let status = ChatSessionStatus(
            startedAt: StatusFixture.started, changes: 2, waitingForApproval: 1, usage: StatusFixture.usage)
        #expect(StatusFixture.text(status)
                == "Session started 10:41 AM · 2 changes · 1 waiting for approval · 1.2k in · 340 out")
    }

    // agent-chat-window-002
    @Test func oneChangeIsSingularAndZeroPartsAreLeftOut() {
        let status = ChatSessionStatus(startedAt: StatusFixture.started, changes: 1)
        #expect(StatusFixture.text(status) == "Session started 10:41 AM · 1 change")
    }

    // agent-chat-window-003
    @Test func anUnknownStartIsLeftOut() {
        #expect(StatusFixture.text(ChatSessionStatus(waitingForApproval: 1)) == "1 waiting for approval")
    }

    // agent-chat-window-004
    @Test func workingShowsWorkingAndTokens() {
        let status = ChatSessionStatus(
            startedAt: StatusFixture.started, changes: 2, isWorking: true, usage: StatusFixture.usage)
        #expect(StatusFixture.text(status) == "Working… · 1.2k in · 340 out")
    }

    // agent-chat-window-005
    @Test func aRespondingViewModelIsWorking() {
        let status = ChatSessionStatus(startedAt: StatusFixture.started)
        #expect(StatusFixture.text(status, responding: true) == "Working…")
        #expect(StatusFixture.text(nil, responding: true) == "Working…")
    }

    // agent-chat-window-006
    @Test func nothingToSayHidesTheRow() {
        #expect(StatusFixture.text(nil) == nil)
        #expect(StatusFixture.text(ChatSessionStatus()) == nil)
    }

    // agent-chat-window-007
    @Test func tokenCounts() {
        let locale = StatusFixture.locale
        #expect(AgentChatStatusText.tokens(999, locale: locale) == "999")
        #expect(AgentChatStatusText.tokens(1000, locale: locale) == "1k")
        #expect(AgentChatStatusText.tokens(1234, locale: locale) == "1.2k")
        #expect(AgentChatStatusText.tokens(12_345, locale: locale) == "12.3k")
        #expect(AgentChatStatusText.tokens(1_250_000, locale: locale) == "1.3M")
        #expect(AgentChatStatusText.tokens(1234, locale: Locale(identifier: "de_DE")) == "1,2k")
    }

    // agent-chat-window-008
    @Test func aRoleResolvesToTheFirstEnabledEntryHoldingIt() {
        let entries = [StatusFixture.entry("A", roles: ["smart"], enabled: false),
                       StatusFixture.entry("B", roles: ["smart"])]
        let text = AgentChatModelText.make(selector: .role("smart"), entries: entries)
        #expect(text.barText == "Model: Default · B")
        #expect(text.modelName == "B")
        #expect(text.windowTitle("Notifications Agent") == "Notifications Agent — B")
    }

    // agent-chat-window-009
    @Test func aRoleNobodyHoldsResolvesToNone() {
        let text = AgentChatModelText.make(selector: .role("smart"), entries: [StatusFixture.entry("A")])
        #expect(text.barText == "Model: Default · none")
        #expect(text.modelName == nil)
        #expect(text.windowTitle("Notifications Agent") == "Notifications Agent")
    }

    // agent-chat-window-010
    @Test func configSelectorsAndTheUnknownModel() {
        let enabled = StatusFixture.entry("A")
        let disabled = StatusFixture.entry("A", enabled: false)
        let entries = [enabled]
        #expect(AgentChatModelText.make(selector: .config(id: enabled.id, model: nil), entries: entries).barText
                == "Model: A")
        #expect(AgentChatModelText.make(selector: .config(id: disabled.id, model: nil), entries: [disabled])
            .barText == "Model: A (disabled)")
        #expect(AgentChatModelText.make(selector: .config(id: UUID(), model: nil), entries: entries).barText
                == "Model: Removed model")
        #expect(AgentChatModelText.make(selector: nil, entries: entries) == .unknown)
        #expect(AgentChatModelText.make(selector: .role("smart"), entries: nil).barText == "Model: —")
    }
}

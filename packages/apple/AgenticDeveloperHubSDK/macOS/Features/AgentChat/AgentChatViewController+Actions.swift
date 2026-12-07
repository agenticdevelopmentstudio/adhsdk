// macOS/Features/AgentChat/AgentChatViewController+Actions.swift
import AppKit
import AgenticDeveloperHubSDKAgents
import AgenticDeveloperHubSDKCore

/// What the chat window's buttons and row actions do. Each is async so a test
/// can await it against a scripted client.
///
/// Recipe: `cookbook/ai/agents/agent-chat-window`.
extension AgentChatViewController {

    // MARK: - Model

    /// Reads the agent and the registry, then shows the model; a failed read shows `Model: —`.
    func reloadModel() async {
        modelLoadGeneration += 1
        let generation = modelLoadGeneration
        async let agentRead = try? client.agent(agentId)
        async let entriesRead = try? client.models()
        let (agent, entries) = await (agentRead, entriesRead)
        guard generation == modelLoadGeneration else { return }
        self.agent = agent
        self.entries = entries
        showModel(AgentChatModelText.make(selector: agent?.model, entries: entries))
    }

    func showModelChoice(from button: NSButton) {
        guard let entries, let agent else { return }
        modelPopover?.close()
        let control = AgentModelChoiceControl(includesSameAsModelRole: false) { [weak self] selector in
            Task { await self?.chooseModel(selector) }
        }
        control.update(entries: entries, selection: agent.model)
        let content = NSViewController()
        let holder = NSView(frame: NSRect(x: 0, y: 0, width: 280, height: 44))
        holder.addSubview(control)
        NSLayoutConstraint.activate([
            control.leadingAnchor.constraint(equalTo: holder.leadingAnchor, constant: 12),
            control.trailingAnchor.constraint(equalTo: holder.trailingAnchor, constant: -12),
            control.centerYAnchor.constraint(equalTo: holder.centerYAnchor)
        ])
        content.view = holder
        let popover = NSPopover()
        popover.behavior = .transient
        popover.contentViewController = content
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .maxY)
        modelPopover = popover
    }

    /// Saves `selector` as the agent's model, then shows it and notes the change.
    func chooseModel(_ selector: ModelSelector?) async {
        modelPopover?.close()
        modelPopover = nil
        guard let selector, selector != agent?.model else { return }
        let session = self.session
        do {
            var current = try await client.agent(agentId)
            current.model = selector
            let saved = try await client.saveAgent(current)
            agent = saved
            entries = try? await client.models()
            showModel(AgentChatModelText.make(selector: saved.model, entries: entries))
            viewModel?.noteModelChanged(to: modelText.model)
        } catch {
            session?.showError(error)
        }
    }

    // MARK: - New Session

    /// Creates a session titled `Chat` and shows it in place of the one shown.
    func startNewSession() async {
        guard !isCreatingSession else { return }
        isCreatingSession = true
        configBar.isNewSessionEnabled = false
        defer {
            isCreatingSession = false
            configBar.isNewSessionEnabled = true
        }
        do {
            let info = try await client.createSession(agent: agentId, title: LazyAgentChatSession.sessionTitle)
            show(LazyAgentChatSession(client: client, agentId: agentId, sessionId: info.id))
        } catch {
            session?.showError(error)
        }
    }

    // MARK: - Rows

    func rowActions() -> ChatTranscriptRowView.Actions {
        ChatTranscriptRowView.Actions(
            onUndo: { [weak self] row in Task { await self?.undo(row) } },
            onApprove: { [weak self] row in Task { await self?.answer(row, approve: true) } },
            onDeny: { [weak self] row in Task { await self?.answer(row, approve: false) } },
            onRetry: { [weak self] row in self?.retry(row) }
        )
    }

    /// Undoes an activity row's entry; the row becomes `.undone`, or `.failed` with the refusal.
    func undo(_ message: ChatMessage) async {
        guard case .activity(var row) = message.detail, let entry = row.entryId,
              runningRows.insert(message.id).inserted else { return }
        defer { runningRows.remove(message.id) }
        let session = self.session
        do {
            _ = try await client.undo(entry: entry, caller: caller)
            row.state = .undone
        } catch {
            row.state = .failed(AgentActivityRowModel.refusalText(for: error))
        }
        var updated = message
        updated.detail = .activity(row)
        session?.upsert(updated)
    }

    /// Approves or denies an approval card as the person at this window.
    func answer(_ message: ChatMessage, approve: Bool) async {
        guard case .approval(let card) = message.detail, card.state == .pending,
              runningRows.insert(message.id).inserted else { return }
        defer { runningRows.remove(message.id) }
        let session = self.session
        let approver = ChatApprovalRow.localApprover
        do {
            let request = approve
                ? try await client.approve(card.requestId, by: approver)
                : try await client.deny(card.requestId, by: approver)
            session?.apply(request)
        } catch let error as AgentClientError where error.status == 409 {
            if let request = try? await client.approval(card.requestId) {
                session?.apply(request)
            } else {
                session?.showError(error)
            }
        } catch {
            session?.showError(error)
        }
    }

    /// Sends a failed turn's text again.
    func retry(_ message: ChatMessage) {
        guard case .retry(let text) = message.detail else { return }
        viewModel?.sendMessage(text)
    }
}

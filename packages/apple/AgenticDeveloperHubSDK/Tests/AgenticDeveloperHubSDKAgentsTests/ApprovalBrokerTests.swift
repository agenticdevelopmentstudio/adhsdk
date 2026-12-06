// Tests/AgenticDeveloperHubSDKAgentsTests/ApprovalBrokerTests.swift
import Testing
import Foundation
@testable import AgenticDeveloperHubSDKAgents

// MARK: - Fakes

/// A clock that stands still until a test advances it; sleepers wake when the
/// clock reaches their deadline, and throw when their task is cancelled.
final class ManualApprovalClock: @unchecked Sendable {
    private let lock = NSLock()
    private var current = Date(timeIntervalSince1970: 1_700_000_000)
    private var sleepers: [UUID: (deadline: Date, continuation: CheckedContinuation<Void, any Error>)] = [:]

    var now: Date { lock.withLock { current } }

    var approvalClock: ApprovalClock {
        ApprovalClock(now: { [self] in now }, sleep: { [self] deadline in try await sleep(until: deadline) })
    }

    func advance(by seconds: TimeInterval) {
        let due: [CheckedContinuation<Void, any Error>] = lock.withLock {
            current = current.addingTimeInterval(seconds)
            let ready = sleepers.filter { $0.value.deadline <= current }
            for key in ready.keys { sleepers.removeValue(forKey: key) }
            return ready.values.map(\.continuation)
        }
        for continuation in due { continuation.resume() }
    }

    private func sleep(until deadline: Date) async throws {
        let token = UUID()
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, any Error>) in
                let wakeNow: Bool = lock.withLock {
                    if current >= deadline { return true }
                    sleepers[token] = (deadline, continuation)
                    return false
                }
                if wakeNow { continuation.resume() }
            }
        } onCancel: {
            let sleeper = lock.withLock { sleepers.removeValue(forKey: token) }
            sleeper?.continuation.resume(throwing: CancellationError())
        }
    }
}

/// Records the broker's presenter calls, which a test takes in order.
actor RecordingApprovalPresenter: ApprovalPresenter {
    enum Call: Equatable, Sendable {
        case present(ApprovalRequest)
        case withdraw(ApprovalRequest)
    }

    private var calls: [Call] = []
    private var taken = 0
    private var waiter: (count: Int, continuation: CheckedContinuation<[Call], Never>)?

    func present(_ request: ApprovalRequest) async { record(.present(request)) }
    func withdraw(_ request: ApprovalRequest) async { record(.withdraw(request)) }

    /// The next `count` calls not yet taken, once they have arrived.
    func next(_ count: Int = 1) async -> [Call] {
        if calls.count - taken >= count { return take(count) }
        return await withCheckedContinuation { waiter = (count, $0) }
    }

    private func record(_ call: Call) {
        calls.append(call)
        guard let waiting = waiter, calls.count - taken >= waiting.count else { return }
        waiter = nil
        waiting.continuation.resume(returning: take(waiting.count))
    }

    private func take(_ count: Int) -> [Call] {
        let slice = Array(calls[taken..<(taken + count)])
        taken += count
        return slice
    }
}

// MARK: - Tests

@Suite("ApprovalBroker")
struct ApprovalBrokerTests {

    private static let draft = ApprovalDraft(
        actor: .agent, agentId: "notifications", caller: "agent", sessionId: UUID(),
        tool: "archive", argumentsJSON: #"{"id":"e1"}"#, reason: "tidy up")

    private let clock = ManualApprovalClock()
    private let presenter = RecordingApprovalPresenter()

    private func makeBroker() async -> ApprovalBroker {
        let broker = ApprovalBroker(clock: clock.approvalClock)
        await broker.setPresenter(presenter)
        return broker
    }

    @Test("open creates a pending request and presents it")
    func testOpenPresents() async {
        let broker = await makeBroker()
        let request = await broker.open(Self.draft, timeout: .seconds(120))
        #expect(request.status == .pending)
        #expect(request.createdAt == clock.now)
        #expect(request.expiresAt == clock.now.addingTimeInterval(120))
        #expect(request.tool == "archive")
        #expect(request.actor == .agent)
        #expect(request.agentId == "notifications")
        #expect(request.reason == "tidy up")
        #expect(request.resolvedAt == nil && request.resolvedBy == nil)
        #expect(await presenter.next() == [.present(request)])
        #expect(await broker.request(request.id) == request)
    }

    @Test("approve resolves the request, wakes the waiter and withdraws it")
    func testApproveResolvesAndWithdraws() async throws {
        let broker = await makeBroker()
        let request = await broker.open(Self.draft, timeout: .seconds(120))
        let waiter = Task { try await broker.wait(request.id) }
        let approved = try await broker.resolve(request.id, approve: true, by: "mike")
        #expect(approved.status == .approved)
        #expect(approved.resolvedBy == "mike")
        #expect(approved.resolvedAt == clock.now)
        #expect(try await waiter.value == approved)
        #expect(await presenter.next(2) == [.present(request), .withdraw(approved)])
        #expect(await broker.pending().isEmpty)
    }

    @Test("deny resolves the request as denied and withdraws it")
    func testDenyResolvesAndWithdraws() async throws {
        let broker = await makeBroker()
        let request = await broker.open(Self.draft, timeout: .seconds(120))
        let denied = try await broker.resolve(request.id, approve: false, by: "notice")
        #expect(denied.status == .denied)
        #expect(denied.resolvedBy == "notice")
        #expect(try await broker.wait(request.id) == denied)
        #expect(await presenter.next(2) == [.present(request), .withdraw(denied)])
    }

    @Test("every waiter on one request gets the result")
    func testSeveralWaitersAllResume() async throws {
        let broker = await makeBroker()
        let request = await broker.open(Self.draft, timeout: .seconds(120))
        let first = Task { try await broker.wait(request.id) }
        let second = Task { try await broker.wait(request.id) }
        _ = await presenter.next()
        let approved = try await broker.resolve(request.id, approve: true, by: "mike")
        #expect(try await first.value == approved)
        #expect(try await second.value == approved)
    }

    @Test("the same decision again returns the request unchanged and withdraws once")
    func testRepeatedApproveIsIdempotent() async throws {
        let broker = await makeBroker()
        let request = await broker.open(Self.draft, timeout: .seconds(120))
        let first = try await broker.resolve(request.id, approve: true, by: "a")
        clock.advance(by: 5)
        let second = try await broker.resolve(request.id, approve: true, by: "b")
        #expect(second == first)
        #expect(second.resolvedBy == "a")
        // Exactly one withdraw: the next call after it is the next request's present.
        let other = await broker.open(Self.draft, timeout: .seconds(120))
        #expect(await presenter.next(3) == [.present(request), .withdraw(first), .present(other)])
    }

    @Test("the other decision throws conflict carrying the unchanged request")
    func testOppositeDecisionIsConflict() async throws {
        let broker = await makeBroker()
        let request = await broker.open(Self.draft, timeout: .seconds(120))
        let approved = try await broker.resolve(request.id, approve: true, by: "a")
        await #expect(throws: ApprovalError.conflict(approved)) {
            try await broker.resolve(request.id, approve: false, by: "b")
        }
        #expect(await broker.request(request.id)?.status == .approved)
    }

    @Test("at the deadline the request expires, the waiter gets it and it is withdrawn")
    func testExpiresAtDeadline() async throws {
        let broker = await makeBroker()
        let request = await broker.open(Self.draft, timeout: .seconds(120))
        let waiter = Task { try await broker.wait(request.id) }
        _ = await presenter.next()
        clock.advance(by: 119)
        #expect(await broker.request(request.id)?.status == .pending)
        clock.advance(by: 1)
        let expired = try await waiter.value
        #expect(expired.status == .expired)
        #expect(expired.resolvedBy == nil)
        #expect(await presenter.next() == [.withdraw(expired)])
        #expect(await broker.pending().isEmpty)
    }

    @Test("answering after the deadline throws expired")
    func testApproveAfterExpiryRefused() async throws {
        let broker = await makeBroker()
        let request = await broker.open(Self.draft, timeout: .seconds(1))
        clock.advance(by: 1)
        let expired = try await broker.wait(request.id)
        #expect(expired.status == .expired)
        await #expect(throws: ApprovalError.expired(expired)) {
            try await broker.resolve(request.id, approve: true, by: "late")
        }
    }

    @Test("cancelling the waiting task expires the request and withdraws it")
    func testCancelledWaiterExpires() async throws {
        let broker = await makeBroker()
        let request = await broker.open(Self.draft, timeout: .seconds(120))
        _ = await presenter.next()
        let waiter = Task { try await broker.wait(request.id) }
        waiter.cancel()
        let result = try await waiter.value
        #expect(result.status == .expired)
        #expect(await presenter.next() == [.withdraw(result)])
        #expect(await broker.request(request.id)?.status == .expired)
    }

    @Test("an unknown id throws notFound")
    func testUnknownIdNotFound() async {
        let broker = await makeBroker()
        let id = UUID()
        await #expect(throws: ApprovalError.notFound(id)) {
            try await broker.resolve(id, approve: true, by: "a")
        }
        await #expect(throws: ApprovalError.notFound(id)) {
            try await broker.wait(id)
        }
        #expect(await broker.request(id) == nil)
    }

    @Test("pending lists the open requests oldest first")
    func testPendingOldestFirst() async throws {
        let broker = await makeBroker()
        let first = await broker.open(Self.draft, timeout: .seconds(120))
        clock.advance(by: 1)
        let second = await broker.open(Self.draft, timeout: .seconds(120))
        clock.advance(by: 1)
        let third = await broker.open(Self.draft, timeout: .seconds(120))
        #expect(await broker.pending().map(\.id) == [first.id, second.id, third.id])
        _ = try await broker.resolve(second.id, approve: false, by: "a")
        #expect(await broker.pending().map(\.id) == [first.id, third.id])
    }

    @Test("the broker keeps the last 256 resolved requests")
    func testResolvedRetentionCapped() async throws {
        let broker = ApprovalBroker(clock: clock.approvalClock)
        var ids: [UUID] = []
        for _ in 0...ApprovalBroker.resolvedRetention {
            let request = await broker.open(Self.draft, timeout: .seconds(120))
            _ = try await broker.resolve(request.id, approve: true, by: "a")
            ids.append(request.id)
        }
        #expect(await broker.pending().isEmpty)
        let oldest = ids[0]
        #expect(await broker.request(oldest) == nil)
        await #expect(throws: ApprovalError.notFound(oldest)) {
            try await broker.resolve(oldest, approve: true, by: "a")
        }
        let recent = try #require(ids.last)
        #expect(await broker.request(recent)?.status == .approved)
        #expect(try await broker.resolve(ids[1], approve: true, by: "b").resolvedBy == "a")
    }
}

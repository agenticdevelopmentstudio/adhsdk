import XCTest
@testable import AgenticDeveloperHubSDK

private final class DelegateBox: @unchecked Sendable {
    private let lock = NSLock()
    private var calls: [DeviceDelegateCall] = []
    func add(_ call: DeviceDelegateCall) { lock.lock(); calls.append(call); lock.unlock() }
    var all: [DeviceDelegateCall] { lock.lock(); defer { lock.unlock() }; return calls }
}

/// A coordinator over a fake adh that streams `blocks` and accepts tool results.
@MainActor
private func makeDelegateFixture(
    delegate: DeviceDelegateHandler?,
    tools: DeviceToolHandler? = nil,
    blocks: [(String, String)]
) -> Fixture {
    let requests = RequestLog()
    let authorize: Authorize = { request in
        requests.record(request)
        let path = request.url?.path ?? ""
        if path.hasSuffix("/v1/chats") {
            return AuthorizedResponse(statusCode: 200, body: AsyncThrowingStream { c in
                c.yield(Data(#"{"id":"conv-1"}"#.utf8))
                c.finish()
            })
        }
        if path.hasSuffix("/tool_results") {
            return AuthorizedResponse(statusCode: 202, body: AsyncThrowingStream { c in
                c.yield(Data(#"{"object":"tool_result","accepted":true}"#.utf8))
                c.finish()
            })
        }
        return AuthorizedResponse(statusCode: 200, body: sse(blocks))
    }
    let statuses = StatusLog()
    let coordinator = PersonaChatCoordinator(options: PersonaChatCoordinatorOptions(
        personaSlug: "aria",
        baseURL: URL(string: "https://adh.test/api")!,
        authorize: authorize,
        onStatus: { statuses.record($0) },
        deviceID: "mac-1",
        deviceTools: tools,
        deviceDelegate: delegate
    ))
    let collector = EventCollector()
    let pump = Task { await collector.consume(coordinator.inboundEvents) }
    return Fixture(coordinator: coordinator, requests: requests, statuses: statuses, collector: collector, pump: pump)
}

private func waitForPost(_ requests: RequestLog, timeout: TimeInterval = 2) async -> URLRequest? {
    let deadline = Date().addingTimeInterval(timeout)
    while Date() < deadline {
        if let post = requests.requests(matching: "/tool_results").first { return post }
        try? await Task.sleep(nanoseconds: 2_000_000)
    }
    return nil
}

private func jsonObject(_ data: Data?) throws -> [String: Any] {
    let data = try XCTUnwrap(data)
    return try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
}

@MainActor
final class PersonaChatDeviceDelegateTests: XCTestCase {
    private static let call =
        #"{"callId":"d1","role":"researcher","providerKind":"anthropic","model":"claude-haiku-4-5","task":"Find it\n\nContext:\nthe notes"}"#

    private func blocks(_ call: String) -> [(String, String)] {
        [("device_delegate", call), ("done", "{}")]
    }

    func test_camelCaseCallReachesHandlerAndAnswerPostsTextAndUsage() async throws {
        let seen = DelegateBox()
        let f = makeDelegateFixture(
            delegate: { call in
                seen.add(call)
                return .answer(text: "found it", usage: [
                    DeviceUsageEntry(providerKind: "anthropic", model: "claude-haiku-4-5", inputTokens: 120, outputTokens: 30),
                ])
            },
            blocks: blocks(Self.call)
        )
        defer { f.tearDown() }
        _ = try await f.coordinator.send(text: "hi", attachments: [])
        let posted = await waitForPost(f.requests)
        let post = try XCTUnwrap(posted)

        XCTAssertEqual(seen.all, [DeviceDelegateCall(
            callID: "d1",
            role: "researcher",
            providerKind: "anthropic",
            model: "claude-haiku-4-5",
            task: "Find it\n\nContext:\nthe notes"
        )])
        XCTAssertEqual(post.url?.absoluteString, "https://adh.test/api/v1/chats/conv-1/tool_results")
        let body = try jsonObject(post.httpBody)
        XCTAssertEqual(body["call_id"] as? String, "d1")
        let result = try XCTUnwrap(body["result"] as? [String: Any])
        XCTAssertEqual(result["ok"] as? Bool, true)
        XCTAssertEqual((result["data"] as? [String: Any])?["text"] as? String, "found it")
        let usage = try XCTUnwrap(body["usage"] as? [[String: Any]])
        XCTAssertEqual(usage.count, 1)
        XCTAssertEqual(usage[0]["provider_kind"] as? String, "anthropic")
        XCTAssertEqual(usage[0]["model"] as? String, "claude-haiku-4-5")
        XCTAssertEqual(usage[0]["input_tokens"] as? Int, 120)
        XCTAssertEqual(usage[0]["output_tokens"] as? Int, 30)
        XCTAssertNil(usage[0]["role"])
        XCTAssertNil(usage[0]["cache_read_tokens"])
    }

    func test_snakeCaseCallAlsoDecodes() async throws {
        let seen = DelegateBox()
        let f = makeDelegateFixture(
            delegate: { call in
                seen.add(call)
                return .answer(text: "ok")
            },
            blocks: blocks(#"{"call_id":"d2","role":"writer","provider_kind":"openai","model":"gpt-5","task":"t"}"#)
        )
        defer { f.tearDown() }
        _ = try await f.coordinator.send(text: "hi", attachments: [])
        let posted = await waitForPost(f.requests)
        XCTAssertEqual(
            seen.all.first,
            DeviceDelegateCall(callID: "d2", role: "writer", providerKind: "openai", model: "gpt-5", task: "t")
        )
        let body = try jsonObject(try XCTUnwrap(posted).httpBody)
        XCTAssertEqual(body["call_id"] as? String, "d2")
        XCTAssertEqual((body["result"] as? [String: Any])?["ok"] as? Bool, true)
    }

    /// A call id is enough to answer, so a null, missing or non-string role,
    /// model or task decodes as empty and the call still reaches the handler.
    func test_callWithNullOrMissingFieldsStillReachesHandler() async throws {
        let seen = DelegateBox()
        let f = makeDelegateFixture(
            delegate: { call in
                seen.add(call)
                return .answer(text: "ok")
            },
            blocks: blocks(#"{"callId":"d7","providerKind":"openai","role":7,"model":null}"#)
        )
        defer { f.tearDown() }
        _ = try await f.coordinator.send(text: "hi", attachments: [])
        let posted = await waitForPost(f.requests)
        let body = try jsonObject(try XCTUnwrap(posted).httpBody)
        XCTAssertEqual(body["call_id"] as? String, "d7")
        XCTAssertEqual(
            seen.all,
            [DeviceDelegateCall(callID: "d7", role: "", providerKind: "openai", model: "", task: "")]
        )
    }

    func test_noHandlerPostsNoHandlerFailureWithoutUsage() async throws {
        let f = makeDelegateFixture(delegate: nil, blocks: blocks(Self.call))
        defer { f.tearDown() }
        _ = try await f.coordinator.send(text: "hi", attachments: [])
        let posted = await waitForPost(f.requests)
        let body = try jsonObject(try XCTUnwrap(posted).httpBody)
        let result = try XCTUnwrap(body["result"] as? [String: Any])
        XCTAssertEqual(result["ok"] as? Bool, false)
        XCTAssertEqual(result["code"] as? String, "no_handler")
        XCTAssertNil(body["usage"])
    }

    /// A delegation and a device tool are separate handlers: a device tool
    /// handler alone does not answer a delegation.
    func test_deviceToolHandlerDoesNotAnswerADelegation() async throws {
        let f = makeDelegateFixture(
            delegate: nil,
            tools: { _ in .success(json: Data(#"{"text":"wrong"}"#.utf8)) },
            blocks: blocks(Self.call)
        )
        defer { f.tearDown() }
        _ = try await f.coordinator.send(text: "hi", attachments: [])
        let posted = await waitForPost(f.requests)
        let result = try XCTUnwrap(try jsonObject(try XCTUnwrap(posted).httpBody)["result"] as? [String: Any])
        XCTAssertEqual(result["code"] as? String, "no_handler")
    }

    func test_failureCarriesItsCodeAndUsage() async throws {
        let f = makeDelegateFixture(
            delegate: { _ in
                .failure(error: "the model failed", code: "sub_turn_failed", usage: [
                    DeviceUsageEntry(
                        role: "researcher",
                        providerKind: "anthropic",
                        model: "claude-haiku-4-5",
                        inputTokens: 10,
                        outputTokens: 0,
                        partial: true
                    ),
                ])
            },
            blocks: blocks(Self.call)
        )
        defer { f.tearDown() }
        _ = try await f.coordinator.send(text: "hi", attachments: [])
        let posted = await waitForPost(f.requests)
        let body = try jsonObject(try XCTUnwrap(posted).httpBody)
        let result = try XCTUnwrap(body["result"] as? [String: Any])
        XCTAssertEqual(result["ok"] as? Bool, false)
        XCTAssertEqual(result["code"] as? String, "sub_turn_failed")
        let usage = try XCTUnwrap(body["usage"] as? [[String: Any]])
        XCTAssertEqual(usage.first?["role"] as? String, "researcher")
        XCTAssertEqual(usage.first?["partial"] as? Bool, true)
    }

    func test_usageIsCappedAt32Entries() throws {
        let entries = (0..<40).map { _ in
            DeviceUsageEntry(providerKind: "openai", model: "gpt-5", inputTokens: 1, outputTokens: 1)
        }
        let data = try XCTUnwrap(DeviceToolResultBody.encode(
            callID: "d3",
            result: .success(json: Data(#"{"text":"x"}"#.utf8)),
            usage: entries
        ))
        let usage = try XCTUnwrap(try jsonObject(data)["usage"] as? [[String: Any]])
        XCTAssertEqual(usage.count, 32)
        // The 8 past the cap are folded into the last entry, so the total is kept.
        XCTAssertEqual(usage.compactMap { $0["input_tokens"] as? Int }.reduce(0, +), 40)
        XCTAssertEqual(usage[31]["input_tokens"] as? Int, 9)
        XCTAssertEqual(usage[31]["output_tokens"] as? Int, 9)
    }

    /// Each entry past the cap goes into the last kept entry of its own
    /// provider and model, or into the last entry when none matches.
    func test_foldingSumsPerProviderAndModel() {
        let haiku = DeviceUsageEntry(providerKind: "anthropic", model: "claude-haiku-4-5", inputTokens: 1, outputTokens: 1)
        let gpt = DeviceUsageEntry(providerKind: "openai", model: "gpt-5", inputTokens: 1, outputTokens: 1)
        var entries = [haiku] + Array(repeating: gpt, count: 31)
        entries.append(DeviceUsageEntry(
            providerKind: "anthropic", model: "claude-haiku-4-5",
            inputTokens: 10, outputTokens: 20, cacheReadTokens: 5, partial: true
        ))
        entries.append(DeviceUsageEntry(providerKind: "gemini", model: "gemini-2.5-pro", inputTokens: 100, outputTokens: 200))
        let (capped, unmatched) = DeviceToolResultBody.capped(entries)
        XCTAssertEqual(capped.count, 32)
        XCTAssertEqual(unmatched, 1)
        XCTAssertEqual(capped[0].inputTokens, 11)
        XCTAssertEqual(capped[0].outputTokens, 21)
        XCTAssertEqual(capped[0].cacheReadTokens, 5)
        XCTAssertEqual(capped[0].partial, true)
        XCTAssertEqual(capped[31].model, "gpt-5")
        XCTAssertEqual(capped[31].inputTokens, 101)
        XCTAssertNil(capped[31].cacheReadTokens)
        XCTAssertEqual(DeviceToolResultBody.capped(Array(entries.prefix(32))).entries, Array(entries.prefix(32)))
    }

    func test_oversizeAnswerFallsBackAndKeepsUsage() throws {
        let entry = DeviceUsageEntry(providerKind: "openai", model: "gpt-5", inputTokens: 5, outputTokens: 5)
        let answer = DeviceDelegateAnswer.answer(text: String(repeating: "x", count: 70_000), usage: [entry])
        let data = try XCTUnwrap(DeviceToolResultBody.encode(callID: "d4", result: answer.result, usage: answer.usage))
        let body = try jsonObject(data)
        let result = try XCTUnwrap(body["result"] as? [String: Any])
        XCTAssertEqual(result["code"] as? String, "result_too_large")
        // Shared with device tools, so the message names no tool.
        XCTAssertEqual(result["error"] as? String, "The result was too large or not valid JSON.")
        XCTAssertEqual((body["usage"] as? [[String: Any]])?.count, 1)
    }

    /// adh refuses the whole post over one bad usage entry, so entries are
    /// brought within its limits and the answer always goes through.
    func test_usageIsClampedToAdhsLimits() throws {
        let entries = [
            DeviceUsageEntry(
                role: "Not A Role",
                providerKind: "openai",
                model: "  " + String(repeating: "m", count: 250) + "  ",
                inputTokens: -1,
                outputTokens: 20_000_000,
                cacheReadTokens: -5,
                reasoningTokens: 7
            ),
            DeviceUsageEntry(role: "researcher", providerKind: "anthropic", model: "claude-haiku-4-5", inputTokens: 3, outputTokens: 4),
            DeviceUsageEntry(providerKind: "mistral", model: "large", inputTokens: 1, outputTokens: 1),
            DeviceUsageEntry(providerKind: "gemini", model: "   ", inputTokens: 1, outputTokens: 1),
        ]
        let data = try XCTUnwrap(DeviceToolResultBody.encode(
            callID: "d6",
            result: .success(json: Data(#"{"text":"x"}"#.utf8)),
            usage: entries
        ))
        let body = try jsonObject(data)
        XCTAssertEqual((body["result"] as? [String: Any])?["ok"] as? Bool, true)
        let usage = try XCTUnwrap(body["usage"] as? [[String: Any]])
        XCTAssertEqual(usage.count, 2)
        XCTAssertNil(usage[0]["role"])
        XCTAssertEqual(usage[0]["model"] as? String, String(repeating: "m", count: 200))
        XCTAssertEqual(usage[0]["input_tokens"] as? Int, 0)
        XCTAssertEqual(usage[0]["output_tokens"] as? Int, 10_000_000)
        XCTAssertEqual(usage[0]["cache_read_tokens"] as? Int, 0)
        XCTAssertEqual(usage[0]["reasoning_tokens"] as? Int, 7)
        XCTAssertEqual(usage[1]["role"] as? String, "researcher")
        XCTAssertEqual(usage[1]["provider_kind"] as? String, "anthropic")
    }

    func test_roleValidationMatchesAdh() {
        XCTAssertTrue(DeviceUsageEntry.isValidRole("a"))
        XCTAssertTrue(DeviceUsageEntry.isValidRole("re_search-er2"))
        XCTAssertTrue(DeviceUsageEntry.isValidRole("a" + String(repeating: "b", count: 31)))
        XCTAssertFalse(DeviceUsageEntry.isValidRole(""))
        XCTAssertFalse(DeviceUsageEntry.isValidRole("1abc"))
        XCTAssertFalse(DeviceUsageEntry.isValidRole("Writer"))
        XCTAssertFalse(DeviceUsageEntry.isValidRole("a" + String(repeating: "b", count: 32)))
    }

    /// Starts a delegation held open by `gate`, destroys the coordinator
    /// while it waits, then releases it to answer with `usage`.
    private func destroyDuringDelegation(usage: [DeviceUsageEntry]) async throws -> (Fixture, ToolGate) {
        let gate = ToolGate()
        let f = makeDelegateFixture(
            delegate: { _ in
                gate.markStarted()
                while !gate.isReleased { try? await Task.sleep(nanoseconds: 1_000_000) }
                gate.recordCancelled(Task.isCancelled)
                return .answer(text: "late answer", usage: usage)
            },
            blocks: blocks(Self.call)
        )
        _ = try await f.coordinator.send(text: "hi", attachments: [])
        let deadline = Date().addingTimeInterval(2)
        while !gate.started && Date() < deadline { try? await Task.sleep(nanoseconds: 1_000_000) }
        XCTAssertTrue(gate.started)
        f.coordinator.destroy()
        gate.release()
        return (f, gate)
    }

    /// Usage outlives destroy(): the tokens were spent, so a delegation that
    /// answers after destroy() posts a `cancelled` failure with its usage and
    /// without its answer.
    func test_destroyedDelegationStillPostsItsUsageAsCancelled() async throws {
        let (f, gate) = try await destroyDuringDelegation(usage: [
            DeviceUsageEntry(providerKind: "anthropic", model: "claude-haiku-4-5", inputTokens: 30_000, outputTokens: 500),
        ])
        defer { f.tearDown() }
        let posted = await waitForPost(f.requests)
        XCTAssertEqual(gate.sawCancellation, true)
        let body = try jsonObject(try XCTUnwrap(posted).httpBody)
        XCTAssertEqual(body["call_id"] as? String, "d1")
        let result = try XCTUnwrap(body["result"] as? [String: Any])
        XCTAssertEqual(result["ok"] as? Bool, false)
        XCTAssertEqual(result["code"] as? String, "cancelled")
        XCTAssertNil(result["data"])
        let usage = try XCTUnwrap(body["usage"] as? [[String: Any]])
        XCTAssertEqual(usage.first?["input_tokens"] as? Int, 30_000)
    }

    func test_destroyedDelegationWithoutUsagePostsNothing() async throws {
        let (f, gate) = try await destroyDuringDelegation(usage: [])
        defer { f.tearDown() }
        try? await Task.sleep(nanoseconds: 100_000_000)
        XCTAssertEqual(gate.sawCancellation, true)
        XCTAssertTrue(f.requests.requests(matching: "/tool_results").isEmpty)
    }

    func test_toolCallBodyNeverCarriesUsage() throws {
        let data = try XCTUnwrap(DeviceToolResultBody.encode(callID: "c1", result: .success()))
        XCTAssertNil(try jsonObject(data)["usage"])
    }

    func test_callMissingProviderKindIsIgnored() async throws {
        let seen = DelegateBox()
        let f = makeDelegateFixture(
            delegate: { call in
                seen.add(call)
                return .answer(text: "x")
            },
            blocks: blocks(#"{"callId":"d5","role":"r","model":"m","task":"t"}"#)
        )
        defer { f.tearDown() }
        _ = try await f.coordinator.send(text: "hi", attachments: [])
        await f.collector.waitForTurnEnd()
        // The block is read before `done`, so by the turn's end a dispatched
        // call would already be running or finished. None ran, none is
        // running, and nothing was posted, so the block was ignored rather
        // than slow.
        XCTAssertEqual(f.coordinator.runningDeviceCalls, 0)
        XCTAssertTrue(seen.all.isEmpty)
        try? await Task.sleep(nanoseconds: 50_000_000)
        XCTAssertTrue(seen.all.isEmpty)
        XCTAssertTrue(f.requests.requests(matching: "/tool_results").isEmpty)
    }
}

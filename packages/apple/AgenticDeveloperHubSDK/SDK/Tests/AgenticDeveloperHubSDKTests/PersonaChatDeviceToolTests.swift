import XCTest
@testable import AgenticDeveloperHubSDK

private struct FakeCredentials: PersonaChatCredentials {
    let token: String?
    func bearerToken() async -> String? { token }
}

private final class CallBox: @unchecked Sendable {
    private let lock = NSLock()
    private var calls: [DeviceToolCall] = []
    func add(_ call: DeviceToolCall) { lock.lock(); calls.append(call); lock.unlock() }
    var all: [DeviceToolCall] { lock.lock(); defer { lock.unlock() }; return calls }
}

/// Holds a device tool open until the test releases it, and records whether
/// the tool's task had been cancelled by then.
private final class ToolGate: @unchecked Sendable {
    private let lock = NSLock()
    private var _started = false
    private var _released = false
    private var _cancelled: Bool?
    func markStarted() { lock.lock(); _started = true; lock.unlock() }
    func release() { lock.lock(); _released = true; lock.unlock() }
    func recordCancelled(_ value: Bool) { lock.lock(); _cancelled = value; lock.unlock() }
    var started: Bool { lock.lock(); defer { lock.unlock() }; return _started }
    var isReleased: Bool { lock.lock(); defer { lock.unlock() }; return _released }
    var sawCancellation: Bool? { lock.lock(); defer { lock.unlock() }; return _cancelled }
}

/// Builds a coordinator over a fake adh that accepts tool results. When
/// `credentials` is set the fake attaches the bearer header the way the
/// credentials initializer's transport does.
@MainActor
private func makeDeviceFixture(
    deviceID: String? = "mac-1",
    tools: DeviceToolHandler?,
    credentials: (any PersonaChatCredentials)? = nil,
    blocks: [(String, String)]
) -> Fixture {
    let requests = RequestLog()
    let authorize: Authorize = { original in
        var request = original
        if let token = await credentials?.bearerToken() {
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }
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
        deviceID: deviceID,
        deviceTools: tools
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
final class PersonaChatDeviceToolTests: XCTestCase {
    private static let call = #"{"callId":"c1","name":"read_clipboard","arguments":"{\"a\":1}","requiresApproval":true}"#

    private func blocks(_ call: String) -> [(String, String)] {
        [("device_tool_call", call), ("done", "{}")]
    }

    func test_deviceIDIsSentWhenSet() async throws {
        let f = makeDeviceFixture(tools: nil, blocks: [("done", "{}")])
        defer { f.tearDown() }
        _ = try await f.coordinator.send(text: "hi", attachments: [])
        await f.collector.waitForTurnEnd()
        let body = try jsonObject(f.requests.requests(matching: "/messages").first?.httpBody)
        XCTAssertEqual(body["device_id"] as? String, "mac-1")
    }

    func test_deviceIDIsOmittedWhenNil() async throws {
        let f = makeDeviceFixture(deviceID: nil, tools: nil, blocks: [("done", "{}")])
        defer { f.tearDown() }
        _ = try await f.coordinator.send(text: "hi", attachments: [])
        await f.collector.waitForTurnEnd()
        let body = try jsonObject(f.requests.requests(matching: "/messages").first?.httpBody)
        XCTAssertNil(body["device_id"])
    }

    func test_camelCaseCallReachesHandlerAndResultPostsSnakeCase() async throws {
        let seen = CallBox()
        let f = makeDeviceFixture(
            tools: { call in
                seen.add(call)
                return .success(json: Data(#"{"text":"hello"}"#.utf8))
            },
            blocks: blocks(Self.call)
        )
        defer { f.tearDown() }
        _ = try await f.coordinator.send(text: "hi", attachments: [])
        let posted = await waitForPost(f.requests)
        let post = try XCTUnwrap(posted)

        XCTAssertEqual(
            seen.all,
            [DeviceToolCall(callID: "c1", name: "read_clipboard", arguments: #"{"a":1}"#, requiresApproval: true)]
        )
        XCTAssertEqual(post.url?.absoluteString, "https://adh.test/api/v1/chats/conv-1/tool_results")
        XCTAssertEqual(post.httpMethod, "POST")
        let body = try jsonObject(post.httpBody)
        XCTAssertEqual(body["call_id"] as? String, "c1")
        let result = try XCTUnwrap(body["result"] as? [String: Any])
        XCTAssertEqual(result["ok"] as? Bool, true)
        XCTAssertEqual((result["data"] as? [String: Any])?["text"] as? String, "hello")
    }

    func test_snakeCaseCallAlsoDecodes() async throws {
        let seen = CallBox()
        let f = makeDeviceFixture(
            tools: { call in
                seen.add(call)
                return .success()
            },
            blocks: blocks(#"{"call_id":"c2","name":"t","arguments":"{}","requires_approval":true}"#)
        )
        defer { f.tearDown() }
        _ = try await f.coordinator.send(text: "hi", attachments: [])
        _ = await waitForPost(f.requests)
        XCTAssertEqual(
            seen.all.first,
            DeviceToolCall(callID: "c2", name: "t", arguments: "{}", requiresApproval: true)
        )
    }

    func test_noHandlerPostsNoHandlerFailure() async throws {
        let f = makeDeviceFixture(tools: nil, blocks: blocks(Self.call))
        defer { f.tearDown() }
        _ = try await f.coordinator.send(text: "hi", attachments: [])
        let posted = await waitForPost(f.requests)
        let post = try XCTUnwrap(posted)
        let result = try XCTUnwrap(try jsonObject(post.httpBody)["result"] as? [String: Any])
        XCTAssertEqual(result["ok"] as? Bool, false)
        XCTAssertEqual(result["code"] as? String, "no_handler")
        XCTAssertNotNil(result["error"] as? String)
    }

    func test_bearerTokenAppearsOnRequests() async throws {
        let f = makeDeviceFixture(
            tools: nil,
            credentials: FakeCredentials(token: "secret"),
            blocks: blocks(Self.call)
        )
        defer { f.tearDown() }
        _ = try await f.coordinator.send(text: "hi", attachments: [])
        _ = await waitForPost(f.requests)
        let all = f.requests.all
        XCTAssertGreaterThanOrEqual(all.count, 3)
        for request in all {
            XCTAssertEqual(request.value(forHTTPHeaderField: "Authorization"), "Bearer secret")
        }
    }

    func test_oversizeResultPostsResultTooLarge() async throws {
        let big = "\"" + String(repeating: "x", count: 70_000) + "\""
        let f = makeDeviceFixture(
            tools: { _ in .success(json: Data(big.utf8)) },
            blocks: blocks(Self.call)
        )
        defer { f.tearDown() }
        _ = try await f.coordinator.send(text: "hi", attachments: [])
        let posted = await waitForPost(f.requests)
        let post = try XCTUnwrap(posted)
        let result = try XCTUnwrap(try jsonObject(post.httpBody)["result"] as? [String: Any])
        XCTAssertEqual(result["ok"] as? Bool, false)
        XCTAssertEqual(result["code"] as? String, "result_too_large")
    }

    func test_longErrorIsTruncatedTo4000() async throws {
        let f = makeDeviceFixture(
            tools: { _ in .failure(error: String(repeating: "e", count: 5000), code: "boom") },
            blocks: blocks(Self.call)
        )
        defer { f.tearDown() }
        _ = try await f.coordinator.send(text: "hi", attachments: [])
        let posted = await waitForPost(f.requests)
        let post = try XCTUnwrap(posted)
        let result = try XCTUnwrap(try jsonObject(post.httpBody)["result"] as? [String: Any])
        XCTAssertEqual((result["error"] as? String)?.count, 4000)
        XCTAssertEqual(result["code"] as? String, "boom")
    }

    func test_destroyCancelsARunningToolAndNothingIsPosted() async throws {
        let gate = ToolGate()
        let f = makeDeviceFixture(
            tools: { _ in
                gate.markStarted()
                while !gate.isReleased { try? await Task.sleep(nanoseconds: 1_000_000) }
                gate.recordCancelled(Task.isCancelled)
                return .success()
            },
            blocks: blocks(Self.call)
        )
        defer { f.tearDown() }
        _ = try await f.coordinator.send(text: "hi", attachments: [])
        let deadline = Date().addingTimeInterval(2)
        while !gate.started && Date() < deadline { try? await Task.sleep(nanoseconds: 1_000_000) }
        XCTAssertTrue(gate.started)

        f.coordinator.destroy()
        gate.release()
        try? await Task.sleep(nanoseconds: 100_000_000)

        XCTAssertEqual(gate.sawCancellation, true)
        XCTAssertTrue(f.requests.requests(matching: "/tool_results").isEmpty)
    }

    func test_malformedCallIsIgnored() async throws {
        let f = makeDeviceFixture(tools: nil, blocks: blocks(#"{"nope":1}"#))
        defer { f.tearDown() }
        _ = try await f.coordinator.send(text: "hi", attachments: [])
        await f.collector.waitForTurnEnd()
        try? await Task.sleep(nanoseconds: 50_000_000)
        XCTAssertTrue(f.requests.requests(matching: "/tool_results").isEmpty)
    }
}

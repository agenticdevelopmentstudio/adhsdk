import Testing

#if canImport(FoundationEssentials)
import FoundationEssentials
#else
import Foundation
#endif

@testable import AgenticDeveloperHubClient

/// `expand[]` swaps an id for the object it names, so the `/v1` spec types an expandable
/// `*_id` field as the id or its object (an `anyOf`, as Stripe does). `Workspace.default_ecosystem_id`
/// is the field `GET /v1/workspaces?expand[]=data.default_ecosystem_id` expands.
@Suite("expandable ids")
struct ExpandableIdTests {

    private static let ecosystem = """
        {"object":"ecosystem","id":"eco_1","owner_id":"usr_1","owner_kind":"user","slug":"home",
         "name":"Home","description":"","region":"us","dedicated_db_connection_id":null,
         "primary_domain":"","created":1,"updated":2,"is_deleted":false,"is_default":true,
         "type":"workspace","namespace_id":null,"parent_id":null,"archived_at":null,
         "is_infrastructure":true,
         "auth_settings":{"signup_mode":"invite_only","login_enabled":true,"password_enabled":true,
                          "allowed_providers":null,"login_allowed_emails":null},
         "client_auth":{"settings":{"signup_mode":"open","login_enabled":true,"password_enabled":false,
                                    "allowed_providers":["github"],"login_allowed_emails":null},
                        "registration":null,"providers":[{"slug":"github","name":"GitHub"}]}}
        """

    private func workspace(_ defaultEcosystem: String) throws -> Components.Schemas.Workspace {
        let json = """
            {"slug":"mike","name":"Mike","type":"individual",
             "default_ecosystem_id":\(defaultEcosystem),"hub_ecosystem_id":null}
            """
        return try JSONDecoder().decode(Components.Schemas.Workspace.self, from: Data(json.utf8))
    }

    @Test("an unexpanded id decodes as the id")
    func id() throws {
        let field = try #require(try workspace(#""eco_1""#).defaultEcosystemId)
        #expect(field.value1 == "eco_1")
        #expect(field.value2 == nil)
    }

    @Test("an expanded id decodes as the object")
    func object() throws {
        let field = try #require(try workspace(Self.ecosystem).defaultEcosystemId)
        #expect(field.value1 == nil)
        #expect(field.value2?.value1.id == "eco_1")
        #expect(field.value2?.value1.slug == "home")
        // The allOf's second part: the strict first part must not refuse its keys.
        #expect(field.value2?.value2.authSettings?.signupMode == .inviteOnly)
        #expect(field.value2?.value2.clientAuth?.providers.first?.slug == "github")
    }

    @Test("a null id decodes as nil")
    func null() throws {
        #expect(try workspace("null").defaultEcosystemId == nil)
    }

    private func site(address: String) throws -> Components.Schemas.Site {
        let json = """
            {"id":"6f1c2a52-0000-4000-8000-000000000001","ecosystem_id":"6f1c2a52-0000-4000-8000-000000000002",
             "owner":{"kind":"customer","id":"6f1c2a52-0000-4000-8000-000000000003"},
             "address":\(address),"slug":"status","title":"Status","description":"",
             "template_key":null,"theme_key":null,"color_mode":"system","visibility":"hub",
             "state":"active","revision":1,
             "lifespan":{"inactive_after_minutes":null,"restart_on_push":true,"archive_after_minutes":null},
             "last_activity_at":null,"state_changed_at":null,
             "schedule":{"inactivates_at":null,"archives_at":null,"deletes_at":null},
             "created_by":"6f1c2a52-0000-4000-8000-000000000004","created":1,"updated":2}
            """
        return try JSONDecoder().decode(Components.Schemas.Site.self, from: Data(json.utf8))
    }

    /// `Site.address` is a `$ref` with a sibling `nullable: true`: null when the site's
    /// ecosystem is a workspace whose owner has no slug. OpenAPIKit already reads that as
    /// an optional, so this pins it rather than fixing it.
    @Test("a site's null address decodes as nil")
    func nullAddress() throws {
        #expect(try site(address: "null").address == nil)
        let served = #"{"ecosystem":"mike","site":"status","path":"/mike/sites/status"}"#
        #expect(try site(address: served).address?.path == "/mike/sites/status")
    }

    private func memory(embedding: String) throws -> Components.Schemas.MemoryObject {
        let json = """
            {"object":"memory","id":"mem_1","ecosystem_id":"eco_1","owner_kind":"user","owner_id":"usr_1",
             "deleted_at":null,"persona_id":"6f1c2a52-0000-4000-8000-000000000005","scope":"ecosystem","slug":"m","memory_type":"fact",
             "description":"","body":"b","subject_table":null,"subject_id":null,"status":"active",
             "supersedes_id":null,"source":"user","confidence":1,"tags":[],"valid_from":null,
             "valid_to":null,"recall_count":0,"last_recalled_at":null,
             "semantic_embedding":\(embedding),"semantic_stamp":null,"semantic_source":null,
             "created":1,"updated":2,"sync_version":1,"sync_stamped_at":null,"sync_txid":1}
            """
        return try JSONDecoder().decode(Components.Schemas.MemoryObject.self, from: Data(json.utf8))
    }

    /// `memory_id` expands to a MemoryObject, whose `semantic_embedding` is
    /// `anyOf [array, null]`: the generator dropped that property, and the strict
    /// object then refused the key.
    @Test("a memory's nullable embedding decodes as nil or the vector")
    func nullableEmbedding() throws {
        #expect(try memory(embedding: "null").semanticEmbedding == nil)
        let vector = "[" + Array(repeating: "0.5", count: 256).joined(separator: ",") + "]"
        #expect(try memory(embedding: vector).semanticEmbedding?.count == 256)
    }
}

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
         "is_infrastructure":true}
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
    }

    @Test("a null id decodes as nil")
    func null() throws {
        #expect(try workspace("null").defaultEcosystemId == nil)
    }
}

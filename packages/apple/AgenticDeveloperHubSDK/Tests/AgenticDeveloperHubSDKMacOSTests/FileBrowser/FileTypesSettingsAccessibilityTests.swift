import Testing

@testable import AgenticDeveloperHubSDKMacOS

/// The File Types panel's controls are addressed by name, never by the SF
/// Symbol SwiftUI would otherwise report, which every row of a kind shares.
@Suite("FileTypesSettingsView accessibility")
struct FileTypesSettingsAccessibilityTests {

    private typealias Ids = FileTypesSettingsView.AccessibilityID

    @Test("the search field and the add button have fixed identifiers")
    func fixedIdentifiers() {
        #expect(Ids.search == "settings.file-types.search")
        #expect(Ids.addCustomType == "settings.file-types.add")
    }

    @Test("a row's icon and remove button are scoped under the row")
    func rowIdentifiers() {
        let custom = Ids.customRowID(fileExtension: "foo")
        #expect(Ids.icon(rowID: custom) == "settings.file-types.custom-foo.icon")
        #expect(Ids.remove(rowID: custom) == "settings.file-types.custom-foo.remove")
        #expect(Ids.icon(rowID: "builtin-swift-swift") == "settings.file-types.builtin-swift-swift.icon")
        #expect(Ids.icon(rowID: "builtin-c-h") != Ids.icon(rowID: "builtin-cpp-h"),
                "two languages claiming one extension still get two icons")
    }
}

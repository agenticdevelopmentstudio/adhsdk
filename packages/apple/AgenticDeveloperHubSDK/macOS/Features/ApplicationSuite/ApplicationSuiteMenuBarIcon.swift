import AppKit

/// One icon a host offers for its status item: an id (`colour`), the name
/// the chooser shows and reads out (`Colour`), its image, and whether the
/// image is a template the menu bar tints (a single-colour icon).
public struct ApplicationSuiteMenuBarIcon: @unchecked Sendable, Equatable {

    /// The icon's id: stored as the choice, and the last segment of its
    /// chooser button's identifier, `settings.general.menu-bar-icon.<id>`.
    public let id: String

    /// The icon's name, shown under its button and read as its label.
    public let name: String

    /// The image the status item shows.
    public let image: NSImage

    /// Whether the menu bar tints the image to match the bar (a template).
    public let isTemplate: Bool

    public init(id: String, name: String, image: NSImage, isTemplate: Bool) {
        self.id = id
        self.name = name
        self.image = image
        self.isTemplate = isTemplate
    }

    /// The image sized and marked for the menu bar (18 points high).
    @MainActor
    public var statusItemImage: NSImage {
        let copy = image.copy() as? NSImage ?? image
        let height: CGFloat = 18
        if copy.size.height > 0 {
            copy.size = NSSize(width: copy.size.width * height / copy.size.height, height: height)
        }
        copy.isTemplate = isTemplate
        return copy
    }

    public static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.id == rhs.id && lhs.name == rhs.name && lhs.isTemplate == rhs.isTemplate && lhs.image === rhs.image
    }
}

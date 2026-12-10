import AppKit
import AgenticDeveloperHubSDKCore
import AgenticDeveloperHubSDKCoreMacOS

extension ComposableSettings {

    @MainActor
    public class HeaderView: NSView, SettingsViewProtocol {
        public let titleLabel: ThemedLabel

        public init(title: String) {
            self.titleLabel = ThemedLabel(string: title, role: .secondaryText, textRole: .caption)
            super.init(frame: .zero)
            self.translatesAutoresizingMaskIntoConstraints = false

            self.titleLabel.translatesAutoresizingMaskIntoConstraints = false
            // A long caption wraps rather than setting its own width: as a
            // single line it reported its whole length as its width, so at the
            // larger text sizes one long help topic title pushed the help
            // drawer wider than its window and into horizontal scrolling.
            self.titleLabel.cell?.wraps = true
            self.titleLabel.cell?.usesSingleLineMode = false
            self.titleLabel.lineBreakMode = .byWordWrapping
            self.titleLabel.maximumNumberOfLines = 0
            self.titleLabel.setContentCompressionResistancePriority(.required, for: .vertical)
            self.titleLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
            self.titleLabel.setContentHuggingPriority(.defaultLow, for: .horizontal)
            self.addSubview(self.titleLabel)

            NSLayoutConstraint.activate([
                self.titleLabel.topAnchor.constraint(equalTo: self.topAnchor),
                self.titleLabel.leadingAnchor.constraint(equalTo: self.leadingAnchor),
                self.titleLabel.trailingAnchor.constraint(equalTo: self.trailingAnchor),
                self.titleLabel.bottomAnchor.constraint(equalTo: self.bottomAnchor)
            ])
        }

        public override init(frame frameRect: NSRect) {
            fatalError("init(frame frameRect: NSRect")
        }

        required init?(coder: NSCoder) {
            fatalError("init(coder:) has not been implemented")
        }
    }
}

import AppKit
import SwiftUI

import AgenticDeveloperHubSDKCore
import AgenticDeveloperHubSDKCoreMacOS

extension ComposableSettings {

    /// A button for a SwiftUI settings panel that Tab reaches whenever full
    /// keyboard access is on, the toolkit's `KeyboardReachableButton` hosted
    /// in SwiftUI.
    ///
    /// A SwiftUI `Button` asks the system alone whether full keyboard access
    /// is on, so an app launched with `-AppleKeyboardUIMode 2` (the keyboard
    /// walks' way of turning it on without touching the owner's setting) has
    /// every AppKit control in its key loop and no SwiftUI one. This is the
    /// same control the pane chrome uses, reading `FullKeyboardAccess`, so a
    /// panel's buttons and its AppKit neighbours answer one question
    /// (`dry`, `native-controls`).
    public struct KeyboardReachableSettingsButton: NSViewRepresentable {

        /// How the button is drawn.
        public enum Style {
            /// A push button, the default `Button`'s look.
            case push
            /// No bezel, an image beside the title: a card's action row.
            case borderless(systemImage: String)
            /// A disclosure triangle; `isOn` is whether it is open.
            case disclosure
        }

        private let title: String
        private let style: Style
        private let accessibilityIdentifier: String
        private let isEnabled: Bool
        private let isOn: Binding<Bool>?
        private let action: () -> Void

        /// - Parameter accessibilityIdentifier: set on the AppKit button
        ///   itself, which a SwiftUI `.accessibilityIdentifier` on the
        ///   representable does not reach.
        public init(
            _ title: String,
            style: Style = .push,
            accessibilityIdentifier: String,
            isEnabled: Bool = true,
            action: @escaping () -> Void
        ) {
            self.title = title
            self.style = style
            self.accessibilityIdentifier = accessibilityIdentifier
            self.isEnabled = isEnabled
            self.isOn = nil
            self.action = action
        }

        /// A disclosure triangle that opens and closes `isExpanded`; `title`
        /// is its accessibility label, the visible heading being the panel's.
        public init(disclosing title: String, isExpanded: Binding<Bool>, accessibilityIdentifier: String) {
            self.title = title
            self.style = .disclosure
            self.accessibilityIdentifier = accessibilityIdentifier
            self.isEnabled = true
            self.isOn = isExpanded
            self.action = {}
        }

        public func makeNSView(context: Context) -> KeyboardReachableButton {
            let button = KeyboardReachableButton(title: title, target: context.coordinator,
                                                 action: #selector(Coordinator.pressed(_:)))
            switch style {
            case .push:
                button.bezelStyle = .push
            case .borderless(let systemImage):
                button.isBordered = false
                button.image = NSImage(systemSymbolName: systemImage, accessibilityDescription: nil)
                button.imagePosition = .imageLeading
                button.contentTintColor = .controlAccentColor
            case .disclosure:
                button.setButtonType(.pushOnPushOff)
                button.bezelStyle = .disclosure
                button.title = ""
                button.setAccessibilityLabel(title)
            }
            button.setAccessibilityIdentifier(accessibilityIdentifier)
            button.setContentHuggingPriority(.required, for: .horizontal)
            return button
        }

        public func updateNSView(_ button: KeyboardReachableButton, context: Context) {
            context.coordinator.parent = self
            button.isEnabled = isEnabled
            if let isOn {
                button.state = isOn.wrappedValue ? .on : .off
            } else if button.title != title {
                button.title = title
            }
        }

        public func sizeThatFits(
            _ proposal: ProposedViewSize, nsView: KeyboardReachableButton, context: Context
        ) -> CGSize? {
            nsView.fittingSize
        }

        public func makeCoordinator() -> Coordinator { Coordinator(parent: self) }

        @MainActor
        public final class Coordinator: NSObject {

            /// Rebound on every update, so a press runs the current action
            /// and writes the current binding.
            var parent: KeyboardReachableSettingsButton

            init(parent: KeyboardReachableSettingsButton) { self.parent = parent }

            @objc func pressed(_ sender: NSButton) {
                if let isOn = parent.isOn {
                    isOn.wrappedValue = sender.state == .on
                } else {
                    parent.action()
                }
            }
        }
    }
}

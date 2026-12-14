import AppKit
import QuartzCore
import os

/// The Downloads button beside the address bar (contract
/// `adbrowser-downloads`, criterion 3.1): still while no download runs, and
/// animated while at least one does, a dashed ring turning around the arrow,
/// with a count once two or more run.
///
/// It only shows what it is told (``showRunning(_:)``); the pane feeds it the
/// download manager's running count and opens the popover from its action.
/// Shown only in a pane whose host keeps a download history: a host that
/// leaves the store out (the Kitchen) never shows it.
@MainActor
final class BrowserDownloadsButton: NSButton {

    static let identifier = "browser.downloads-button"
    static let label = "Downloads"
    static let toolTipText = "Show Downloads"
    /// The arrow in a circle while still; the bare arrow while the ring turns
    /// around it.
    static let stillSymbol = "arrow.down.circle"
    static let runningSymbol = "arrow.down"
    static let spinKey = "browser.downloads.spin"
    private static let logger = Logger(subsystem: "AgenticDeveloperHubSDK", category: "BrowserDownloads")

    /// How many downloads run now, as last told.
    private(set) var runningCount = 0
    /// The SF Symbol showing now.
    private(set) var symbolName = BrowserDownloadsButton.stillSymbol

    /// The dashed ring that turns while downloads run.
    private let ring = CAShapeLayer()
    /// The count, shown from two running downloads up.
    let badge = NSTextField(labelWithString: "")
    private let badgeBox = NSView()

    /// Whether the system asks for less motion: then the ring shows still.
    var reducesMotion: () -> Bool = { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }

    init() {
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        wantsLayer = true
        isBordered = false
        bezelStyle = .texturedRounded
        imagePosition = .imageOnly
        symbolConfiguration = NSImage.SymbolConfiguration(pointSize: 16, weight: .regular)
        toolTip = Self.toolTipText
        setAccessibilityIdentifier(Self.identifier)
        setAccessibilityLabel(Self.label)
        setContentHuggingPriority(.required, for: .horizontal)
        setContentCompressionResistancePriority(.required, for: .horizontal)
        NSLayoutConstraint.activate([
            widthAnchor.constraint(equalToConstant: 28),
            heightAnchor.constraint(equalToConstant: 26)
        ])

        ring.fillColor = nil
        ring.lineWidth = 1.6
        ring.lineCap = .round
        ring.lineDashPattern = [4, 2.6]
        ring.isHidden = true
        layer?.addSublayer(ring)

        badgeBox.wantsLayer = true
        badgeBox.layer?.cornerRadius = 6.5
        badgeBox.translatesAutoresizingMaskIntoConstraints = false
        badge.font = .systemFont(ofSize: 9, weight: .bold)
        badge.textColor = .white
        badge.alignment = .center
        badge.translatesAutoresizingMaskIntoConstraints = false
        badgeBox.addSubview(badge)
        addSubview(badgeBox)
        NSLayoutConstraint.activate([
            badgeBox.heightAnchor.constraint(equalToConstant: 13),
            badgeBox.widthAnchor.constraint(greaterThanOrEqualToConstant: 13),
            badgeBox.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -1),
            badgeBox.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -1),
            badge.leadingAnchor.constraint(equalTo: badgeBox.leadingAnchor, constant: 3),
            badge.trailingAnchor.constraint(equalTo: badgeBox.trailingAnchor, constant: -3),
            badge.centerYAnchor.constraint(equalTo: badgeBox.centerYAnchor)
        ])
        badgeBox.isHidden = true
        applyColors()
        showRunning(0)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    /// Whether the ring is turning now.
    var isAnimating: Bool { ring.animation(forKey: Self.spinKey) != nil }

    /// Shows `count` running downloads: still at none, the turning ring from
    /// one, the count from two. The accessibility value says the same, so a
    /// reader (and `dev.py ax`) can tell the states apart.
    func showRunning(_ count: Int) {
        let wasRunning = runningCount > 0
        runningCount = max(0, count)
        let running = runningCount > 0
        symbolName = running ? Self.runningSymbol : Self.stillSymbol
        image = NSImage(systemSymbolName: symbolName, accessibilityDescription: Self.label)
        setAccessibilityValue(Self.accessibilityValue(running: runningCount))
        badge.stringValue = "\(runningCount)"
        badgeBox.isHidden = runningCount < 2
        ring.isHidden = !running
        if running {
            startSpinning()
        } else {
            ring.removeAnimation(forKey: Self.spinKey)
        }
        if running != wasRunning {
            let state = running ? "running" : "still"
            let count = runningCount
            let animating = isAnimating
            Self.logger.info("downloads button \(state, privacy: .public): \(count) running, animating \(animating)")
        }
        needsLayout = true
        needsDisplay = true
    }

    static func accessibilityValue(running count: Int) -> String {
        switch count {
        case 0: "No downloads running"
        case 1: "1 download running"
        default: "\(count) downloads running"
        }
    }

    private func startSpinning() {
        guard !isAnimating, !reducesMotion() else { return }
        let spin = CABasicAnimation(keyPath: "transform.rotation.z")
        spin.fromValue = 0
        // Clockwise, as a progress spinner turns.
        spin.toValue = -2 * Double.pi
        spin.duration = 1.1
        spin.repeatCount = .infinity
        spin.isRemovedOnCompletion = false
        ring.add(spin, forKey: Self.spinKey)
    }

    override func layout() {
        super.layout()
        let side: CGFloat = 19
        let bounds = self.bounds
        ring.bounds = CGRect(x: 0, y: 0, width: side, height: side)
        ring.position = CGPoint(x: bounds.midX, y: bounds.midY)
        ring.path = CGPath(ellipseIn: ring.bounds.insetBy(dx: 1, dy: 1), transform: nil)
    }

    /// The accent, resolved for the button's appearance: a layer takes a
    /// fixed colour, so it is set again when the appearance changes.
    private func applyColors() {
        effectiveAppearance.performAsCurrentDrawingAppearance {
            ring.strokeColor = NSColor.controlAccentColor.cgColor
            badgeBox.layer?.backgroundColor = NSColor.controlAccentColor.cgColor
        }
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        applyColors()
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        // A layer's animation goes when its view leaves a window; put it back.
        if window != nil, runningCount > 0 { startSpinning() }
        applyColors()
    }
}

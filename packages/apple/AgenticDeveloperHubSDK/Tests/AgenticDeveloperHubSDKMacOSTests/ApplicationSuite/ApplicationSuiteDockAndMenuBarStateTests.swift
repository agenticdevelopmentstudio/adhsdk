import AgenticDeveloperHubSDKMacOS
import XCTest

/// Criterion 2.6, the switch rule: both on by default, at least one on
/// always, and the other switch moved only when the rule needs it.
final class ApplicationSuiteDockAndMenuBarStateTests: XCTestCase {

    private typealias State = ApplicationSuiteDockAndMenuBarState

    /// 2.6.2: with nothing stored both are on.
    func test_2_6_2_defaultIsBothOn() {
        XCTAssertEqual(State.default, State(showsInDock: true, showsInMenuBar: true))
    }

    /// 2.6.3: Dock off with the menu bar on: Dock off, menu bar stays on.
    func test_2_6_3_dockOffWhileMenuBarOn() {
        XCTAssertEqual(State.default.settingDock(false), State(showsInDock: false, showsInMenuBar: true))
    }

    /// 2.6.4: menu bar off with the Dock on: menu bar off, Dock stays on.
    func test_2_6_4_menuBarOffWhileDockOn() {
        XCTAssertEqual(State.default.settingMenuBar(false), State(showsInDock: true, showsInMenuBar: false))
    }

    /// 2.6.5: Dock off while it is the only one on turns the menu bar on.
    func test_2_6_5_dockOffWhenOnlyOneOnTurnsMenuBarOn() {
        let dockOnly = State(showsInDock: true, showsInMenuBar: false)
        XCTAssertEqual(dockOnly.settingDock(false), State(showsInDock: false, showsInMenuBar: true))
    }

    /// 2.6.6: menu bar off while it is the only one on turns the Dock on.
    func test_2_6_6_menuBarOffWhenOnlyOneOnTurnsDockOn() {
        let menuBarOnly = State(showsInDock: false, showsInMenuBar: true)
        XCTAssertEqual(menuBarOnly.settingMenuBar(false), State(showsInDock: true, showsInMenuBar: false))
    }

    /// 2.6.7: every starting state, either switch, either value: never both off.
    func test_2_6_7_neverBothOffExhaustively() {
        for dock in [false, true] {
            for menuBar in [false, true] {
                let start = State(showsInDock: dock, showsInMenuBar: menuBar)
                for value in [false, true] {
                    for next in [start.settingDock(value), start.settingMenuBar(value)] {
                        XCTAssertTrue(next.showsInDock || next.showsInMenuBar, "\(start) -> \(next)")
                    }
                    XCTAssertEqual(start.settingDock(value).showsInDock, value)
                    XCTAssertEqual(start.settingMenuBar(value).showsInMenuBar, value)
                }
            }
        }
    }

    /// 2.6.8: turning a switch on leaves the other as it is.
    func test_2_6_8_turningOnLeavesTheOther() {
        let menuBarOnly = State(showsInDock: false, showsInMenuBar: true)
        XCTAssertEqual(menuBarOnly.settingDock(true), State.default)
        let dockOnly = State(showsInDock: true, showsInMenuBar: false)
        XCTAssertEqual(dockOnly.settingMenuBar(true), State.default)
        XCTAssertEqual(dockOnly.settingDock(true), dockOnly)
    }

    /// 2.6.11: a stored state with both off is read as a valid one.
    func test_2_6_11_bothOffIsReadAsMenuBarOn() {
        let read = State(showsInDock: false, showsInMenuBar: false)
        XCTAssertEqual(read, State(showsInDock: false, showsInMenuBar: true))
    }
}

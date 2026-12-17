import CoreGraphics
import Testing
@testable import DzhmilCore

@Suite struct CrabGroundTests {
    let frame = CGRect(x: 0, y: 0, width: 1440, height: 900)

    @Test func standsOnTopOfABottomDock() {
        let line = CrabGround.line(screen: ScreenGeometry(frame: frame, visibleFrame: CGRect(x: 0, y: 80, width: 1440, height: 795)), crabWidth: 84)
        #expect(line == CrabGround.Line(y: 80, minX: 42, maxX: 1398, onDock: true))
    }

    @Test func walksOnTheScreenBottomWhenTheDockIsOnTheLeft() {
        let line = CrabGround.line(screen: ScreenGeometry(frame: frame, visibleFrame: CGRect(x: 80, y: 0, width: 1360, height: 875)), crabWidth: 84)
        #expect(line == CrabGround.Line(y: 2, minX: 122, maxX: 1398, onDock: false))
    }

    @Test func keepsOutFromUnderARightDock() {
        let line = CrabGround.line(screen: ScreenGeometry(frame: frame, visibleFrame: CGRect(x: 0, y: 0, width: 1360, height: 875)), crabWidth: 84)
        #expect(line == CrabGround.Line(y: 2, minX: 42, maxX: 1318, onDock: false))
    }

    @Test func walksOnTheScreenBottomWhenTheDockIsHidden() {
        let hidden = CrabGround.line(screen: ScreenGeometry(frame: frame, visibleFrame: CGRect(x: 0, y: 0, width: 1440, height: 875)), crabWidth: 84)
        #expect(hidden.y == 2 && !hidden.onDock)
        let autohideStrip = CrabGround.line(screen: ScreenGeometry(frame: frame, visibleFrame: CGRect(x: 0, y: 4, width: 1440, height: 871)), crabWidth: 84)
        #expect(autohideStrip.y == 2 && !autohideStrip.onDock)
    }

    @Test func followsASecondaryScreenOrigin() {
        let screen = ScreenGeometry(frame: CGRect(x: 1440, y: -200, width: 1920, height: 1080),
                                    visibleFrame: CGRect(x: 1440, y: -200, width: 1920, height: 1055))
        #expect(CrabGround.line(screen: screen, crabWidth: 84) == CrabGround.Line(y: -198, minX: 1482, maxX: 3318, onDock: false))
    }

    @Test func tinyScreenCollapsesToTheMiddle() {
        let tiny = CGRect(x: 0, y: 0, width: 60, height: 60)
        let line = CrabGround.line(screen: ScreenGeometry(frame: tiny, visibleFrame: tiny), crabWidth: 84)
        #expect(line.minX == 30 && line.maxX == 30)
    }

    @Test func clampsIntoTheRange() {
        let line = CrabGround.Line(y: 0, minX: 42, maxX: 1398, onDock: false)
        #expect(line.clamp(0) == 42)
        #expect(line.clamp(2000) == 1398)
        #expect(line.clamp(500) == 500)
    }
}

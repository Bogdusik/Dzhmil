import CoreGraphics
import Testing
@testable import DzhmilCore

@Suite struct BubbleTailTests {
    @Test func withoutAnAnchorTheTailSitsInTheMiddle() {
        #expect(BubbleTail.x(anchor: nil, bubbleMinX: 40, width: 200) == 100)
    }

    @Test func aimsAtTheAnchorInBubbleCoordinates() {
        #expect(BubbleTail.x(anchor: 170, bubbleMinX: 40, width: 200) == 130)
        #expect(BubbleTail.x(anchor: 140, bubbleMinX: 40, width: 200) == 100)
    }

    @Test func clampsInsideTheStraightPartOfTheEdge() {
        let margin = BubbleTail.cornerRadius + BubbleTail.halfWidth
        #expect(BubbleTail.x(anchor: 0, bubbleMinX: 40, width: 200) == margin)
        #expect(BubbleTail.x(anchor: 1000, bubbleMinX: 40, width: 200) == 200 - margin)
        #expect(BubbleTail.x(anchor: 40, bubbleMinX: 40, width: 200) == margin)
    }

    @Test func bubblePushedInFromTheScreenEdgeStillAimsAtTheCrab() {
        let panelMinX: CGFloat = 0
        let feetX: CGFloat = 60
        let bubbleMinX = panelMinX + 40
        let x = BubbleTail.x(anchor: feetX - panelMinX, bubbleMinX: bubbleMinX - panelMinX, width: 260)
        #expect(x == BubbleTail.cornerRadius + BubbleTail.halfWidth)
        #expect(x < 130)
    }

    @Test func tooNarrowForTheMarginsFallsBackToTheMiddle() {
        #expect(BubbleTail.x(anchor: 0, bubbleMinX: 0, width: 30) == 15)
    }
}

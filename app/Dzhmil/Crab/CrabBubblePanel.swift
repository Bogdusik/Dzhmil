import AppKit
import SwiftUI
import DzhmilCore

@MainActor
@Observable
final class CrabBubbleLayout {
    var below = false
    var anchorX = CrabBubblePanel.size.width / 2
}

final class CrabBubblePanel: StagePanel {
    static let size = CGSize(width: 340, height: 300)
    static let gap: CGFloat = 4

    init() {
        super.init(size: Self.size)
    }

    func origin(feet: CGPoint, crabTop: CGFloat, below: Bool, visible: CGRect) -> CGPoint {
        let x = min(max(feet.x - Self.size.width / 2, visible.minX), visible.maxX - Self.size.width)
        let y = below ? feet.y - crabTop - Self.gap - Self.size.height : feet.y + crabTop + Self.gap
        return CGPoint(x: x.rounded(), y: y.rounded())
    }
}

private struct CrabBubbleFrameKey: PreferenceKey {
    static let defaultValue: CGRect? = nil
    static func reduce(value: inout CGRect?, nextValue: () -> CGRect?) {
        value = nextValue() ?? value
    }
}

struct CrabBubbleView: View {
    let model: CompanionViewModel
    let layout: CrabBubbleLayout

    var body: some View {
        VStack(spacing: 0) {
            if !layout.below { Spacer(minLength: 0) }
            if let bubble = model.bubble {
                Group {
                    if let content = model.bubbleContent {
                        content(bubble)
                    } else if case .text(let t) = bubble {
                        Text(t).padding(10).background(.white, in: RoundedRectangle(cornerRadius: 14))
                    }
                }
                .environment(\.bubbleTail, BubbleTailAnchor(edge: layout.below ? .top : .bottom, x: layout.anchorX))
                .background(GeometryReader { g in
                    Color.clear.preference(key: CrabBubbleFrameKey.self, value: g.frame(in: .named(BubbleTailAnchor.space)))
                })
                .transition(.scale(scale: 0.85, anchor: layout.below ? .top : .bottom).combined(with: .opacity))
            }
            if layout.below { Spacer(minLength: 0) }
        }
        .frame(width: CrabBubblePanel.size.width, height: CrabBubblePanel.size.height)
        .coordinateSpace(name: BubbleTailAnchor.space)
        .animation(.spring(duration: 0.35, bounce: 0.25), value: model.bubble)
        .onPreferenceChange(CrabBubbleFrameKey.self) { rect in
            let flipped = rect.map { CGRect(x: $0.minX, y: CrabBubblePanel.size.height - $0.maxY, width: $0.width, height: $0.height) }
            MainActor.assumeIsolated {
                model.bubbleRect = model.bubble == nil ? nil : flipped
            }
        }
    }
}

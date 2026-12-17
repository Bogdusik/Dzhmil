import SwiftUI
import DzhmilCore

enum BubbleStyle {
    static let fill = Color(hex: 0xFFFFFF)
    static let ink = Color(hex: 0x0F2420)
    static let muted = Color(hex: 0x55706A)
    static let code = Color(hex: 0xEEF4F2)
    static let maxWidth: CGFloat = 260
}

struct BubbleTailAnchor: Equatable {
    enum Edge { case top, bottom }
    static let space = "bubbleTailSpace"
    var edge: Edge
    var x: CGFloat
}

extension EnvironmentValues {
    @Entry var bubbleTail: BubbleTailAnchor? = nil
}

struct BubbleView: View {
    let bubble: Bubble
    var language = Language.english
    var color = DronePaint.turquoise
    var onUpdate: () -> Void = {}
    var onAnswer: (Bool) -> Void = { _ in }
    var onSubmit: (String) -> Void = { _ in }
    var onReply: () -> Void = {}
    var onLater: () -> Void = {}
    var onCancel: () -> Void = {}

    @Environment(\.bubbleTail) private var tail
    @State private var draft = ""
    @FocusState private var focused: Bool

    var body: some View {
        content
            .font(.system(size: 14, weight: .medium))
            .foregroundStyle(BubbleStyle.ink)
            .padding(.horizontal, 13)
            .padding(.vertical, 10)
            .frame(maxWidth: BubbleStyle.maxWidth, alignment: .leading)
            .fixedSize(horizontal: false, vertical: true)
            .background(bubbleBackground)
            .padding(tail?.edge == .top ? .top : .bottom, 6)
            .onExitCommand { onCancel() }
    }

    @ViewBuilder
    private var bubbleBackground: some View {
        if let tail {
            GeometryReader { g in
                let minX = g.frame(in: .named(BubbleTailAnchor.space)).minX
                filled(BubbleShape(edge: tail.edge, tailX: BubbleTail.x(anchor: tail.x, bubbleMinX: minX, width: g.size.width)))
            }
        } else {
            filled(BubbleShape())
        }
    }

    private func filled(_ shape: BubbleShape) -> some View {
        shape.fill(BubbleStyle.fill).shadow(color: .black.opacity(0.18), radius: 9, y: 4)
    }

    @ViewBuilder
    private var content: some View {
        switch bubble {
        case .text(let text):
            scrolling(Text(text).frame(maxWidth: .infinity, alignment: .leading), maxHeight: 170)

        case .question(let text):
            VStack(alignment: .leading, spacing: 9) {
                Text(text)
                HStack(spacing: 8) {
                    primaryButton(language.pick("Reply", "Ответить"), action: onReply)
                    BubbleButton(title: language.pick("Later", "Позже"), action: onLater)
                }
            }

        case .update(let message):
            VStack(alignment: .leading, spacing: 9) {
                Text(message)
                HStack(spacing: 8) {
                    primaryButton(language.pick("Update", "Обновить"), action: onUpdate)
                    BubbleButton(title: language.pick("Later", "Позже"), action: onLater)
                }
            }

        case .confirm(let request):
            VStack(alignment: .leading, spacing: 9) {
                Text(request.question).font(.system(size: 14, weight: .semibold))
                if let detail = request.detail, !detail.isEmpty {
                    scrolling(
                        Text(detail)
                            .font(.system(size: 12, design: .monospaced))
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(8),
                        maxHeight: 110
                    )
                    .background(BubbleStyle.code, in: RoundedRectangle(cornerRadius: 8))
                }
                HStack(spacing: 8) {
                    primaryButton(language.pick("Yes", "Да")) { onAnswer(true) }
                    BubbleButton(title: language.pick("No", "Нет")) { onAnswer(false) }
                }
                Text(language.pick("You can answer by voice", "Можно ответить голосом"))
                    .font(.system(size: 11))
                    .foregroundStyle(BubbleStyle.muted)
            }

        case .input:
            TextField(language.pick("Message Dzhmil…", "Напиши Джмилю…"), text: $draft)
                .textFieldStyle(.plain)
                .focused($focused)
                .frame(width: 230)
                .onSubmit(send)
                .onAppear { focused = true }

        case .onboardingKey(let message):
            VStack(alignment: .leading, spacing: 9) {
                Text(message)
                SecureField("sk-ant-…", text: $draft)
                    .textFieldStyle(.roundedBorder)
                    .focused($focused)
                    .onSubmit(send)
                    .onAppear { focused = true }
                primaryButton(language.pick("Save", "Сохранить"), action: send)
            }
        }
    }

    private func primaryButton(_ title: String, action: @escaping () -> Void) -> BubbleButton {
        BubbleButton(title: title, fill: Color(hex: DronePaint(color).button), action: action)
    }

    private func send() {
        let text = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        draft = ""
        onSubmit(text)
    }

    private func scrolling(_ view: some View, maxHeight: CGFloat) -> some View {
        ScrollView { view }
            .scrollBounceBehavior(.basedOnSize)
            .frame(maxHeight: maxHeight)
    }
}

private struct BubbleButton: View {
    let title: String
    var fill: Color?
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 13, weight: .semibold))
                .padding(.horizontal, 12)
                .padding(.vertical, 5)
                .foregroundStyle(fill == nil ? BubbleStyle.ink : .white)
                .background(fill ?? BubbleStyle.code, in: Capsule())
        }
        .buttonStyle(.plain)
    }
}

private struct BubbleShape: Shape {
    var edge = BubbleTailAnchor.Edge.bottom
    var tailX: CGFloat?

    func path(in rect: CGRect) -> Path {
        let body = CGRect(x: rect.minX, y: rect.minY, width: rect.width, height: rect.height)
        var p = Path(roundedRect: body, cornerRadius: 14, style: .continuous)
        let mid = tailX.map { rect.minX + $0 } ?? rect.midX
        switch edge {
        case .bottom:
            p.move(to: CGPoint(x: mid - 7, y: body.maxY - 0.5))
            p.addLine(to: CGPoint(x: mid, y: body.maxY + 7))
            p.addLine(to: CGPoint(x: mid + 7, y: body.maxY - 0.5))
        case .top:
            p.move(to: CGPoint(x: mid - 7, y: body.minY + 0.5))
            p.addLine(to: CGPoint(x: mid, y: body.minY - 7))
            p.addLine(to: CGPoint(x: mid + 7, y: body.minY + 0.5))
        }
        p.closeSubpath()
        return p
    }
}

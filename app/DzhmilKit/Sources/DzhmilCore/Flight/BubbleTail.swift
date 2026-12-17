import CoreGraphics

public enum BubbleTail {
    public static let halfWidth: CGFloat = 7
    public static let cornerRadius: CGFloat = 14

    public static func x(anchor: CGFloat?, bubbleMinX: CGFloat, width: CGFloat) -> CGFloat {
        let mid = width / 2
        guard let anchor else { return mid }
        let margin = cornerRadius + halfWidth
        guard width > 2 * margin else { return mid }
        return min(max(anchor - bubbleMinX, margin), width - margin)
    }
}

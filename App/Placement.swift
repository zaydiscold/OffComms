import Foundation

struct Placement: Codable, Equatable {
    var display: UInt32
    var x: CGFloat
    var y: CGFloat

    static let initial = Placement(display: 0, x: 0.5, y: 1)
    private static func unit(_ n: CGFloat) -> CGFloat { min(1, max(0, n)) }
    static func moved(_ frame: CGRect, within screen: CGRect, display: UInt32) -> Self {
        let inset = screen.insetBy(dx: 8, dy: 8)
        return Self(display: display,
                    x: unit((frame.minX - inset.minX) / max(1, inset.width - frame.width)),
                    y: unit((frame.minY - inset.minY) / max(1, inset.height - frame.height)))
    }
    func frame(size: CGSize, within screen: CGRect) -> CGRect {
        let inset = screen.insetBy(dx: 8, dy: 8)
        return CGRect(x: (inset.minX + Self.unit(x) * max(0, inset.width - size.width)).rounded(),
                      y: (inset.minY + Self.unit(y) * max(0, inset.height - size.height)).rounded(),
                      width: size.width, height: size.height)
    }
}

struct GuideSlot {
    let frame: CGRect
    let beside: Bool
    static func place(window:CGRect,visible:CGRect) -> Self {
        let beside = window.minY - visible.minY < 55
        let width: CGFloat = beside ? 216 : 294
        let height: CGFloat = 52
        // On a standard Settings window the add control is 264 pt from the left.
        // Align the draggable app icon with it. Use the sidebar if the Dock is near.
        let x = window.minX + (beside ? 8 : 264 - 27)
        let y = window.minY + (beside ? 8 : -54)
        return Self(frame:CGRect(x:max(visible.minX,min(x,visible.maxX-width)),
                                 y:max(visible.minY,min(y,visible.maxY-height)),
                                 width:width,height:height),beside:beside)
    }
}

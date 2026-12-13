import CoreGraphics

enum GemSize: String, CaseIterable {
    case small, medium, large

    init(saved: String?) { self = saved.flatMap(Self.init(rawValue:)) ?? .medium }

    var title: String {
        switch self {
        case .small: "小"
        case .medium: "中"
        case .large: "大"
        }
    }

    var diameter: CGFloat {
        switch self {
        case .small: 6
        case .medium: 8
        case .large: 12
        }
    }

    // Measure the rotated outline, including the stroke, not the backing window.
    static let stroke: CGFloat = 0.5
    var path: CGPath {
        var rotation = CGAffineTransform(rotationAngle: .pi / 4)
        let diamond = CGPath(roundedRect: CGRect(x: -5, y: -5, width: 10, height: 10),
                             cornerWidth: 2, cornerHeight: 2, transform: &rotation)
        let scale = (diameter - Self.stroke) / diamond.boundingBoxOfPath.width
        var transform = CGAffineTransform(scaleX: scale, y: scale)
        return diamond.copy(using: &transform) ?? diamond
    }
}

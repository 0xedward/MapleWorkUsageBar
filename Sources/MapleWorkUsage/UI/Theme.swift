import SwiftUI

/// The 4 pt spacing scale and type roles for the one surface in the app.
enum Space {
    static let xxs: CGFloat = 2
    static let xs: CGFloat = 4
    static let sm: CGFloat = 8
    static let md: CGFloat = 12
    static let lg: CGFloat = 16
    static let xl: CGFloat = 20
    static let popoverWidth: CGFloat = 336
    static let progressHeight: CGFloat = 8
    static let metricDividerHeight: CGFloat = 48
}

enum TypeScale {
    static let header = Font.headline
    static let hero = Font.system(size: 28, weight: .semibold, design: .rounded)
    static let metricLabel = Font.caption
    static let metricDetail = Font.caption
    static let callout = Font.callout
    static let caption = Font.caption
    static let resetValue = Font.body.weight(.semibold)
    static let button = Font.caption.weight(.medium)
}

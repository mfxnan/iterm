import SwiftUI
import AppCore
import SettingsManager

public extension TerminalRGB {
    var swiftUIColor: Color {
        Color(
            red: Double(red) / 255.0,
            green: Double(green) / 255.0,
            blue: Double(blue) / 255.0
        )
    }
}

public extension TerminalFontFamily {
    func swiftUIFont(size: Double, weight: Font.Weight = .regular, italic: Bool = false) -> Font {
        let font: Font
        switch self {
        case .sfMono:
            font = .system(size: size, weight: weight, design: .monospaced)
        case .menlo:
            font = .custom("Menlo", size: size).weight(weight)
        case .courierNew:
            font = .custom("Courier New", size: size).weight(weight)
        }
        return italic ? font.italic() : font
    }
}

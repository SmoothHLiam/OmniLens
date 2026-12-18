import SwiftUI

/// Every colour and radius OmniLens uses (see DESIGN.md).
enum Theme {
    static let accent = Color(red: 0xE0 / 255, green: 0xB0 / 255, blue: 0x4A / 255)  // Triangulum's amber
    static let found = Color.green
    static let missing = Color.orange
    static let radius: CGFloat = 12
    static let surface = Color(nsColor: .controlBackgroundColor)
}

extension View {
    /// A raised surface for one independent block on the homepage.
    func panel() -> some View {
        padding(20)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.surface, in: RoundedRectangle(cornerRadius: Theme.radius))
            .overlay(RoundedRectangle(cornerRadius: Theme.radius).strokeBorder(.separator))
    }
}

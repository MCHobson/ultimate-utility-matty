import Foundation

/// The colors a category can use. Stored on a category by `key`, so a color
/// can be retuned later without touching saved data.
public struct CategoryColor: Hashable, Sendable, Identifiable {
    public let key: String
    public let name: String
    /// Hex for light mode, chosen for 4.5:1 contrast on white.
    public let lightHex: String
    /// Hex for dark mode, chosen for 4.5:1 contrast on the dark surface.
    public let darkHex: String

    public var id: String { key }
}

public enum CategoryPalette {
    public static let colors: [CategoryColor] = [
        CategoryColor(key: "indigo", name: "Indigo", lightHex: "#5257D1", darkHex: "#9DA1FF"),
        CategoryColor(key: "teal", name: "Teal", lightHex: "#0D7773", darkHex: "#3CC7C0"),
        CategoryColor(key: "olive", name: "Olive", lightHex: "#617518", darkHex: "#B5CC5A"),
        CategoryColor(key: "sky", name: "Sky", lightHex: "#2A74B5", darkHex: "#6CB4F0"),
        CategoryColor(key: "bronze", name: "Bronze", lightHex: "#99592A", darkHex: "#E0A06A"),
        CategoryColor(key: "plum", name: "Plum", lightHex: "#A3418A", darkHex: "#E58BC9"),
        CategoryColor(key: "slate", name: "Slate", lightHex: "#566273", darkHex: "#A7B3C4"),
    ]

    public static let fallback = colors[colors.count - 1]

    public static func color(forKey key: String) -> CategoryColor {
        colors.first { $0.key == key } ?? fallback
    }

    /// The first color not yet used by an existing category, so new
    /// categories get distinct colors by default.
    public static func nextUnused(after usedKeys: [String]) -> CategoryColor {
        let used = Set(usedKeys)
        return colors.first { !used.contains($0.key) } ?? colors[usedKeys.count % colors.count]
    }
}

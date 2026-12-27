import NotesCore
import UIKit

/// Converts a note's formatted text to and from what's stored (RTF), and
/// keeps fonts and colors right: system fonts at the current text size and
/// colors that follow light and dark mode.
enum NoteRichText {
    static var bodyFont: UIFont { UIFont.preferredFont(forTextStyle: .body) }

    static var headingFont: UIFont {
        let base = UIFont.preferredFont(forTextStyle: .title2)
        return base.with(.traitBold, on: true)
    }

    static var bodyAttributes: [NSAttributedString.Key: Any] {
        [.font: bodyFont, .foregroundColor: UIColor.label]
    }

    static func isHeading(_ font: UIFont?) -> Bool {
        (font?.pointSize ?? 0) >= headingFont.pointSize - 0.5
    }

    static func decode(_ data: Data?, plainText: String) -> NSAttributedString {
        if let data,
           let stored = try? NSAttributedString(data: data,
                                                options: [.documentType: NSAttributedString.DocumentType.rtf],
                                                documentAttributes: nil) {
            return normalized(stored)
        }
        return NSAttributedString(string: plainText, attributes: bodyAttributes)
    }

    static func encode(_ text: NSAttributedString) -> Data? {
        let copy = NSMutableAttributedString(attributedString: text)
        let all = NSRange(location: 0, length: copy.length)
        copy.removeAttribute(.foregroundColor, range: all)
        return try? copy.data(from: all, documentAttributes: [.documentType: NSAttributedString.DocumentType.rtf])
    }

    /// RTF names fonts, and system fonts don't always come back by name, so
    /// every run is rebuilt as a system font: heading or body size, keeping
    /// bold and italic. Colors are reset to the dynamic label color.
    static func normalized(_ text: NSAttributedString) -> NSAttributedString {
        let result = NSMutableAttributedString(attributedString: text)
        let all = NSRange(location: 0, length: result.length)
        result.removeAttribute(.foregroundColor, range: all)
        result.addAttribute(.foregroundColor, value: UIColor.label, range: all)
        result.enumerateAttribute(.font, in: all) { value, range, _ in
            let old = value as? UIFont
            let traits = old?.fontDescriptor.symbolicTraits ?? []
            // Anything bigger than body text was a heading.
            let heading = (old?.pointSize ?? 0) > bodyFont.pointSize + 1
            var font = heading ? headingFont : bodyFont
            if !heading { font = font.with(.traitBold, on: traits.contains(.traitBold)) }
            font = font.with(.traitItalic, on: traits.contains(.traitItalic))
            result.addAttribute(.font, value: font, range: range)
        }
        return result
    }

    /// Builds formatted text for demo notes.
    enum Line {
        case heading(String)
        case body(String)
        case bold(String)
        case marker(NoteMarker, String)
    }

    static func make(_ lines: [Line]) -> NSAttributedString {
        let result = NSMutableAttributedString()
        for (index, line) in lines.enumerated() {
            let newline = index < lines.count - 1 ? "\n" : ""
            switch line {
            case .heading(let text):
                result.append(NSAttributedString(string: text + newline,
                                                 attributes: [.font: headingFont, .foregroundColor: UIColor.label]))
            case .body(let text):
                result.append(NSAttributedString(string: text + newline, attributes: bodyAttributes))
            case .bold(let text):
                result.append(NSAttributedString(string: text + newline,
                                                 attributes: [.font: bodyFont.with(.traitBold, on: true),
                                                              .foregroundColor: UIColor.label]))
            case .marker(let marker, let text):
                result.append(NSAttributedString(string: marker.rawValue + text + newline, attributes: bodyAttributes))
            }
        }
        return result
    }
}

extension UIFont {
    /// This font with a trait such as bold or italic switched on or off.
    func with(_ trait: UIFontDescriptor.SymbolicTraits, on: Bool) -> UIFont {
        var traits = fontDescriptor.symbolicTraits
        if on { traits.insert(trait) } else { traits.remove(trait) }
        guard let descriptor = fontDescriptor.withSymbolicTraits(traits) else { return self }
        return UIFont(descriptor: descriptor, size: pointSize)
    }
}

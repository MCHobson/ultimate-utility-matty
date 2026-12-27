import NotesCore
import SwiftUI
import UIKit

/// Formatting commands for the editor, sent from its toolbar.
@MainActor
final class RichTextController {
    weak var textView: UITextView?
    var onChange: () -> Void = {}

    private var storage: NSTextStorage? { textView?.textStorage }
    private var text: NSString { (textView?.text ?? "") as NSString }

    func toggleTrait(_ trait: UIFontDescriptor.SymbolicTraits) {
        guard let textView, let storage else { return }
        let range = textView.selectedRange
        if range.length == 0 {
            var attributes = textView.typingAttributes
            let font = attributes[.font] as? UIFont ?? NoteRichText.bodyFont
            attributes[.font] = font.with(trait, on: !font.fontDescriptor.symbolicTraits.contains(trait))
            textView.typingAttributes = attributes
            return
        }
        var allHave = true
        storage.enumerateAttribute(.font, in: range) { value, _, _ in
            if !((value as? UIFont)?.fontDescriptor.symbolicTraits.contains(trait) ?? false) { allHave = false }
        }
        storage.beginEditing()
        storage.enumerateAttribute(.font, in: range) { value, run, _ in
            let font = value as? UIFont ?? NoteRichText.bodyFont
            storage.addAttribute(.font, value: font.with(trait, on: !allHave), range: run)
        }
        storage.endEditing()
        textView.selectedRange = range
        onChange()
    }

    func toggleUnderline() {
        guard let textView, let storage else { return }
        let range = textView.selectedRange
        if range.length == 0 {
            var attributes = textView.typingAttributes
            let on = (attributes[.underlineStyle] as? Int ?? 0) != 0
            attributes[.underlineStyle] = on ? nil : NSUnderlineStyle.single.rawValue
            textView.typingAttributes = attributes
            return
        }
        var allHave = true
        storage.enumerateAttribute(.underlineStyle, in: range) { value, _, _ in
            if (value as? Int ?? 0) == 0 { allHave = false }
        }
        if allHave {
            storage.removeAttribute(.underlineStyle, range: range)
        } else {
            storage.addAttribute(.underlineStyle, value: NSUnderlineStyle.single.rawValue, range: range)
        }
        textView.selectedRange = range
        onChange()
    }

    /// Switches the selected lines between heading and body text.
    func toggleHeading() {
        guard let textView, let storage else { return }
        let selection = textView.selectedRange
        let paragraphs = text.paragraphRange(for: selection)
        let firstFont: UIFont? = paragraphs.length > 0 && paragraphs.location < storage.length
            ? storage.attribute(.font, at: paragraphs.location, effectiveRange: nil) as? UIFont
            : textView.typingAttributes[.font] as? UIFont
        let makeHeading = !NoteRichText.isHeading(firstFont)
        let font = makeHeading ? NoteRichText.headingFont : NoteRichText.bodyFont
        if paragraphs.length > 0 {
            storage.addAttribute(.font, value: font, range: paragraphs)
        }
        var attributes = textView.typingAttributes
        attributes[.font] = font
        textView.typingAttributes = attributes
        textView.selectedRange = selection
        onChange()
    }

    /// Switches the selected lines to a bulleted list or checklist, or back.
    func toggleList(_ marker: NoteMarker) {
        guard let textView, let storage else { return }
        let selection = textView.selectedRange
        let paragraphs = text.paragraphRange(for: selection)
        var lineRanges: [NSRange] = []
        if paragraphs.length == 0 {
            lineRanges = [NSRange(location: paragraphs.location, length: 0)]
        } else {
            text.enumerateSubstrings(in: paragraphs, options: .byParagraphs) { _, range, _, _ in
                lineRanges.append(range)
            }
        }
        var cursorShift = 0
        storage.beginEditing()
        for range in lineRanges.reversed() {
            let line = text.substring(with: range)
            let updated = NoteRules.toggling(marker, on: line)
            let oldPrefix = (NoteMarker.of(line)?.rawValue ?? "") as NSString
            let newPrefix = (NoteMarker.of(updated)?.rawValue ?? "") as NSString
            storage.replaceCharacters(in: NSRange(location: range.location, length: oldPrefix.length),
                                      with: NSAttributedString(string: newPrefix as String,
                                                               attributes: NoteRichText.bodyAttributes))
            if range.location <= selection.location { cursorShift += newPrefix.length - oldPrefix.length }
        }
        storage.endEditing()
        if lineRanges.count == 1 {
            textView.selectedRange = NSRange(location: max(paragraphs.location, selection.location + cursorShift),
                                             length: selection.length)
        }
        if textView.typingAttributes[.font] == nil { textView.typingAttributes = NoteRichText.bodyAttributes }
        onChange()
    }

    /// Return at the end of a list line continues or ends the list; after a
    /// heading, the next line is body text. Returns false if handled here.
    func handleReturn(in range: NSRange) -> Bool {
        guard let textView, let storage else { return true }
        let paragraph = text.paragraphRange(for: NSRange(location: range.location, length: 0))
        let lineRange = NSRange(location: paragraph.location, length: max(0, range.location - paragraph.location))
        let line = text.substring(with: lineRange)
        switch NoteRules.returnAction(onLine: line) {
        case .continueList(let next):
            let insert = "\n" + next.rawValue
            storage.replaceCharacters(in: range, with: NSAttributedString(string: insert, attributes: NoteRichText.bodyAttributes))
            textView.selectedRange = NSRange(location: range.location + (insert as NSString).length, length: 0)
        case .endList(let marker):
            let length = (marker.rawValue as NSString).length
            storage.replaceCharacters(in: NSRange(location: paragraph.location, length: length), with: "")
            textView.selectedRange = NSRange(location: paragraph.location, length: 0)
        case .newline:
            let font = paragraph.location < storage.length
                ? storage.attribute(.font, at: paragraph.location, effectiveRange: nil) as? UIFont
                : textView.typingAttributes[.font] as? UIFont
            guard NoteRichText.isHeading(font) else { return true }
            storage.replaceCharacters(in: range, with: NSAttributedString(string: "\n", attributes: NoteRichText.bodyAttributes))
            textView.selectedRange = NSRange(location: range.location + 1, length: 0)
        }
        textView.typingAttributes = NoteRichText.bodyAttributes
        onChange()
        return false
    }

    /// Tapping a checklist box ticks or unticks it.
    func toggleCheckbox(at characterIndex: Int) -> Bool {
        guard let storage else { return false }
        let paragraph = text.paragraphRange(for: NSRange(location: characterIndex, length: 0))
        guard characterIndex <= paragraph.location + 1 else { return false }
        let line = text.substring(with: paragraph)
        guard let marker = NoteMarker.of(line), marker.isChecklist else { return false }
        let first = NSRange(location: paragraph.location, length: 1)
        let replacement = String(marker.toggled.rawValue.prefix(1))
        storage.replaceCharacters(in: first, with: NSAttributedString(string: replacement, attributes: NoteRichText.bodyAttributes))
        onChange()
        return true
    }
}

/// A UIKit text view with formatting, for iOS 18 (SwiftUI's own editor only
/// handles formatting from iOS 26).
struct RichTextEditor: UIViewRepresentable {
    let initialText: NSAttributedString
    let controller: RichTextController
    let onChange: (NSAttributedString) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(controller: controller) }

    func makeUIView(context: Context) -> UITextView {
        let textView = UITextView(usingTextLayoutManager: false)
        textView.attributedText = initialText
        textView.typingAttributes = NoteRichText.bodyAttributes
        textView.backgroundColor = .clear
        textView.alwaysBounceVertical = true
        textView.keyboardDismissMode = .interactive
        textView.textContainerInset = UIEdgeInsets(top: 12, left: 12, bottom: 24, right: 12)
        textView.adjustsFontForContentSizeCategory = false
        textView.accessibilityIdentifier = "note.editor"
        textView.delegate = context.coordinator
        textView.inputAccessoryView = context.coordinator.makeToolbar()

        let tap = UITapGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.tapped(_:)))
        tap.delegate = context.coordinator
        tap.cancelsTouchesInView = false
        textView.addGestureRecognizer(tap)

        controller.textView = textView
        controller.onChange = { [weak textView] in
            if let textView { onChange(textView.attributedText) }
        }
        return textView
    }

    func updateUIView(_ uiView: UITextView, context: Context) {}

    @MainActor
    final class Coordinator: NSObject, UITextViewDelegate, UIGestureRecognizerDelegate {
        let controller: RichTextController

        init(controller: RichTextController) {
            self.controller = controller
        }

        func textViewDidChange(_ textView: UITextView) {
            controller.onChange()
        }

        func textView(_ textView: UITextView, shouldChangeTextIn range: NSRange, replacementText text: String) -> Bool {
            text == "\n" ? controller.handleReturn(in: range) : true
        }

        @objc func tapped(_ gesture: UITapGestureRecognizer) {
            guard let textView = gesture.view as? UITextView else { return }
            var point = gesture.location(in: textView)
            point.x -= textView.textContainerInset.left
            point.y -= textView.textContainerInset.top
            let layout = textView.layoutManager
            let glyph = layout.glyphIndex(for: point, in: textView.textContainer, fractionOfDistanceThroughGlyph: nil)
            guard glyph < layout.numberOfGlyphs else { return }
            let rect = layout.boundingRect(forGlyphRange: NSRange(location: glyph, length: 1), in: textView.textContainer)
            guard rect.insetBy(dx: -8, dy: -4).contains(point) else { return }
            _ = controller.toggleCheckbox(at: layout.characterIndexForGlyph(at: glyph))
        }

        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer,
                               shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool { true }

        func makeToolbar() -> UIToolbar {
            let toolbar = UIToolbar(frame: CGRect(x: 0, y: 0, width: 320, height: 44))
            func item(_ symbol: String, _ label: String, _ action: @escaping @MainActor () -> Void) -> UIBarButtonItem {
                let button = UIBarButtonItem(image: UIImage(systemName: symbol),
                                             primaryAction: UIAction { _ in action() })
                button.accessibilityLabel = label
                button.accessibilityIdentifier = "note.format.\(label)"
                return button
            }
            let controller = controller
            toolbar.items = [
                item("textformat.size", "Heading") { controller.toggleHeading() },
                item("bold", "Bold") { controller.toggleTrait(.traitBold) },
                item("italic", "Italic") { controller.toggleTrait(.traitItalic) },
                item("underline", "Underline") { controller.toggleUnderline() },
                item("list.bullet", "Bulleted list") { controller.toggleList(.bullet) },
                item("checklist", "Checklist") { controller.toggleList(.unchecked) },
                UIBarButtonItem(systemItem: .flexibleSpace),
                item("keyboard.chevron.compact.down", "Hide keyboard") { controller.textView?.resignFirstResponder() },
            ]
            toolbar.sizeToFit()
            return toolbar
        }
    }
}

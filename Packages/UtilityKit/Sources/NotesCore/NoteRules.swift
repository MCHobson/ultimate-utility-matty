import Foundation

/// What the Notes list needs to know about one note.
public struct NoteSummary: Identifiable, Equatable, Sendable {
    public var id: UUID
    public var plainText: String
    public var updatedAt: Date
    public var pinnedAt: Date?

    public init(id: UUID = UUID(), plainText: String, updatedAt: Date, pinnedAt: Date? = nil) {
        self.id = id
        self.plainText = plainText
        self.updatedAt = updatedAt
        self.pinnedAt = pinnedAt
    }

    public var isPinned: Bool { pinnedAt != nil }
}

/// Line markers used by the rich text editor. Lists are stored as plain
/// characters at the start of a line, so they survive copy and paste.
public enum NoteMarker: String, CaseIterable, Sendable {
    case bullet = "• "
    case unchecked = "☐ "
    case checked = "☑ "

    /// The marker a line starts with, if any.
    public static func of(_ line: Substring) -> NoteMarker? {
        allCases.first { line.hasPrefix($0.rawValue) }
    }

    public static func of(_ line: String) -> NoteMarker? { of(Substring(line)) }

    public var isChecklist: Bool { self != .bullet }

    /// What the next line starts with after Return: a new checklist item is
    /// always unchecked.
    public var continuation: NoteMarker { isChecklist ? .unchecked : .bullet }

    public var toggled: NoteMarker {
        switch self {
        case .bullet: .bullet
        case .unchecked: .checked
        case .checked: .unchecked
        }
    }
}

public enum NoteRules {
    /// The first line with text, without a list marker; "New note" if empty.
    public static func title(of text: String) -> String {
        contentLines(of: text).first ?? "New note"
    }

    /// The next line with text after the title, for the list row.
    public static func preview(of text: String) -> String {
        let lines = contentLines(of: text)
        return lines.count > 1 ? lines[1] : ""
    }

    public static func isEmpty(_ text: String) -> Bool {
        contentLines(of: text).isEmpty
    }

    /// "2 of 5 done" for a note with checklist items, otherwise nil.
    public static func checklistSummary(of text: String) -> String? {
        let markers = text.split(separator: "\n", omittingEmptySubsequences: false).compactMap { NoteMarker.of($0) }
        let items = markers.filter(\.isChecklist)
        guard !items.isEmpty else { return nil }
        return "\(items.filter { $0 == .checked }.count) of \(items.count) done"
    }

    /// Pinned notes first (most recently pinned on top), then the rest, most
    /// recently edited on top.
    public static func sorted(_ notes: [NoteSummary]) -> (pinned: [NoteSummary], others: [NoteSummary]) {
        let pinned = notes.filter(\.isPinned).sorted {
            ($0.pinnedAt ?? .distantPast, $0.updatedAt) > ($1.pinnedAt ?? .distantPast, $1.updatedAt)
        }
        let others = notes.filter { !$0.isPinned }.sorted { $0.updatedAt > $1.updatedAt }
        return (pinned, others)
    }

    /// Every word of the query appears somewhere in the note, ignoring case
    /// and accents. An empty query matches everything.
    public static func matches(_ note: NoteSummary, query: String) -> Bool {
        let words = query.split(whereSeparator: \.isWhitespace)
        guard !words.isEmpty else { return true }
        return words.allSatisfy {
            note.plainText.range(of: $0, options: [.caseInsensitive, .diacriticInsensitive]) != nil
        }
    }

    /// What pressing Return at the end of a list line does.
    public enum ReturnAction: Equatable, Sendable {
        /// A normal new line.
        case newline
        /// Start the next line with this marker.
        case continueList(NoteMarker)
        /// The line was an empty list item: remove its marker, ending the list.
        case endList(NoteMarker)
    }

    public static func returnAction(onLine line: String) -> ReturnAction {
        guard let marker = NoteMarker.of(line) else { return .newline }
        let rest = line.dropFirst(marker.rawValue.count)
        if rest.trimmingCharacters(in: .whitespaces).isEmpty { return .endList(marker) }
        return .continueList(marker.continuation)
    }

    /// The line with `marker` switched on (replacing any other marker) or,
    /// if it already has that kind of marker, switched off.
    public static func toggling(_ marker: NoteMarker, on line: String) -> String {
        let current = NoteMarker.of(line)
        let rest = current.map { String(line.dropFirst($0.rawValue.count)) } ?? line
        let sameKind = current.map { $0.isChecklist == marker.isChecklist } ?? false
        return sameKind ? rest : marker.rawValue + rest
    }

    private static func contentLines(of text: String) -> [String] {
        text.split(separator: "\n").compactMap { line in
            var content = Substring(line)
            if let marker = NoteMarker.of(content) { content = content.dropFirst(marker.rawValue.count) }
            let trimmed = content.trimmingCharacters(in: .whitespaces)
            return trimmed.isEmpty ? nil : trimmed
        }
    }
}

/// Short dates for the list: "4:05 PM" today, "Yesterday", the weekday this
/// week, then "Dec 3".
public enum NoteDateText {
    public static func short(_ date: Date, now: Date, calendar: Calendar) -> String {
        if calendar.isDate(date, inSameDayAs: now) {
            var time = Date.FormatStyle(date: .omitted, time: .shortened, timeZone: calendar.timeZone)
            time.locale = calendar.locale ?? .current
            return date.formatted(time)
        }
        if let yesterday = calendar.date(byAdding: .day, value: -1, to: now),
           calendar.isDate(date, inSameDayAs: yesterday) {
            return "Yesterday"
        }
        let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: date),
                                           to: calendar.startOfDay(for: now)).day ?? 0
        var style = Date.FormatStyle(timeZone: calendar.timeZone)
        style.calendar = calendar
        style.locale = calendar.locale ?? .current
        if days < 7 { return date.formatted(style.weekday(.wide)) }
        return date.formatted(style.month(.abbreviated).day())
    }
}

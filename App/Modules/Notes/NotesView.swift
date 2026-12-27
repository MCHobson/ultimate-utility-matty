import NotesCore
import SwiftData
import SwiftUI

/// The Notes tab: one list, pinned notes first, newest edits on top, with
/// search. Notes are separate from the tracker.
struct NotesView: View {
    @Binding var path: [UUID]

    @Environment(\.modelContext) private var modelContext
    @Query private var notes: [Note]
    @State private var query = ""

    var body: some View {
        let byID = Dictionary(notes.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let summaries = notes.filter { !NoteRules.isEmpty($0.plainText) || path.contains($0.id) }.map(\.summary)
        let sorted = NoteRules.sorted(summaries.filter { NoteRules.matches($0, query: query) })
        let now = Date()

        List {
            if !sorted.pinned.isEmpty {
                Section("Pinned") {
                    ForEach(sorted.pinned) { summary in
                        if let note = byID[summary.id] { row(note, now: now) }
                    }
                }
            }
            if !sorted.others.isEmpty {
                Section {
                    ForEach(sorted.others) { summary in
                        if let note = byID[summary.id] { row(note, now: now) }
                    }
                } header: {
                    if !sorted.pinned.isEmpty { Text("Notes") }
                }
            }
        }
        .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "Search notes")
        .overlay {
            if summaries.isEmpty {
                ContentUnavailableView {
                    Label("No notes yet", systemImage: "note.text")
                } description: {
                    Text("Tap + to jot down an idea.")
                }
            } else if sorted.pinned.isEmpty && sorted.others.isEmpty {
                ContentUnavailableView.search(text: query)
            }
        }
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button("New note", systemImage: "square.and.pencil") { newNote() }
            }
        }
        .navigationDestination(for: UUID.self) { id in
            NoteEditorLoader(id: id)
        }
        // A note left empty is thrown away when you come back to the list.
        .onAppear { removeEmptyNotes() }
    }

    private func row(_ note: Note, now: Date) -> some View {
        NavigationLink(value: note.id) {
            VStack(alignment: .leading, spacing: 3) {
                Text(NoteRules.title(of: note.plainText))
                    .font(.body.weight(.semibold))
                    .lineLimit(1)
                HStack(spacing: 6) {
                    Text(NoteDateText.short(note.updatedAt, now: now, calendar: .current))
                    Text(NoteRules.checklistSummary(of: note.plainText) ?? NoteRules.preview(of: note.plainText))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                .font(.subheadline)
            }
            .padding(.vertical, 2)
        }
        .accessibilityIdentifier("note.row")
        .swipeActions(edge: .leading) {
            Button(note.pinnedAt == nil ? "Pin" : "Unpin",
                   systemImage: note.pinnedAt == nil ? "pin" : "pin.slash") {
                withAnimation { note.pinnedAt = note.pinnedAt == nil ? Date() : nil }
            }
            .tint(.orange)
        }
        .swipeActions(edge: .trailing) {
            Button("Delete", systemImage: "trash", role: .destructive) {
                withAnimation { modelContext.delete(note) }
            }
        }
    }

    private func newNote() {
        let note = Note()
        modelContext.insert(note)
        try? modelContext.save()
        path.append(note.id)
    }

    private func removeEmptyNotes() {
        for note in notes where NoteRules.isEmpty(note.plainText) && !path.contains(note.id) {
            modelContext.delete(note)
        }
    }
}

extension Note {
    var summary: NoteSummary {
        NoteSummary(id: id, plainText: plainText, updatedAt: updatedAt, pinnedAt: pinnedAt)
    }
}

/// Finds the note to open (a new one may not be in the list's query yet).
private struct NoteEditorLoader: View {
    let id: UUID
    @Environment(\.modelContext) private var modelContext

    var body: some View {
        let match = try? modelContext.fetch(FetchDescriptor<Note>(predicate: #Predicate { $0.id == id })).first
        if let match, !match.isDeleted {
            NoteEditorView(note: match)
        } else {
            ContentUnavailableView("Note deleted", systemImage: "trash")
        }
    }
}

/// One note, edited in place; changes save as you type.
struct NoteEditorView: View {
    let note: Note

    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @State private var controller = RichTextController()
    @State private var initialText: NSAttributedString
    @State private var confirmingDelete = false

    init(note: Note) {
        self.note = note
        _initialText = State(initialValue: NoteRichText.decode(note.richText, plainText: note.plainText))
    }

    var body: some View {
        RichTextEditor(initialText: initialText, controller: controller) { text in
            note.richText = NoteRichText.encode(text)
            note.plainText = text.string
            note.updatedAt = Date()
        }
        .navigationTitle("")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button(note.pinnedAt == nil ? "Pin" : "Unpin",
                       systemImage: note.pinnedAt == nil ? "pin" : "pin.fill") {
                    note.pinnedAt = note.pinnedAt == nil ? Date() : nil
                }
            }
            ToolbarItem(placement: .primaryAction) {
                Button("Delete note", systemImage: "trash") { confirmingDelete = true }
                    .confirmationDialog("Delete this note?", isPresented: $confirmingDelete, titleVisibility: .visible) {
                        Button("Delete note", role: .destructive) {
                            modelContext.delete(note)
                            dismiss()
                        }
                    }
            }
        }
        .onAppear {
            // A brand-new note opens ready to type.
            if NoteRules.isEmpty(note.plainText) {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { controller.textView?.becomeFirstResponder() }
            }
        }
        .onDisappear { try? modelContext.save() }
    }
}

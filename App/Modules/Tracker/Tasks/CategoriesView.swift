import SwiftData
import SwiftUI
import TrackerCore

/// Add, rename, recolor, reorder and delete categories.
struct CategoriesView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \TaskCategory.order) private var categories: [TaskCategory]
    @State private var editorTarget: CategoryEditorTarget?

    var body: some View {
        List {
            Section {
                ForEach(categories) { category in
                    Button {
                        editorTarget = .existing(category)
                    } label: {
                        HStack(spacing: 12) {
                            Circle().fill(category.color).frame(width: 12, height: 12)
                            Text(category.name).foregroundStyle(.primary)
                            Spacer()
                            Text("\(category.tasks?.count ?? 0)")
                                .foregroundStyle(.secondary)
                                .monospacedDigit()
                        }
                    }
                    .accessibilityLabel(category.name)
                    .accessibilityValue("\(category.tasks?.count ?? 0) tasks")
                }
                .onDelete { offsets in
                    for index in offsets { modelContext.delete(categories[index]) }
                }
                .onMove { source, destination in
                    var reordered = categories
                    reordered.move(fromOffsets: source, toOffset: destination)
                    for (index, category) in reordered.enumerated() { category.order = index }
                }
            } footer: {
                Text("Deleting a category keeps its tasks; they become uncategorized.")
            }
        }
        .overlay {
            if categories.isEmpty {
                ContentUnavailableView("No categories", systemImage: "tag",
                                       description: Text("Tap + to add one, e.g. Study or Money."))
            }
        }
        .navigationTitle("Categories")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button("Add category", systemImage: "plus") { editorTarget = .new }
            }
            ToolbarItem(placement: .topBarTrailing) { EditButton() }
        }
        .sheet(item: $editorTarget) { target in
            CategoryEditorView(target: target, existingKeys: categories.map(\.colorKey), nextOrder: categories.count)
        }
    }
}

enum CategoryEditorTarget: Identifiable {
    case new
    case existing(TaskCategory)

    var id: String {
        switch self {
        case .new: "new"
        case .existing(let category): category.id.uuidString
        }
    }
}

struct CategoryEditorView: View {
    let target: CategoryEditorTarget
    let nextOrder: Int

    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @State private var name: String
    @State private var colorKey: String

    init(target: CategoryEditorTarget, existingKeys: [String], nextOrder: Int) {
        self.target = target
        self.nextOrder = nextOrder
        switch target {
        case .new:
            _name = State(initialValue: "")
            _colorKey = State(initialValue: CategoryPalette.nextUnused(after: existingKeys).key)
        case .existing(let category):
            _name = State(initialValue: category.name)
            _colorKey = State(initialValue: category.colorKey)
        }
    }

    private var trimmedName: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        NavigationStack {
            Form {
                TextField("Name", text: $name)
                    .accessibilityIdentifier("category.name")
                Section("Color") {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 7)) {
                        ForEach(CategoryPalette.colors) { option in
                            Button {
                                colorKey = option.key
                            } label: {
                                Circle()
                                    .fill(option.color)
                                    .frame(width: 32, height: 32)
                                    .overlay {
                                        if option.key == colorKey {
                                            Image(systemName: "checkmark")
                                                .font(.caption.bold())
                                                .foregroundStyle(.white)
                                        }
                                    }
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(option.name)
                            .accessibilityAddTraits(option.key == colorKey ? .isSelected : [])
                        }
                    }
                    .padding(.vertical, 4)
                }
            }
            .navigationTitle(isNew ? "New category" : "Edit category")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { save() }.disabled(trimmedName.isEmpty)
                }
            }
        }
        .presentationDetents([.medium])
    }

    private var isNew: Bool {
        if case .new = target { return true }
        return false
    }

    private func save() {
        switch target {
        case .new:
            modelContext.insert(TaskCategory(name: trimmedName, colorKey: colorKey, order: nextOrder))
        case .existing(let category):
            category.name = trimmedName
            category.colorKey = colorKey
        }
        dismiss()
    }
}

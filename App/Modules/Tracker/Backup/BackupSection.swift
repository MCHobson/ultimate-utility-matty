import SwiftData
import SwiftUI
import TrackerCore
import UniformTypeIdentifiers

/// "Backup" on the Today tab: export everything to a JSON file, or import one.
struct BackupSection: View {
    @Environment(\.modelContext) private var modelContext
    @State private var exportDocument: JSONDocument?
    @State private var exporting = false
    @State private var importing = false
    @State private var plan: ImportPlan?
    @State private var message: BackupMessage?
    @State private var selfTestResult: String?

    var body: some View {
        Section {
            // Each file dialog sits on its own button: iOS shows only one of
            // them when both are attached to the same view.
            Button("Export to a file", systemImage: "square.and.arrow.up") { startExport() }
                .accessibilityIdentifier("backup.export")
                .fileExporter(isPresented: $exporting, document: exportDocument, contentType: .json,
                              defaultFilename: "Utility backup \(Date().formatted(.iso8601.year().month().day()))") { result in
                    if case .failure(let error) = result {
                        message = BackupMessage(title: "Couldn't export", text: error.localizedDescription)
                    }
                }
            Button("Import from a file", systemImage: "square.and.arrow.down") { importing = true }
                .accessibilityIdentifier("backup.import")
                .fileImporter(isPresented: $importing, allowedContentTypes: [.json, .plainText]) { result in
                    switch result {
                    case .success(let url): readImport(url)
                    case .failure(let error): message = BackupMessage(title: "Couldn't open the file", text: error.localizedDescription)
                    }
                }
            if let selfTestResult {
                Text(selfTestResult)
                    .font(.caption)
                    .accessibilityIdentifier("backup.selftest")
            }
        } header: {
            Text("Backup")
        } footer: {
            Text("Exports tasks, goals, milestones, habits' history, logged values, time, notes and Health data as a JSON file you can save in Files. Importing adds what's new and updates items already here; it never deletes anything. Sample data isn't exported.")
        }
        .sheet(item: $plan) { plan in
            ImportPreviewView(plan: plan) {
                do {
                    try BackupService.apply(plan, to: modelContext)
                    self.plan = nil
                    message = BackupMessage(title: "Imported", text: plan.summary)
                } catch {
                    self.plan = nil
                    message = BackupMessage(title: "Import failed", text: error.localizedDescription)
                }
            }
        }
        .alert(item: $message) { message in
            Alert(title: Text(message.title), message: Text(message.text))
        }
        .task {
            if ProcessInfo.processInfo.arguments.contains("-backupSelfTest") {
                selfTestResult = BackupSelfTest.run(from: modelContext)
            }
        }
    }

    private func startExport() {
        do {
            exportDocument = JSONDocument(data: try ExportCodec.encode(BackupService.makeExport(from: modelContext)))
            exporting = true
        } catch {
            message = BackupMessage(title: "Couldn't export", text: error.localizedDescription)
        }
    }

    private func readImport(_ url: URL) {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        do {
            let data = try Data(contentsOf: url)
            let (file, notes) = try ExportCodec.read(data)
            let plan = ImportPlan.make(file, existing: BackupService.existingIDs(in: modelContext), notes: notes)
            if plan.isEmpty {
                message = BackupMessage(title: "Nothing to import", text: "The file has no items, or none could be read.")
            } else {
                self.plan = plan
            }
        } catch let error as ImportError {
            message = BackupMessage(title: "Couldn't import", text: error.message)
        } catch {
            message = BackupMessage(title: "Couldn't import", text: error.localizedDescription)
        }
    }
}

private struct BackupMessage: Identifiable {
    let id = UUID()
    let title: String
    let text: String
}

extension ImportPlan: @retroactive Identifiable {
    public var id: String { summary + "\(warnings.count)" }
}

/// What the file holds, before anything changes.
private struct ImportPreviewView: View {
    let plan: ImportPlan
    let onImport: () -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Text(plan.summary)
                        .accessibilityIdentifier("import.summary")
                } header: {
                    Text("In this file")
                } footer: {
                    Text("“Updated” items are already in the app and will take the file's values. Nothing is deleted.")
                }
                if !plan.warnings.isEmpty {
                    Section("Won't be imported") {
                        ForEach(plan.warnings, id: \.self) { Text($0).font(.callout) }
                    }
                }
            }
            .navigationTitle("Import")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Import") { onImport() } }
            }
        }
    }
}

struct JSONDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.json] }
    var data: Data

    init(data: Data) {
        self.data = data
    }

    init(configuration: ReadConfiguration) throws {
        data = configuration.file.regularFileContents ?? Data()
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}

/// For UI tests (-backupSelfTest): export everything, import it into an empty
/// store, export again, and check the two files match.
@MainActor
enum BackupSelfTest {
    static func run(from context: ModelContext) -> String {
        do {
            // Compare the files as written (times to the millisecond).
            let first = try ExportCodec.decode(ExportCodec.encode(
                BackupService.makeExport(from: context, now: Date(timeIntervalSince1970: 0))))
            let decoded = first
            let fresh = try ModelContainer(for: AppStore.schema, configurations: ModelConfiguration(isStoredInMemoryOnly: true))
            let freshContext = ModelContext(fresh)
            try BackupService.apply(ImportPlan.make(decoded, existing: ExistingIDs()), to: freshContext)
            let second = try ExportCodec.decode(ExportCodec.encode(
                BackupService.makeExport(from: freshContext, now: Date(timeIntervalSince1970: 0))))
            guard first == second else {
                var differences: [String] = []
                if first.categories != second.categories { differences.append("categories") }
                if first.goals != second.goals { differences.append("goals") }
                if first.milestones != second.milestones { differences.append("milestones") }
                if first.tasks != second.tasks {
                    let changed = zip(first.tasks ?? [], second.tasks ?? []).first { $0 != $1 }
                    differences.append("tasks (\(changed.map { describe($0.0, $0.1) } ?? "count"))")
                }
                if first.progressEntries != second.progressEntries { differences.append("logged values") }
                if first.timeEntries != second.timeEntries {
                    let changed = zip(first.timeEntries ?? [], second.timeEntries ?? []).first { $0 != $1 }
                    differences.append("time (\(changed.map { "\($0.0) vs \($0.1)" } ?? "count \(first.timeEntries?.count ?? 0) vs \(second.timeEntries?.count ?? 0)"))")
                }
                if first.healthSamples != second.healthSamples { differences.append("Health values") }
                if first.notes != second.notes {
                    let changed = zip(first.notes ?? [], second.notes ?? []).first { $0 != $1 }
                    differences.append("notes (\(changed.map { "\($0.0.createdAt as Any)/\($0.0.updatedAt as Any)/\($0.0.pinnedAt as Any) vs \($0.1.createdAt as Any)/\($0.1.updatedAt as Any)/\($0.1.pinnedAt as Any) rich \($0.0.richText == $0.1.richText)" } ?? "count"))")
                }
                return "Backup check failed: \(differences.joined(separator: ", "))"
            }
            return "Backup check passed: \(first.itemCount) items; " + (try handWritten())
        } catch {
            return "Backup check failed: \(error)"
        }
    }

    /// Imports a file with other spellings ("goalId", "type", "isCompleted",
    /// recurrence "count") into an empty store and checks what was saved.
    private static func handWritten() throws -> String {
        let json = """
        {
          "categories": [{ "id": "A1A1A1A1-0000-4000-8000-000000000001", "name": "Running" }],
          "goals": [
            { "id": "A1A1A1A1-0000-4000-8000-000000000002", "title": "Run a 10K", "type": "longTerm",
              "categoryId": "A1A1A1A1-0000-4000-8000-000000000001" },
            { "id": "A1A1A1A1-0000-4000-8000-000000000003", "title": "Run three times a week", "type": "shortTerm",
              "parentGoalId": "A1A1A1A1-0000-4000-8000-000000000002" }
          ],
          "milestones": [
            { "goalId": "A1A1A1A1-0000-4000-8000-000000000002", "title": "Run 5K", "notes": "First milestone", "order": 0 }
          ],
          "tasks": [
            { "title": "Go for a run", "goalId": "A1A1A1A1-0000-4000-8000-000000000003",
              "categoryId": "A1A1A1A1-0000-4000-8000-000000000001",
              "recurrence": { "frequency": "weekly", "count": 3 } },
            { "title": "Buy shoes", "isCompleted": true },
            { "title": "Sign up for a race", "isCompleted": false }
          ],
          "format": "utility-export", "version": 1
        }
        """
        let (file, notes) = try ExportCodec.read(Data(json.utf8))
        let container = try ModelContainer(for: AppStore.schema, configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        let context = ModelContext(container)
        try BackupService.apply(ImportPlan.make(file, existing: ExistingIDs(), notes: notes), to: context)
        let goals = try context.fetch(FetchDescriptor<Goal>())
        let tasks = try context.fetch(FetchDescriptor<TaskItem>())
        var problems: [String] = []
        let parent = goals.first { $0.title == "Run a 10K" }
        let child = goals.first { $0.title == "Run three times a week" }
        if goals.count != 2 { problems.append("\(goals.count) goals") }
        if child?.parentGoal == nil || child?.horizon != .shortTerm { problems.append("sub-goal") }
        if parent?.milestones?.count != 1 { problems.append("milestone") }
        let workout = tasks.first { $0.title == "Go for a run" }
        if workout?.goal !== child || workout?.category?.name != "Running" { problems.append("task links") }
        if workout?.recurrenceRule?.mode != .timesPerPeriod || workout?.recurrenceRule?.timesPerPeriod != 3 {
            problems.append("repeat")
        }
        if tasks.first(where: { $0.title == "Buy shoes" })?.completedAt == nil { problems.append("done task") }
        if tasks.first(where: { $0.title == "Sign up for a race" })?.completedAt != nil { problems.append("open task") }
        if !notes.isEmpty { problems.append("notes: \(notes.joined(separator: "; "))") }
        if parent?.category?.name != "Running" { problems.append("goal category") }
        if parent?.milestones?.first?.notes != "First milestone" { problems.append("milestone notes") }
        return problems.isEmpty ? "hand-written file OK" : "hand-written file failed: " + problems.joined(separator: ", ")
    }

    /// Which fields of a task differ.
    private static func describe(_ a: TaskRecord, _ b: TaskRecord) -> String {
        let mirrorA = Mirror(reflecting: a).children
        let mirrorB = Mirror(reflecting: b).children
        let fields = zip(mirrorA, mirrorB).filter { "\($0.value)" != "\($1.value)" }
            .map { "\($0.0.label ?? "?"): \($0.0.value) vs \($0.1.value)" }
        return a.title + " — " + fields.joined(separator: "; ")
    }
}

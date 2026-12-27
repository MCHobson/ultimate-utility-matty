import Foundation

enum TaskEditorTarget: Identifiable {
    case new(link: TaskLinkChoice)
    case existing(TaskItem)

    var id: String {
        switch self {
        case .new: "new"
        case .existing(let task): task.id.uuidString
        }
    }
}

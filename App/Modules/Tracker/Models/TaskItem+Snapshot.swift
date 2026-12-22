import Foundation
import SwiftUI
import TrackerCore

extension TaskItem {
    var priority: Priority {
        get { Priority(rawValue: priorityRaw) ?? .none }
        set { priorityRaw = newValue.rawValue }
    }

    var isCompleted: Bool { completedAt != nil }

    var sortedSubtasks: [Subtask] {
        (subtasks ?? []).sorted { $0.order < $1.order }
    }

    var snapshot: TaskSnapshot {
        TaskSnapshot(
            id: id,
            title: title,
            priority: priority,
            dueDate: dueDate,
            hasDueTime: hasDueTime,
            completedAt: completedAt,
            createdAt: createdAt,
            categoryID: category?.id,
            goalID: goal?.id,
            milestoneID: milestone?.id
        )
    }

    func toggleCompleted(now: Date = Date()) {
        completedAt = isCompleted ? nil : now
    }
}

extension TaskCategory {
    var paletteColor: CategoryColor { CategoryPalette.color(forKey: colorKey) }
    var color: Color { paletteColor.color }
}

extension CategoryColor {
    /// The palette color, switching between its light and dark variants.
    var color: Color {
        Color(UIColor { traits in
            UIColor(hex: traits.userInterfaceStyle == .dark ? self.darkHex : self.lightHex)
        })
    }
}

extension UIColor {
    convenience init(hex: String) {
        let digits = hex.trimmingCharacters(in: CharacterSet(charactersIn: "#"))
        let value = UInt32(digits, radix: 16) ?? 0x808080
        self.init(
            red: CGFloat((value >> 16) & 0xFF) / 255,
            green: CGFloat((value >> 8) & 0xFF) / 255,
            blue: CGFloat(value & 0xFF) / 255,
            alpha: 1
        )
    }
}

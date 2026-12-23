#if os(macOS)
import Foundation
import SwiftData
import SwiftUI

/// The first day of someone new: a few lines that say what can be done, each one a real line to try it on. They are
/// items like any other, except that they stay on this Mac (nothing rings on the phone) until one is rewritten, and
/// 「清掉示例」 at the top of today takes away the ones never touched.
enum ExamplePage {
    /// The example's items and their words as written: one with other words now is the person's own.
    private static let key = ProcessInfo.processInfo.environment["ASMO_TEST_STORE"].map { "examplePage." + $0 } ?? "examplePage"
    static var written: [String: String] {
        get { UserDefaults.standard.dictionary(forKey: key) as? [String: String] ?? [:] }
        set { UserDefaults.standard.set(newValue, forKey: key) }
    }

    static func untouched(_ task: TaskRecord) -> Bool { written[task.id.uuidString] == task.title }

    struct Line { var title: String; var hour: Int? = nil; var done = false; var children: [Line] = [] }

    static func lines(calendar: Bool) -> [Line] {
        var lines = [
            Line(title: String(localized: "行首写上时间，就会自己按时间排好"), hour: 20),
            Line(title: String(localized: "点一下这一行，直接改")),
            Line(title: String(localized: "按回车写下一行，按 Tab 变成上一行的子项"), children: [
                Line(title: String(localized: "就像这样；Shift-Tab 退回去")),
            ]),
            Line(title: String(localized: "点行首的圆点，这件事就做完了"), done: true),
            Line(title: String(localized: "写「明天 交房租」，它会自己去明天")),
            Line(title: String(localized: "打一个 #，可以让它每天重复、存成生日，或者连到一篇笔记")),
        ]
        if calendar { lines.append(Line(title: String(localized: "带 ✦ 和 ◆ 的行来自你的日历，不想看就按删除键"))) }
        lines.append(Line(title: String(localized: "⌘P 搜索一切，⌘1 回到日程，⌘2 打开笔记")))
        return lines
    }

    /// Writes the example on `day`, only into a planner with nothing in it.
    @MainActor
    static func write(_ context: ModelContext, day: PlanDate, calendar: Bool) {
        guard ((try? context.fetchCount(FetchDescriptor<TaskRecord>())) ?? 1) == 0 else { return }
        var at = Date.now
        var made: [String: String] = [:]
        func add(_ line: Line, parent: UUID?) {
            var plan = day.dayOnly
            if let hour = line.hour { plan.hour = hour; plan.minute = 0 }
            let task = TaskRecord(title: line.title, schedule: plan)
            task.createdAt = at
            at.addTimeInterval(0.01)
            task.completed = line.done
            task.parentID = parent
            context.insert(task)
            made[task.id.uuidString] = task.title
            line.children.forEach { add($0, parent: task.id) }
        }
        lines(calendar: calendar).forEach { add($0, parent: nil) }
        // Known as the example before anything can sync it.
        written = made
        do { try context.save() } catch { context.rollback(); written = [:] }
    }

    /// Takes away what was never rewritten. A line of the person's own under an example line stays, one level up.
    @MainActor
    static func clear(_ context: ModelContext) {
        // Words typed a moment ago are saved first: a line just rewritten is not the example any more.
        let days = Set(((try? context.fetch(FetchDescriptor<TaskRecord>())) ?? []).filter(untouched).compactMap { $0.schedule?.dayOnly.key })
        for day in days { NotificationCenter.default.post(name: .asmoPageWillChange, object: day) }
        let tasks = (try? context.fetch(FetchDescriptor<TaskRecord>())) ?? []
        let gone = Set(tasks.filter(untouched).map(\.id))
        for task in tasks where !gone.contains(task.id) { if let parent = task.parentID, gone.contains(parent) { task.parentID = nil } }
        for task in tasks where gone.contains(task.id) { context.delete(task) }
        do { try context.save(); written = [:] } catch { context.rollback() }
    }
}

/// 「这是示例页」 at the top of today while any of the example is still there.
struct ExampleBar: View {
    let theme: PlannerTheme
    @Query private var tasks: [TaskRecord]
    @Environment(\.modelContext) private var context

    var body: some View {
        let known = ExamplePage.written
        if !known.isEmpty, tasks.contains(where: { known[$0.id.uuidString] == $0.title }) {
            HStack(spacing: 10) {
                Text("这是示例页，每一行都可以改、可以删。").foregroundStyle(theme.quiet)
                Button("清掉示例，从空白开始") { ExamplePage.clear(context) }
                    .buttonStyle(.plain).fontWeight(.semibold).foregroundStyle(theme.accent)
            }
            .font(.system(size: 13))
            .padding(.leading, DocScrollView.gutter).padding(.vertical, 6)
        }
    }
}
#endif

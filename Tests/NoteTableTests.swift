import XCTest
@testable import ASMOCore

final class NoteTableTests: XCTestCase {
    let goals = """
    | 目标 | 结果 | |
    | --- | --- | --- |
    | 稳定兼职业务 | 新航道 - 350rmb/h | ✅ |
    | 年收入 | 10w + | ✅ |
    """

    func testRowsAndCells() {
        let table = NoteTable(goals)
        XCTAssertEqual(table.rowCount, 3)
        XCTAssertEqual(table.columnCount, 3)
        XCTAssertEqual(table.cell(0, 0), "目标")
        XCTAssertEqual(table.cell(1, 1), "新航道 - 350rmb/h")
        XCTAssertEqual(table.cell(0, 2), "")
        XCTAssertEqual(table.cell(9, 9), "")
    }

    func testSetCellKeepsTheRestOfTheLine() {
        var table = NoteTable(goals)
        table.setCell(2, 1, "12w")
        XCTAssertEqual(table.lines[3], "| 年收入 | 12w | ✅ |")
        // An empty cell gets its words with a space either side.
        table.setCell(0, 2, "完成")
        XCTAssertEqual(table.lines[0], "| 目标 | 结果 | 完成 |")
        // Cleared: the cell stays.
        table.setCell(0, 2, "")
        XCTAssertEqual(table.lines[0], "| 目标 | 结果 |  |")
        XCTAssertEqual(NoteTable(table.source).columnCount, 3)
        // Every other line as written.
        XCTAssertEqual(table.lines[1], "| --- | --- | --- |")
        XCTAssertEqual(table.lines[2], "| 稳定兼职业务 | 新航道 - 350rmb/h | ✅ |")
    }

    func testBarsAndLineBreaksInACell() {
        var table = NoteTable(goals)
        table.setCell(1, 0, "a|b\nc")
        XCTAssertEqual(table.lines[2], "| a\\|b<br>c | 新航道 - 350rmb/h | ✅ |")
        XCTAssertEqual(table.cell(1, 0), "a|b\nc")
        XCTAssertEqual(table.columnCount, 3)
    }

    func testShortRowGrows() {
        var table = NoteTable("| a | b | c |\n|---|---|---|\n| 1 |")
        table.setCell(1, 2, "x")
        XCTAssertEqual(table.lines[2], "| 1 |  | x |")
        XCTAssertEqual(table.cell(1, 2), "x")
    }

    func testRowsAddedAndRemoved() {
        var table = NoteTable(goals)
        table.insertRow(at: 1)
        XCTAssertEqual(table.lines[2], "|  |  |  |")
        XCTAssertEqual(table.rowCount, 4)
        XCTAssertEqual(table.cell(2, 0), "稳定兼职业务")
        table.insertRow(at: table.rowCount)
        XCTAssertEqual(table.lines.last, "|  |  |  |")
        table.deleteRow(1)
        table.deleteRow(table.rowCount - 1)
        XCTAssertEqual(table.source, goals)
        // The header stays.
        table.deleteRow(0)
        XCTAssertEqual(table.rowCount, 3)
    }

    func testColumnsAddedAndRemoved() {
        var table = NoteTable("| a | b |\n| :-- | --: |\n| 1 | 2 |")
        table.insertColumn(at: 1)
        XCTAssertEqual(table.source, "| a |  | b |\n| :-- | --- | --: |\n| 1 |  | 2 |")
        table.setCell(0, 1, "新")
        XCTAssertEqual(table.cell(0, 1), "新")
        table.deleteColumn(1)
        XCTAssertEqual(table.source, "| a | b |\n| :-- | --: |\n| 1 | 2 |")
        table.deleteColumn(0)
        table.deleteColumn(0)
        XCTAssertEqual(table.columnCount, 1)
    }

    func testTableInACallout() {
        var table = NoteTable("> | a | b |\n> |---|---|\n> | 1 | 2 |")
        XCTAssertEqual(table.cell(1, 1), "2")
        table.setCell(1, 1, "二")
        XCTAssertEqual(table.lines[2], "> | 1 | 二 |")
        table.insertRow(at: 2)
        XCTAssertEqual(table.lines[3], "> |  |  |")
        table.insertColumn(at: 2)
        XCTAssertEqual(table.lines[1], "> | --- | --- | --- |")
    }
}

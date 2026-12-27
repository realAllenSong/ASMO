import Foundation
import JavaScriptCore
import Testing

/// The page that draws diagrams (diagram.html), with a stand-in for mermaid and for the browser.
struct DiagramPageTests {
    private func page() throws -> JSContext {
        let file = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("ASMO/Resources/diagram.html")
        let script = try #require(String(contentsOf: file, encoding: .utf8).components(separatedBy: "<script>").last?.components(separatedBy: "</script>").first)
        let context = try #require(JSContext())
        context.evaluateScript("""
        var natural = 0, asked = "", svg = { style: {}, viewBox: { baseVal: {} }, removeAttribute() {} };
        var mermaid = { initialize() {}, async render(id, source) { asked = source; svg.viewBox.baseVal.width = natural; return { svg: "" } } };
        var document = { getElementById: () => ({ querySelector: () => svg, getBoundingClientRect: () => ({ width: 1, height: 1 }) }) };
        """)
        context.evaluateScript(script)
        return context
    }

    private func marked(_ source: String) throws -> String {
        try #require(page().objectForKeyedSubscript("marked").call(withArguments: [source])?.toString())
    }

    @Test func boldLabelsKeepTheirLook() throws {
        #expect(try marked("flowchart LR\n  A[\"**粗**\"] --> B[**二**]") == "flowchart LR\n  A[\"`**粗**`\"] --> B[\"`**二**`\"]")
        #expect(try marked("graph TD\n  A(*斜* 字) -->|**是**| B{{**好**}}") == "graph TD\n  A(\"`*斜* 字`\") -->|\"`**是**`\"| B{{\"`**好**`\"}}")
        #expect(try marked("---\ntitle: 图\n---\n%% 说明\nflowchart LR\n  A[\"**粗**\"]").hasSuffix("A[\"`**粗**`\"]"))
    }

    @Test func everythingElseIsLeftAlone() throws {
        for source in ["flowchart LR\n  A[a * b * c] --> B[1. 写]", "flowchart LR\n  A[\"`**粗**`\"] --> B",
                       "flowchart LR\n  A --> B\n  click A \"https://a.b/**x**\"\n  %% [**x**]", "sequenceDiagram\n  A->>B: [**粗**]",
                       "stateDiagram-v2\n  a: (**粗**)", "", "flowchart"] {
            #expect(try marked(source) == source)
        }
    }

    @Test(arguments: [(281.0, "281px"), (590, "590px"), (1500, "624px")])
    func aDiagramIsDrawnAtItsOwnWidthUpToThePages(_ natural: Double, _ width: String) throws {
        let page = try page()
        page.setObject(natural, forKeyedSubscript: "natural" as NSString)
        page.evaluateScript("draw('pie')")
        #expect(page.evaluateScript("svg.style.width")?.toString() == width)
    }
}

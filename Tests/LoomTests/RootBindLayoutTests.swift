import XCTest
@testable import LoomCompiler
@testable import LoomCore

final class RootBindLayoutTests: XCTestCase {
    final class Measurer: TextMeasurer {
        func measureText(_ element: Element, maxWidth: CGFloat) -> CGSize { CGSize(width: 1, height: 1) }
        func imageSize(_ element: Element) -> CGSize { CGSize(width: 1, height: 1) }
    }

    static func frames(_ root: Element) -> [String] {
        var out: [String] = []
        func walk(_ e: Element) {
            if !e.kind.isTransparent { out.append("\(e.frame.minX),\(e.frame.minY),\(e.frame.width),\(e.frame.height)") }
            e.children.forEach(walk)
        }
        walk(root)
        return out
    }

    private func layout(_ source: String) throws -> [String] {
        let doc = try LoomCompiler.compile(source)
        let rt = LoomRuntime(document: doc)
        let le = LayoutEngine(measurer: Measurer())
        le.layout(rt.root, in: CGSize(width: 300, height: 400))
        return Self.frames(rt.root)
    }

    func testLetAboveTheRootStaysInPlace() throws {
        let withLet = try layout("""
        state n = 0
        component Card() {
            let a = 20 + n
            VStack(spacing: 0, alignment: .leading) {
                Rect().frame(width: 50, height: a).background("#ff0000")
                Spacer()
            }
        }
        Card()
        """)
        let withoutLet = try layout("""
        state n = 0
        component Card() {
            VStack(spacing: 0, alignment: .leading) {
                Rect().frame(width: 50, height: 20 + n).background("#ff0000")
                Spacer()
            }
        }
        Card()
        """)
        let insideVStack = try layout("""
        state n = 0
        component Card() {
            VStack(spacing: 0, alignment: .leading) {
                let a = 20 + n
                Rect().frame(width: 50, height: a).background("#ff0000")
                Spacer()
            }
        }
        Card()
        """)
        XCTAssertEqual(withLet, ["0.0,0.0,300.0,400.0", "0.0,0.0,50.0,20.0", "0.0,20.0,0.0,380.0"])
        XCTAssertEqual(withLet, withoutLet, "a let above the root view must add no layout, as language.md promises")
        XCTAssertEqual(insideVStack, withoutLet)
    }
}

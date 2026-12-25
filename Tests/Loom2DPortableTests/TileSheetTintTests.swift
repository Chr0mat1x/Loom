import Foundation
import LoomGame
import LoomSIMD
@testable import Loom2D
import XCTest

final class TileSheetTintTests: XCTestCase {
    private func sheet(tint: UInt32) -> [UInt8]? {
        guard let atlas = LoomGamePixels(width: 2, height: 2, bytes: [200, 100, 50, 255, 200, 100, 50, 255, 200, 100, 50, 255, 200, 100, 50, 255]) else { return nil }
        let part = LoomPixelRect(x: 0, y: 0, width: 2, height: 2)
        guard var sheet = P2TileSheet(part, width: 2, height: 2) else { return nil }
        sheet.draw(atlas, part, x: 0, y: 0, flips: 0, opacity: 1, tint: tint)
        return sheet.bytes
    }

    func testATileWithoutATintIsCopiedAsItIs() {
        XCTAssertEqual(sheet(tint: 0xFFFF_FFFF), Array(repeating: [200, 100, 50, 255], count: 4).flatMap { $0 })
    }

    func testTheTintMultipliesEveryChannelOfTheTile() {
        XCTAssertEqual(sheet(tint: 0x8040_C0FF), Array(repeating: [100, 25, 38, 255], count: 4).flatMap { $0 })
    }

    func testTheAlphaOfTheTintFoldsIntoTheOpacityOfTheTile() {
        XCTAssertEqual(sheet(tint: 0xFFFF_FF80), Array(repeating: [100, 50, 25, 128], count: 4).flatMap { $0 })
        XCTAssertEqual(sheet(tint: 0xFFFF_FF00), Array(repeating: [0, 0, 0, 0], count: 4).flatMap { $0 })
    }
}

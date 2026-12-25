import Foundation
import LoomCore
import LoomGame
import LoomTiledImport
import XCTest

final class TilemapTintTests: XCTestCase {
    private func map(_ layers: String) -> String {
        """
        {"width":1,"height":1,"tilewidth":16,"tileheight":16,"layers":[\(layers)]}
        """
    }

    private func layer(_ extra: String = "", name: String = "a") -> String {
        let suffix = extra.isEmpty ? "" : "," + extra
        return #"{"type":"tilelayer","name":"\#(name)","width":1,"height":1,"data":[1]\#(suffix)}"#
    }

    func testTiledTintKeepsTheChannelOrderOfLoomColours() throws {
        func tint(_ color: String) throws -> UInt32? {
            try LoomTiled.parse(map(layer(#""tintcolor":"\#(color)""#))).layers.first?.tint
        }
        XCTAssertEqual(try tint("#ff8040c0"), 0x8040_C0FF)
        XCTAssertEqual(try tint("#8040c0"), 0x8040_C0FF)
        XCTAssertEqual(try tint("#000000"), 0x0000_00FF)
        XCTAssertEqual(try tint("#00ffffff"), 0xFFFF_FF00)
        XCTAssertNil(try LoomTiled.parse(map(layer())).layers.first?.tint)
        for bad in ["red", "#12345", "#1234567", "#gg0000", "8040c0", "#-12345", "#8040cc0"] {
            XCTAssertThrowsError(try tint(bad), bad) { error in
                XCTAssertTrue("\(error)".contains("tintcolor must be #rrggbb or #aarrggbb"), "\(bad): \(error)")
            }
        }
    }

    func testTintOfALayerThatIsNotATileLayerIsRefused() {
        let group = ##"{"type":"group","name":"g","tintcolor":"#8040c0","layers":[]}"##
        XCTAssertThrowsError(try LoomTiled.parse(map(group))) { error in
            XCTAssertTrue("\(error)".contains("tintcolor of a group layer is not supported yet"), "\(error)")
        }
    }

    func testTintSurvivesTheCompiledTilemapValue() throws {
        let parsed = try LoomTiled.parse(map(layer(##""tintcolor":"#8040c0""##) + "," + layer(#""visible":false"#, name: "b")))
        let round = try XCTUnwrap(LoomGameValues.tilemap(LoomGameValues.tilemap(parsed)))
        XCTAssertEqual(round.map.layers.map { $0.tint }, [0x8040_C0FF, nil])
        XCTAssertEqual(round.map.layers.map { $0.gids }, parsed.layers.map { $0.gids })
        XCTAssertEqual(round.map.layers.map { $0.name }, ["a", "b"])
    }

    func testATilemapValueWithoutATintHasNone() throws {
        let value = LoomGameValues.tilemap(try LoomTiled.parse(map(layer())))
        guard case let .record(mapRecord) = value, let layers = mapRecord["layers"]?.asList,
              case let .record(layerRecord)? = layers.first else {
            return XCTFail("expected a tilemap value with one layer")
        }
        XCTAssertEqual(layerRecord["tint"]?.asInt, 0xFFFF_FFFF)
        XCTAssertNil(LoomGameValues.tilemap(.record(mapRecord))?.map.layers.first?.tint)
    }
}

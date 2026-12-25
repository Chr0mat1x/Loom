import Foundation
import LoomCore
import LoomGame
import LoomSIMD
import LoomTiledImport
import XCTest

final class TiledObjectPointsTests: XCTestCase {
    private func map(_ objects: String) -> String {
        """
        {"width":2,"height":2,"tilewidth":16,"tileheight":16,"layers":[{"type":"objectgroup","objects":[\(objects)]}]}
        """
    }

    func testPolygonAndPolylineObjectsKeepTheirPointsAndRotation() throws {
        let objects = try LoomTiled.parse(map("""
          {"id":1,"name":"zone","x":16,"y":32,"rotation":45,"polygon":[{"x":0,"y":0},{"x":16,"y":0},{"x":8,"y":12}]},
          {"id":2,"name":"path","x":4,"y":8,"polyline":[{"x":0,"y":0},{"x":10,"y":20}]},
          {"id":3,"name":"coin","x":1,"y":2,"width":8,"height":8}
        """)).objects
        XCTAssertEqual(objects[0].points, [SIMD2(0, 0), SIMD2(16, 0), SIMD2(8, 12)])
        XCTAssertTrue(objects[0].closed)
        XCTAssertEqual(objects[0].rotation, 45)
        XCTAssertEqual(objects[0].x, 16)
        XCTAssertEqual(objects[1].points, [SIMD2(0, 0), SIMD2(10, 20)])
        XCTAssertFalse(objects[1].closed)
        XCTAssertEqual(objects[2].points, [])
        XCTAssertEqual(objects[2].rotation, 0)
    }

    func testBrokenPointListsAreRefused() throws {
        func error(_ objects: String) -> String? {
            do {
                _ = try LoomTiled.parse(map(objects))
                return nil
            } catch {
                return "\(error)"
            }
        }
        XCTAssertTrue(error(#"{"id":1,"x":0,"y":0,"polygon":[{"x":0,"y":0},{"x":1,"y":1}]}"#)?.contains("needs at least 3 points") == true)
        XCTAssertTrue(error(#"{"id":1,"x":0,"y":0,"polyline":[{"x":0,"y":0}]}"#)?.contains("needs at least 2 points") == true)
        XCTAssertTrue(error(#"{"id":1,"x":0,"y":0,"polygon":5}"#)?.contains("polygon must be an array") == true)
        let many = (0 ..< 300).map { "{\"x\":\($0),\"y\":0}" }.joined(separator: ",")
        XCTAssertTrue(error("{\"id\":1,\"x\":0,\"y\":0,\"polygon\":[\(many)]}")?.contains("more than 256 points") == true)
    }

    func testPointsAndRotationSurviveTheCompiledTilemapValue() throws {
        let parsed = try LoomTiled.parse(map("""
          {"id":1,"name":"path","x":4,"y":8,"rotation":-30,"polyline":[{"x":0,"y":0},{"x":10,"y":20}]},
          {"id":2,"name":"zone","x":2,"y":2,"polygon":[{"x":0,"y":0},{"x":16,"y":0},{"x":8,"y":12}]}
        """))
        let round = try XCTUnwrap(LoomGameValues.tilemap(LoomGameValues.tilemap(parsed)))
        XCTAssertEqual(round.map.objects, parsed.objects)
        let list = try XCTUnwrap(LoomGameValues.objects(parsed).asList)
        let first = try XCTUnwrap(list.first)
        guard case let .record(record) = first else { return XCTFail("expected an object record") }
        XCTAssertEqual(record["closed"]?.isTruthy, false)
        XCTAssertEqual(record["rotation"]?.asDouble, -30)
        XCTAssertEqual(record["points"]?.asList?.count, 2)
        XCTAssertEqual(record["points"]?.asList?.first?.asList?.first?.asDouble, 0)
    }
}

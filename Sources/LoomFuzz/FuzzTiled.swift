import Foundation
import LoomGame
import LoomTiledImport

extension LoomFuzz {
    static let tiledCorpus: [Data] = [
        Data(#"{"width":2,"height":2,"tilewidth":16,"tileheight":16,"tilesets":[{"firstgid":1,"image":"tiles.png","imagewidth":32,"imageheight":32,"tilecount":4,"columns":2,"tiles":[{"id":0,"class":"solid"},{"id":1,"class":"oneWay"}]}],"layers":[{"type":"tilelayer","name":"ground","data":[1,2,3,0]},{"type":"objectgroup","name":"things","objects":[{"id":1,"type":"spawn","x":4,"y":8,"width":16,"height":8,"properties":[{"name":"hp","type":"int","value":3}]},{"id":2,"type":"zone","x":0,"y":0,"width":32,"height":32,"ellipse":true}]}]}"#.utf8),
        Data(#"{"width":2,"height":2,"tilewidth":16,"tileheight":16,"tilesets":[{"firstgid":1,"image":"t.png","imagewidth":16,"imageheight":16,"tilecount":1,"columns":1}],"layers":[{"type":"tilelayer","name":"ground","encoding":"base64","compression":"zlib","data":"eJxjZGBgYAJiZiBmAWIAAGAACw=="}]}"#.utf8),
    ]

    static func tiledInput(_ rng: inout LoomFuzzRng, iteration: Int) -> Data {
        if rng.chance(8) {
            return Data((0 ..< rng.below(128)).map { _ in UInt8(rng.below(256)) })
        }
        return mutate(rng.pick(tiledCorpus), &rng)
    }

    static func executeTiled(_ data: Data) {
        guard let map = try? LoomTiled.parse(data) else { return }
        precondition(map.width > 0 && map.height > 0)
        precondition(map.tileWidth > 0 && map.tileHeight > 0)
        for tileset in map.tilesets {
            precondition(tileset.firstGid >= 1)
            precondition(tileset.columns >= 0 && tileset.tileCount >= 0)
            precondition(tileset.margin >= 0 && tileset.spacing >= 0)
        }
        for layer in map.layers {
            precondition(layer.hasValidExtent)
            precondition(layer.opacity.isFinite && layer.opacity >= 0 && layer.opacity <= 1)
            precondition(layer.offset.x.isFinite && layer.offset.y.isFinite)
            precondition(layer.parallax.x.isFinite && layer.parallax.y.isFinite)
            for gid in layer.gids where gid != 0 {
                guard let found = map.tileset(for: gid) else { continue }
                precondition(map.tilesets.indices.contains(found.index))
                let rect = map.tilesets[found.index].sourceRect(local: found.local)
                precondition(rect.width >= 0 && rect.height >= 0)
            }
        }
        for object in map.objects {
            precondition(object.x.isFinite && object.y.isFinite && object.width.isFinite && object.height.isFinite)
        }
        for x in 0 ..< map.width {
            for y in 0 ..< map.height {
                _ = map.collision(x, y)
            }
        }
    }
}

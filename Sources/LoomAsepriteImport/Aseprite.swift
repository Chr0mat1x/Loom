import Foundation
import LoomWireBytes

public struct LoomAsepriteError: Error, Equatable, CustomStringConvertible {
    public var message: String
    public var description: String { message }
    public init(_ message: String) { self.message = message }
}

public struct LoomAsepriteDocument: Equatable {
    public enum TagDirection: Int, Equatable {
        case forward = 0
        case reverse = 1
        case pingPong = 2
        case pingPongReverse = 3
    }

    public struct Tag: Equatable {
        public var name: String
        public var from: Int
        public var to: Int
        public var direction: TagDirection
        public var repeatCount: Int

        public init(name: String, from: Int, to: Int, direction: TagDirection, repeatCount: Int) {
            self.name = name
            self.from = from
            self.to = to
            self.direction = direction
            self.repeatCount = repeatCount
        }
    }

    public struct Slice: Equatable {
        public struct NinePatch: Equatable {
            public var x: Int32
            public var y: Int32
            public var width: Int32
            public var height: Int32
        }
        public struct Pivot: Equatable {
            public var x: Int32
            public var y: Int32
        }
        public var name: String
        public var frame: Int
        public var x: Int32
        public var y: Int32
        public var width: Int32
        public var height: Int32
        public var ninePatch: NinePatch?
        public var pivot: Pivot?
    }

    public struct Layer: Equatable {
        public enum Kind: Int, Equatable {
            case normal = 0
            case group = 1
            case tilemap = 2
        }
        public var name: String
        public var kind: Kind
        public var visible: Bool
        public var opacity: Int
        public var blendMode: Int
        public var childLevel: Int

        public init(name: String, kind: Kind, visible: Bool, opacity: Int, blendMode: Int, childLevel: Int) {
            self.name = name
            self.kind = kind
            self.visible = visible
            self.opacity = opacity
            self.blendMode = blendMode
            self.childLevel = childLevel
        }
    }

    public struct Cel: Equatable {
        public enum Kind: Equatable {
            case raw
            case linked(frame: Int)
            case compressed
        }
        public var layer: Int
        public var x: Int
        public var y: Int
        public var opacity: Int
        public var zIndex: Int
        public var kind: Kind
        public var width: Int
        public var height: Int
        public var pixels: [UInt8]

        public init(layer: Int, x: Int, y: Int, opacity: Int, zIndex: Int = 0, kind: Kind, width: Int, height: Int, pixels: [UInt8]) {
            self.layer = layer
            self.x = x
            self.y = y
            self.opacity = opacity
            self.zIndex = zIndex
            self.kind = kind
            self.width = width
            self.height = height
            self.pixels = pixels
        }
    }

    public struct Frame: Equatable {
        public var duration: Int
        public var cels: [Cel]

        public init(duration: Int, cels: [Cel]) {
            self.duration = duration
            self.cels = cels
        }
    }

    public let width: Int
    public let height: Int
    public let depth: Int
    public let transparentIndex: Int?
    public let frames: [Frame]
    public let layers: [Layer]
    public let tags: [Tag]
    public let slices: [Slice]
    public let palette: [UInt32]

    public var bytesPerPixel: Int { depth / 8 }
}

public enum LoomAseprite {
    static let magic = 0xA5E0
    static let frameMagic: UInt16 = 0xF1FA
    static let maxBytes = 1 << 26
    static let maxSide = 4096
    static let maxFrames = 4096
    static let maxLayers = 256
    static let maxTags = 1024
    static let maxSlices = 4096
    static let maxCelsPerFrame = 4096

    public static func parse(_ bytes: [UInt8]) throws -> LoomAsepriteDocument {
        guard bytes.count <= maxBytes else { throw LoomAsepriteError("aseprite file is larger than \(maxBytes >> 20) MB") }
        var reader = Reader(bytes)
        return try readDocument(&reader, bytes.count)
    }

    private struct Reader {
        let bytes: [UInt8]
        let limit: Int
        var index: Int = 0

        init(_ bytes: [UInt8]) {
            self.bytes = bytes
            self.limit = bytes.count
        }

        mutating func read8(_ count: Int) throws -> [UInt8] {
            guard count >= 0, index <= limit - count else { throw LoomAsepriteError("aseprite file is truncated") }
            defer { index += count }
            return Array(bytes[index ..< index + count])
        }
        mutating func uint8() throws -> Int { Int(try read8(1)[0]) }
        mutating func skip(_ count: Int) throws { _ = try read8(count) }
        mutating func uint16() throws -> Int {
            let b = try read8(2)
            return Int(b[0]) | Int(b[1]) << 8
        }
        mutating func int16() throws -> Int {
            let value = try uint16()
            return value >= 0x8000 ? value - 0x10000 : value
        }
        mutating func uint32() throws -> Int {
            let b = try read8(4)
            return Int(b[0]) | Int(b[1]) << 8 | Int(b[2]) << 16 | Int(b[3]) << 24
        }
        mutating func int32() throws -> Int32 {
            Int32(bitPattern: UInt32(try uint32()))
        }
        mutating func string() throws -> String {
            let count = try uint16()
            let bytes = try read8(count)
            guard let text = String(bytes: bytes, encoding: .utf8) else { throw LoomAsepriteError("aseprite string is not UTF-8") }
            return text
        }
    }

    private static func readDocument(_ r: inout Reader, _ fileBytes: Int) throws -> LoomAsepriteDocument {
        let fileSize = try r.uint32()
        guard fileSize <= fileBytes else { throw LoomAsepriteError("aseprite file size does not match its header") }
        let magic = try r.uint16()
        guard magic == Self.magic else { throw LoomAsepriteError("not an ASE file (magic \(String(format: "%04X", magic)))") }
        let framesCount = try r.uint16()
        let width = try r.uint16()
        let height = try r.uint16()
        let depth = try r.uint16()
        guard width >= 1, height >= 1, width <= maxSide, height <= maxSide else { throw LoomAsepriteError("aseprite canvas is \(width) by \(height), limit \(maxSide)") }
        guard depth == 8 || depth == 16 || depth == 32 else { throw LoomAsepriteError("aseprite colour depth is \(depth), not 8, 16 or 32") }
        guard framesCount >= 1, framesCount <= maxFrames else { throw LoomAsepriteError("aseprite has \(framesCount) frames, limit \(maxFrames)") }
        let flags = try r.uint32()
        _ = try r.uint16() // deprecated speed
        _ = try r.uint32()
        _ = try r.uint32()
        let transparentIndex = try r.uint8()
        try r.skip(3)
        _ = try r.uint16() // number of colors, deprecated
        try r.skip(2)      // pixel width, pixel height
        try r.skip(4)      // grid position
        try r.skip(4)      // grid size
        try r.skip(84)     // reserved
        let layersHaveUUID = flags & 4 != 0
        let bytesPerPixel = depth / 8

        var frames: [LoomAsepriteDocument.Frame] = []
        var layers: [LoomAsepriteDocument.Layer] = []
        var tags: [LoomAsepriteDocument.Tag] = []
        var slices: [LoomAsepriteDocument.Slice] = []
        var palette: [UInt32] = []

        for _ in 0 ..< framesCount {
            let frameBytes = try r.uint32()
            guard frameBytes >= 16 else { throw LoomAsepriteError("aseprite frame has an invalid size") }
            let end = r.index + frameBytes - 4
            guard end <= r.limit, end >= r.index else { throw LoomAsepriteError("aseprite file is truncated at a frame") }
            let frameMagic = try r.uint16()
            guard frameMagic == Self.frameMagic else { throw LoomAsepriteError("aseprite frame has a bad magic") }
            let oldChunks = try r.uint16()
            let duration = try r.uint16()
            try r.skip(2)
            var chunkCount = try r.uint32()
            if oldChunks != 0xFFFF, chunkCount == 0 { chunkCount = oldChunks }
            guard chunkCount >= 0, chunkCount <= 1 << 16 else { throw LoomAsepriteError("aseprite frame has too many chunks") }
            var cels: [LoomAsepriteDocument.Cel] = []
            for _ in 0 ..< chunkCount {
                guard r.index + 6 <= end else { throw LoomAsepriteError("aseprite frame is truncated inside its chunks") }
                let chunkSize = try r.uint32()
                let chunkType = try r.uint16()
                guard chunkSize >= 6, r.index + chunkSize - 6 <= end else { throw LoomAsepriteError("aseprite frame has a chunk that overruns it") }
                let chunkEnd = r.index + chunkSize - 6
                switch chunkType {
                case 0x2004: try readLayer(&r, chunkEnd, layersHaveUUID, &layers)
                case 0x2005: try readCel(&r, chunkEnd, layerCount: layers.count, bytesPerPixel: bytesPerPixel, &cels)
                case 0x2018: try readTags(&r, chunkEnd, &tags)
                case 0x2019: try readPalette(&r, chunkEnd, &palette)
                case 0x2022: try readSlices(&r, chunkEnd, &slices)
                default: break
                }
                r.index = chunkEnd
            }
            frames.append(LoomAsepriteDocument.Frame(duration: duration, cels: cels))
        }
        return LoomAsepriteDocument(width: width, height: height, depth: depth, transparentIndex: transparentIndex == 0 ? nil : transparentIndex, frames: frames, layers: layers, tags: tags, slices: slices, palette: palette)
    }

    private static func readLayer(_ r: inout Reader, _ end: Int, _ hasUUID: Bool, _ layers: inout [LoomAsepriteDocument.Layer]) throws {
        guard layers.count < maxLayers else { throw LoomAsepriteError("aseprite has more than \(maxLayers) layers") }
        let flags = try r.uint16()
        let type = try r.uint16()
        let childLevel = try r.uint16()
        try r.skip(4) // default width, height
        let blendMode = try r.uint16()
        let opacity = try r.uint8()
        try r.skip(3)
        let name = try r.string()
        if type == 2 { try r.skip(4) } // tileset index
        if hasUUID { try r.skip(16) }
        guard r.index <= end else { throw LoomAsepriteError("aseprite layer is truncated") }
        guard let kind = LoomAsepriteDocument.Layer.Kind(rawValue: type) else { throw LoomAsepriteError("aseprite has an unknown layer type \(type)") }
        layers.append(LoomAsepriteDocument.Layer(name: name, kind: kind, visible: flags & 1 != 0, opacity: opacity, blendMode: blendMode, childLevel: childLevel))
    }

    private static func readCel(_ r: inout Reader, _ end: Int, layerCount: Int, bytesPerPixel: Int, _ cels: inout [LoomAsepriteDocument.Cel]) throws {
        guard cels.count < maxCelsPerFrame else { throw LoomAsepriteError("aseprite frame has more than \(maxCelsPerFrame) cels") }
        let layer = try r.uint16()
        let x = try r.int16()
        let y = try r.int16()
        let opacity = try r.uint8()
        let type = try r.uint16()
        let zIndex = try r.int16()
        try r.skip(5)
        guard layer < layerCount else { throw LoomAsepriteError("aseprite cel names layer \(layer), but only \(layerCount) declared") }
        switch type {
        case 0:
            let w = try r.uint16(), h = try r.uint16()
            try validateCelSize(w, h)
            let pixels = try r.read8(w * h * bytesPerPixel)
            cels.append(LoomAsepriteDocument.Cel(layer: layer, x: x, y: y, opacity: opacity, zIndex: zIndex, kind: .raw, width: w, height: h, pixels: pixels))
        case 1:
            let linked = try r.uint16()
            cels.append(LoomAsepriteDocument.Cel(layer: layer, x: x, y: y, opacity: opacity, zIndex: zIndex, kind: .linked(frame: linked), width: 0, height: 0, pixels: []))
        case 2:
            let w = try r.uint16(), h = try r.uint16()
            try validateCelSize(w, h)
            let len = try r.uint32()
            guard len >= 1, len <= 1 << 24 else { throw LoomAsepriteError("aseprite compressed cel has an invalid length") }
            let compressed = try r.read8(len)
            guard let inflated = LoomInflater.zlib(compressed, expected: w * h * bytesPerPixel) else {
                throw LoomAsepriteError("aseprite compressed cel does not inflate to \(w) by \(h) pixels")
            }
            cels.append(LoomAsepriteDocument.Cel(layer: layer, x: x, y: y, opacity: opacity, zIndex: zIndex, kind: .compressed, width: w, height: h, pixels: inflated))
        case 3:
            throw LoomAsepriteError("aseprite tilemap cels are not supported")
        default:
            throw LoomAsepriteError("aseprite has an unknown cel type \(type)")
        }
        guard r.index <= end else { throw LoomAsepriteError("aseprite cel is truncated") }
    }

    private static func validateCelSize(_ w: Int, _ h: Int) throws {
        guard w >= 0, h >= 0, w <= maxSide, h <= maxSide else { throw LoomAsepriteError("aseprite cel size \(w) by \(h) is outside the limits") }
    }

    private static func readTags(_ r: inout Reader, _ end: Int, _ tags: inout [LoomAsepriteDocument.Tag]) throws {
        let count = try r.uint16()
        try r.skip(8)
        guard count <= maxTags else { throw LoomAsepriteError("aseprite has more than \(maxTags) tags") }
        for _ in 0 ..< count {
            let from = try r.uint16()
            let to = try r.uint16()
            let directionRaw = try r.uint8()
            let repeatCount = try r.uint16()
            try r.skip(6)
            try r.skip(3) // deprecated tag colour
            try r.skip(1) // extra
            let name = try r.string()
            guard to >= from else { throw LoomAsepriteError("aseprite tag \(name) runs backwards") }
            guard let direction = LoomAsepriteDocument.TagDirection(rawValue: directionRaw) else { throw LoomAsepriteError("aseprite tag \(name) has an unknown direction") }
            tags.append(LoomAsepriteDocument.Tag(name: name, from: from, to: to, direction: direction, repeatCount: repeatCount))
        }
        guard r.index <= end else { throw LoomAsepriteError("aseprite tags overrun their chunk") }
    }

    private static func readPalette(_ r: inout Reader, _ end: Int, _ palette: inout [UInt32]) throws {
        _ = try r.uint32() // total size
        let first = try r.uint32()
        let last = try r.uint32()
        try r.skip(8)
        let count = last - first + 1
        guard count >= 1, count <= 4096, r.index <= end else { throw LoomAsepriteError("aseprite palette chunk is malformed") }
        if palette.count < last + 1 {
            palette.append(contentsOf: repeatElement(0, count: last + 1 - palette.count))
        }
        for i in first ... last {
            let flags = try r.uint16()
            let rgba = (UInt32(try r.uint8()) << 24) | (UInt32(try r.uint8()) << 16) | (UInt32(try r.uint8()) << 8) | UInt32(try r.uint8())
            palette[i] = rgba
            if flags & 1 != 0 { _ = try r.string() }
        }
        guard r.index <= end else { throw LoomAsepriteError("aseprite palette overruns its chunk") }
    }

    private static func readSlices(_ r: inout Reader, _ end: Int, _ slices: inout [LoomAsepriteDocument.Slice]) throws {
        let count = try r.uint32()
        let flags = try r.uint32()
        try r.skip(4) // reserved
        let name = try r.string()
        guard count <= maxSlices else { throw LoomAsepriteError("aseprite has more than \(maxSlices) slices") }
        for _ in 0 ..< count {
            let frame = try r.uint32()
            let x = try r.int32(), y = try r.int32()
            let w = Int32(try r.uint32()), h = Int32(try r.uint32())
            var ninePatch: LoomAsepriteDocument.Slice.NinePatch?
            if flags & 1 != 0 {
                ninePatch = LoomAsepriteDocument.Slice.NinePatch(x: try r.int32(), y: try r.int32(), width: Int32(try r.uint32()), height: Int32(try r.uint32()))
            }
            var pivot: LoomAsepriteDocument.Slice.Pivot?
            if flags & 2 != 0 {
                pivot = LoomAsepriteDocument.Slice.Pivot(x: try r.int32(), y: try r.int32())
            }
            slices.append(LoomAsepriteDocument.Slice(name: name, frame: frame, x: x, y: y, width: w, height: h, ninePatch: ninePatch, pivot: pivot))
        }
        guard r.index <= end else { throw LoomAsepriteError("aseprite slices overrun their chunk") }
    }
}
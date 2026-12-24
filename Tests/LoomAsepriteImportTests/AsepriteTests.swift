import XCTest
import LoomGame
import LoomCore
import LoomCompiler
@testable import LoomAsepriteImport

final class AsepriteBuilder {
    var bytes: [UInt8] = []

    func u8(_ v: Int) { bytes.append(UInt8(truncatingIfNeeded: v)) }
    func u16(_ v: Int) { u8(v); u8(v >> 8) }
    func i16(_ v: Int) { u16(v & 0xFFFF) }
    func u32(_ v: Int) { u8(v); u8(v >> 8); u8(v >> 16); u8(v >> 24) }
    func i32(_ v: Int) { u32(v) }
    func zeros(_ count: Int) { bytes.append(contentsOf: repeatElement(0, count: count)) }
    func string(_ s: String) { u16(s.utf8.count); s.utf8.forEach { u8(Int($0)) } }

    func chunk(_ type: Int, _ body: [UInt8]) {
        u32(body.count + 6)
        u16(type)
        bytes.append(contentsOf: body)
    }

    func build() -> [UInt8] {
        let size = bytes.count
        for i in 0 ..< 4 {
            bytes[i] = UInt8(truncatingIfNeeded: (size >> (8 * i)) & 0xFF)
        }
        return bytes
    }
}

func makeMinimalAseprite(compressedBits: Bool, linked: Bool) -> [UInt8] {
    let b = AsepriteBuilder()
    // Header (128 bytes)
    b.u32(0) // file size, filled at the end
    b.u16(0xA5E0) // magic
    b.u16(2) // frames
    b.u16(8) // width
    b.u16(8) // height
    b.u16(32) // RGBA
    b.u32(0) // flags
    b.u16(0) // deprecated speed
    b.u32(0)
    b.u32(0)
    b.u8(0) // transparent index
    b.zeros(3)
    b.u16(0) // colors
    b.zeros(2)
    b.zeros(4) // grid position
    b.zeros(4) // grid size
    b.zeros(84)

    // Frame 0
    var f0 = AsepriteBuilder()
    var layerBody = AsepriteBuilder()
    layerBody.u16(1) // flags: visible
    layerBody.u16(0) // normal layer
    layerBody.u16(0) // child level
    layerBody.u16(8) // default width
    layerBody.u16(8) // default height
    layerBody.u16(0) // blend: normal
    layerBody.u8(255) // opacity
    layerBody.zeros(3)
    layerBody.string("skin")
    f0.chunk(0x2004, layerBody.bytes)

    var celBody = AsepriteBuilder()
    celBody.u16(0) // layer index
    celBody.i16(0) // x
    celBody.i16(0) // y
    celBody.u8(255) // opacity
    celBody.u16(linked ? 1 : 0) // raw or linked
    celBody.i16(0) // z-index
    celBody.zeros(5)
    if linked {
        celBody.u16(0) // frame to link
    } else {
        celBody.u16(2) // width
        celBody.u16(2) // height
        celBody.bytes.append(contentsOf: [1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 255])
    }
    f0.chunk(0x2005, celBody.bytes)

    var tagBody = AsepriteBuilder()
    tagBody.u16(1)
    tagBody.zeros(8)
    tagBody.u16(0) // from
    tagBody.u16(1) // to
    tagBody.u8(0) // forward
    tagBody.u16(0) // repeat
    tagBody.zeros(6)
    tagBody.zeros(3) // colour
    tagBody.u8(0)
    tagBody.string("run")
    f0.chunk(0x2018, tagBody.bytes)

    var sliceBody = AsepriteBuilder()
    sliceBody.u32(1) // count
    sliceBody.u32(2) // flags: pivot
    sliceBody.u32(0) // reserved
    sliceBody.string("head")
    sliceBody.u32(0) // frame
    sliceBody.i32(5) // x
    sliceBody.i32(7) // y
    sliceBody.u32(10) // width
    sliceBody.u32(12) // height
    sliceBody.i32(2) // pivot x
    sliceBody.i32(3) // pivot y
    f0.chunk(0x2022, sliceBody.bytes)

    // Frame 1
    var f1 = AsepriteBuilder()
    var cel1 = AsepriteBuilder()
    cel1.u16(0)
    cel1.i16(1)
    cel1.i16(1)
    cel1.u8(128)
    cel1.u16(compressedBits ? 2 : 0)
    cel1.i16(0)
    cel1.zeros(5)
    cel1.u16(2)
    cel1.u16(2)
    if compressedBits {
        cel1.u32(11)
        cel1.bytes.append(contentsOf: [120, 156, 99, 96, 64, 5, 0, 0, 16, 0, 1]) // zlib of 16 zero bytes
    } else {
        cel1.bytes.append(contentsOf: repeatElement(0, count: 16))
    }
    f1.chunk(0x2005, cel1.bytes)

    // Compose frames
    func frame(_ body: [UInt8], duration: Int, chunkCount: Int) -> [UInt8] {
        var out = AsepriteBuilder()
        let magic: [UInt8] = [0xFA, 0xF1]
        out.bytes.append(contentsOf: magic)
        out.u16(chunkCount) // old chunk count
        out.u16(duration)
        out.zeros(2)
        out.u32(0) // new chunk count -> old is used
        out.bytes.append(contentsOf: body)
        let size = out.bytes.count + 4
        var header = AsepriteBuilder()
        header.u32(size)
        header.bytes.append(contentsOf: out.bytes)
        return header.bytes
    }

    b.bytes.append(contentsOf: frame(f0.bytes, duration: 100, chunkCount: 4))
    b.bytes.append(contentsOf: frame(f1.bytes, duration: 150, chunkCount: 1))
    return b.build()
}

final class LoomAsepriteImportTests: XCTestCase {
    func testParsesRawCellsLayersTagsAndSlices() throws {
        let doc = try LoomAseprite.parse(makeMinimalAseprite(compressedBits: false, linked: false))
        XCTAssertEqual(doc.width, 8)
        XCTAssertEqual(doc.height, 8)
        XCTAssertEqual(doc.depth, 32)
        XCTAssertEqual(doc.bytesPerPixel, 4)
        XCTAssertEqual(doc.frames.count, 2)
        XCTAssertEqual(doc.frames[0].duration, 100)
        XCTAssertEqual(doc.frames[1].duration, 150)
        XCTAssertEqual(doc.layers.count, 1)
        XCTAssertEqual(doc.layers[0].name, "skin")
        XCTAssertTrue(doc.layers[0].visible)
        XCTAssertEqual(doc.frames[0].cels.count, 1)
        XCTAssertEqual(doc.frames[0].cels[0].width, 2)
        XCTAssertEqual(doc.frames[0].cels[0].pixels, [1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 255])
        XCTAssertEqual(doc.tags.count, 1)
        XCTAssertEqual(doc.tags[0].name, "run")
        XCTAssertEqual(doc.tags[0].to, 1)
        XCTAssertEqual(doc.slices.count, 1)
        XCTAssertEqual(doc.slices[0].name, "head")
        XCTAssertEqual(doc.slices[0].pivot, LoomAsepriteDocument.Slice.Pivot(x: 2, y: 3))
        XCTAssertNil(doc.slices[0].ninePatch)
    }

    func testParsesCompressedCells() throws {
        let doc = try LoomAseprite.parse(makeMinimalAseprite(compressedBits: true, linked: false))
        XCTAssertEqual(doc.frames[1].cels[0].kind, .compressed)
        XCTAssertEqual(doc.frames[1].cels[0].pixels, [UInt8](repeating: 0, count: 16))
        XCTAssertEqual(doc.frames[1].cels[0].opacity, 128)
        XCTAssertEqual(doc.frames[1].cels[0].x, 1)
        XCTAssertEqual(doc.frames[1].cels[0].y, 1)
    }

    func testParsesLinkedCells() throws {
        let doc = try LoomAseprite.parse(makeMinimalAseprite(compressedBits: false, linked: true))
        XCTAssertEqual(doc.frames[0].cels[0].kind, .linked(frame: 0))
    }

    func testRefusesTilemapCells() {
        XCTAssertThrowsError(try LoomAseprite.parse(tilemapCelFile())) { error in
            guard let e = error as? LoomAsepriteError else { return XCTFail("unexpected error \(error)") }
            XCTAssertTrue(e.message.contains("tilemap"))
        }
    }

    func testRefusesTruncatedAndBadFiles() {
        let valid = makeMinimalAseprite(compressedBits: false, linked: false)
        XCTAssertThrowsError(try LoomAseprite.parse(Array(valid.prefix(valid.count - 3))))
        var bad = valid
        bad[5] = 0x42
        XCTAssertThrowsError(try LoomAseprite.parse(bad))
        XCTAssertThrowsError(try LoomAseprite.parse(Array("hello".utf8)))
    }

    func testRefusesOversizedCanvas() {
        var b = AsepriteBuilder()
        b.u32(0)
        b.u16(0xA5E0)
        b.u16(1)
        b.u16(5000)
        b.u16(5000)
        b.u16(32)
        b.zeros(118)
        var file = b.build()
        file[0] = UInt8(file.count & 0xFF)
        file[1] = UInt8((file.count >> 8) & 0xFF)
        file[2] = UInt8((file.count >> 16) & 0xFF)
        file[3] = UInt8((file.count >> 24) & 0xFF)
        XCTAssertThrowsError(try LoomAseprite.parse(file))
    }

    private func tilemapCelFile() throws -> [UInt8] {
        let b = AsepriteBuilder()
        b.u32(0) // file size, filled below
        b.u16(0xA5E0)
        b.u16(1)
        b.u16(8)
        b.u16(8)
        b.u16(32)
        b.u32(0)
        b.u16(0)
        b.u32(0)
        b.u32(0)
        b.u8(0)
        b.zeros(3)
        b.u16(0)
        b.zeros(2)
        b.zeros(4)
        b.zeros(4)
        b.zeros(84)

        var layerBody = AsepriteBuilder()
        layerBody.u16(1)
        layerBody.u16(0)
        layerBody.u16(0)
        layerBody.u16(8)
        layerBody.u16(8)
        layerBody.u16(0)
        layerBody.u8(255)
        layerBody.zeros(3)
        layerBody.string("skin")

        var celBody = AsepriteBuilder()
        celBody.u16(0)
        celBody.i16(0)
        celBody.i16(0)
        celBody.u8(255)
        celBody.u16(3) // tilemap cell
        celBody.i16(0)
        celBody.zeros(5)

        var chunks = AsepriteBuilder()
        chunks.chunk(0x2004, layerBody.bytes)
        chunks.chunk(0x2005, celBody.bytes)

        var frame = AsepriteBuilder()
        frame.bytes.append(contentsOf: [0xFA, 0xF1])
        frame.u16(2) // old chunk count
        frame.u16(100)
        frame.zeros(2)
        frame.u32(0)
        frame.bytes.append(contentsOf: chunks.bytes)
        let frameSize = frame.bytes.count + 4
        var frameHeader = AsepriteBuilder()
        frameHeader.u32(frameSize)
        frameHeader.bytes.append(contentsOf: frame.bytes)

        b.bytes.append(contentsOf: frameHeader.bytes)
        return b.build()
    }
}

func makeStackedAseprite() -> [UInt8] {
    func layer(_ name: String) -> [UInt8] {
        let l = AsepriteBuilder()
        l.u16(1) // visible
        l.u16(0) // normal
        l.u16(0) // child
        l.u16(4) // w
        l.u16(4) // h
        l.u16(0) // blend
        l.u8(255)
        l.zeros(3)
        l.string(name)
        return l.bytes
    }
    func solid(_ r: UInt8, _ g: UInt8, _ b: UInt8, _ a: UInt8, _ n: Int) -> [UInt8] {
        var out: [UInt8] = []
        out.reserveCapacity(n * 4)
        for _ in 0 ..< n { out.append(r); out.append(g); out.append(b); out.append(a) }
        return out
    }
    func cel(_ layer: Int, _ x: Int, _ y: Int, _ w: Int, _ h: Int, _ pixels: [UInt8]) -> [UInt8] {
        let c = AsepriteBuilder()
        c.u16(layer); c.i16(x); c.i16(y); c.u8(255); c.u16(0); c.i16(0); c.zeros(5)
        c.u16(w); c.u16(h)
        c.bytes.append(contentsOf: pixels)
        return c.bytes
    }
    let b = AsepriteBuilder()
    b.u32(0); b.u16(0xA5E0); b.u16(2); b.u16(4); b.u16(4); b.u16(32); b.u32(0)
    b.u16(0); b.u32(0); b.u32(0); b.u8(0); b.zeros(3); b.u16(0); b.zeros(2)
    b.zeros(4); b.zeros(4); b.zeros(84)

    var f0 = AsepriteBuilder()
    f0.chunk(0x2004, layer("bg"))
    f0.chunk(0x2004, layer("fg"))
    f0.chunk(0x2005, cel(0, 0, 0, 4, 4, solid(255, 0, 0, 255, 16)))
    f0.chunk(0x2005, cel(1, 0, 0, 2, 2, solid(0, 0, 255, 128, 4)))
    let tag = AsepriteBuilder()
    tag.u16(1); tag.zeros(8); tag.u16(0); tag.u16(1); tag.u8(0); tag.u16(0); tag.zeros(6)
    tag.zeros(3); tag.u8(0); tag.string("run")
    f0.chunk(0x2018, tag.bytes)

    var f1 = AsepriteBuilder()
    f1.chunk(0x2005, cel(0, 0, 0, 4, 4, solid(0, 255, 0, 255, 16)))

    for (i, frameBody) in [f0, f1].enumerated() {
        var frame = AsepriteBuilder()
        frame.bytes.append(contentsOf: [0xFA, 0xF1])
        frame.u16(i == 0 ? 5 : 1) // chunk count
        frame.u16(100)
        frame.zeros(2)
        frame.u32(0)
        frame.bytes.append(contentsOf: frameBody.bytes)
        let frameSize = frame.bytes.count + 4
        var frameHeader = AsepriteBuilder()
        frameHeader.u32(frameSize)
        frameHeader.bytes.append(contentsOf: frame.bytes)
        b.bytes.append(contentsOf: frameHeader.bytes)
    }
    return b.build()
}

final class LoomAsepriteCompositorTests: XCTestCase {
    func testCompositesLayersInOrderWithOpacity() throws {
        let doc = try LoomAseprite.parse(makeStackedAseprite())
        let frames = try doc.compositedFrames()
        XCTAssertEqual(frames.count, 2)
        func px(_ f: [UInt8], _ x: Int, _ y: Int) -> [UInt8] {
            let i = (y * 4 + x) * 4
            return [f[i], f[i + 1], f[i + 2], f[i + 3]]
        }
        XCTAssertEqual(px(frames[0].pixels, 0, 0), [127, 0, 128, 255]) // 50% blue over red
        XCTAssertEqual(px(frames[0].pixels, 2, 2), [255, 0, 0, 255])
        XCTAssertEqual(px(frames[1].pixels, 0, 0), [0, 255, 0, 255])
    }

    func testBuildsSpriteSheetWithTagClips() throws {
        let doc = try LoomAseprite.parse(makeStackedAseprite())
        let build = try doc.makeSpriteSheet(named: "hero", columns: 2)
        XCTAssertEqual(build.sheet.frameWidth, 4)
        XCTAssertEqual(build.sheet.frameHeight, 4)
        XCTAssertEqual(build.sheet.columns, 2)
        XCTAssertEqual(build.art.width, 8)
        XCTAssertEqual(build.art.height, 4)
        XCTAssertEqual(build.art.palette.count, 4) // transparent + red + blended blue + green
        XCTAssertEqual(build.art.indices.count, 32)
        let clip = build.sheet.clips.first { $0.name == "run" }
        XCTAssertEqual(clip?.frames, [0, 1])
        XCTAssertEqual(build.sheet.clips.count, 1)
    }

    func testRefusesMoreThanSixtyColors() throws {
        let b = AsepriteBuilder()
        b.u32(0); b.u16(0xA5E0); b.u16(1); b.u16(8); b.u16(8); b.u16(32); b.u32(0)
        b.u16(0); b.u32(0); b.u32(0); b.u8(0); b.zeros(3); b.u16(0); b.zeros(2)
        b.zeros(4); b.zeros(4); b.zeros(84)
        var f0 = AsepriteBuilder()
        let layer = AsepriteBuilder()
        layer.u16(1); layer.u16(0); layer.u16(0); layer.u16(8); layer.u16(8); layer.u16(0); layer.u8(255); layer.zeros(3); layer.string("many")
        f0.chunk(0x2004, layer.bytes)
        let cel = AsepriteBuilder()
        cel.u16(0); cel.i16(0); cel.i16(0); cel.u8(255); cel.u16(0); cel.i16(0); cel.zeros(5)
        cel.u16(8); cel.u16(8)
        for i in 0 ..< 64 {
            cel.u8(i); cel.u8(64 + i); cel.u8(128 + i); cel.u8(255)
        }
        f0.chunk(0x2005, cel.bytes)
        var frame = AsepriteBuilder()
        frame.bytes.append(contentsOf: [0xFA, 0xF1])
        frame.u16(2)
        frame.u16(100)
        frame.zeros(2)
        frame.u32(0)
        frame.bytes.append(contentsOf: f0.bytes)
        let frameSize = frame.bytes.count + 4
        var frameHeader = AsepriteBuilder()
        frameHeader.u32(frameSize)
        frameHeader.bytes.append(contentsOf: frame.bytes)
        b.bytes.append(contentsOf: frameHeader.bytes)
        let doc = try LoomAseprite.parse(b.build())
        XCTAssertThrowsError(try doc.makeSpriteSheet(named: "tooMany", columns: 1)) { error in
            guard let e = error as? LoomAsepriteError else { return XCTFail("unexpected \(error)") }
            XCTAssertTrue(e.message.contains("colours"))
        }
    }

    func testCompilesSpriteSheetFromAsepriteThroughCompiler() throws {
        let bytes = makeStackedAseprite()
        let modules: LoomModuleResolver = { _, _ in
            LoomModuleSource(id: "hero.aseprite", text: "", bytes: bytes)
        }
        let document = try LoomCompiler.compile("""
        spritesheet hero(aseprite: "hero.aseprite")
        VStack {
            Sprite("hero", clip: "run", scale: 1)
        }
        """, modules: modules, sourceID: "main.loom")
        XCTAssertNotNil(document)
    }
}
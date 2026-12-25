import Foundation
import LoomCore
import LoomCompiler

extension LoomFuzz {
    static let svgCorpus: [Data] = [
        Data(##"<svg width="9" height="7" viewBox="0 0 9 7"><path d="M0 0H9V7Z" fill="#ff0000"/></svg>"##.utf8),
        Data(##"<svg viewBox="0 0 4 4"><defs><linearGradient id="g"><stop stop-color="#fff"/><stop offset="1" stop-color="#000"/></linearGradient></defs><rect width="4" height="4" fill="url(#g)" transform="rotate(45)"/></svg>"##.utf8),
        Data(##"<svg width="2" height="2"><g opacity="0.7" clip-path="url(#c)"><circle cx="1" cy="1" r="1"/></g></svg>"##.utf8),
    ]

    static func svgInput(_ rng: inout LoomFuzzRng, iteration: Int) -> Data {
        if rng.chance(8) {
            return Data((0 ..< rng.below(128)).map { _ in UInt8(rng.below(256)) })
        }
        return mutate(rng.pick(svgCorpus), &rng)
    }

    static func executeSVG(_ data: Data) {
        guard let compiled = try? LoomSVG.compile(String(decoding: data, as: UTF8.self)) else { return }
        let content = compiled.vector.content
        precondition(content.width.isFinite && content.height.isFinite)
        precondition(content.width >= 0 && content.height >= 0)
        precondition(content.viewBox.allSatisfy { $0.isFinite })
        precondition(content.points.allSatisfy { $0.isFinite })
        precondition(content.transforms.allSatisfy { $0.isFinite })
        precondition(content.dashes.allSatisfy { $0.isFinite })
        if let decoded = try? LoomVector.decode(compiled.vector.encoded()) {
            precondition(decoded.content == content)
        }
    }
}

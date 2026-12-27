import CLoomHost
import Foundation
import PlatformLinux
import PlatformServices

public final class HostScreenCastBus: PortalScreenCastBus {
    private let read: (@escaping (UInt32?) -> Void) -> Void

    public convenience init() {
        self.init { reply in
            guard let bus = HostPortalBus.connect() else { return reply(nil) }
            bus.readScreenCastTypes(reply)
        }
    }

    init(read: @escaping (@escaping (UInt32?) -> Void) -> Void) {
        self.read = read
    }

    public func availableSourceTypes(reply: @escaping (UInt32?) -> Void) {
        read(reply)
    }
}

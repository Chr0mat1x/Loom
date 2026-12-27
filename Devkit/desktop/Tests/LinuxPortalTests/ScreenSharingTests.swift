import PlatformLinux
import PlatformServices
import XCTest
@testable import LinuxPortal

final class ScreenSharingTests: XCTestCase {
    func testTheKindsThePortalOffersBecomeTheOneSourceOfTheEngine() {
        var answer: (UInt32?) -> Void = { _ in }
        let sharing = LinuxWaylandScreenSharing(bus: HostScreenCastBus { answer = $0 }) { _ in PlatformBlockObservation {} }
        XCTAssertEqual(sharing.sources(), [])
        for (mask, title, kind) in [(3, "Screen or window", PlatformShareSource.Kind.screen), (1, "Screen", .screen), (2, "Screen or window", .screen)] as [(UInt32?, String, PlatformShareSource.Kind)] {
            answer(mask)
            XCTAssertEqual(sharing.sources(), [PlatformShareSource(id: LinuxWaylandScreenSharing.sourceID, kind: kind, title: title, pixelWidth: 0, pixelHeight: 0)])
        }
        for mask in [UInt32?.none, 0, 4] {
            answer(mask)
            XCTAssertEqual(sharing.sources(), [])
        }
    }

    func testASessionWithoutThePortalStillAnswersUnknown() {
        let bus = HostScreenCastBus { $0(nil) }, answered = expectation(description: "answered")
        bus.availableSourceTypes { types in
            XCTAssertNil(types)
            answered.fulfill()
        }
        wait(for: [answered], timeout: 10)
    }

    func testOnlyAWaylandSessionOffersThePortalSource() {
        let wayland = platform(["XDG_SESSION_TYPE": "wayland", "WAYLAND_DISPLAY": "wayland-0"])
        XCTAssertTrue(wayland.screenSharing is LinuxWaylandScreenSharing)
        XCTAssertTrue(wayland.screenSharing === wayland.screenSharing)
        for environment in [["XDG_SESSION_TYPE": "x11", "DISPLAY": ":0"], [:]] {
            XCTAssertNil(platform(environment).screenSharing)
        }
    }

    private func platform(_ environment: [String: String]) -> LinuxPlatform {
        LinuxPlatform(portal: nil, notifications: nil, monitors: nil, idle: idle(), environment: environment)
    }

    private func idle() -> LinuxIdleTime {
        LinuxIdleTime(isWaylandSession: false, mutter: { 0 }, screenSaver: { 0 })
    }
}

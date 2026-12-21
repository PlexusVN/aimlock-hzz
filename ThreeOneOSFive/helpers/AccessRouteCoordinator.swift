//
//  AccessRouteCoordinator.swift
//  ThreeOneOSFive / Astra
//
//  Bộ điều phối tuyến: dò khả năng ký MỘT LẦN rồi cache lại, để tầng UI không
//  phải gọi SecTask/containermanagerd trên luồng giao diện.
//
//  Vì sao phải tách khỏi AccessRouteMatrix: ma trận là hàm thuần (OS + build +
//  khả năng ký → kế hoạch). Việc dò khả năng ký là I/O, có thể chậm, và trên
//  iOS 27 tuyệt đối không được chạy trên main thread (xem WorseQueryHelper).
//
//  File này chỉ phụ thuộc Foundation nên self-check chạy được trên Linux.
//

import Foundation

/// Nguồn dò khả năng ký của thiết bị. Tiêm được để self-check thay bằng giá trị giả.
struct AccessRouteProbes {
    var version: () -> (major: Int, minor: Int, patch: Int)
    var build: () -> String
    var appGroupIdentifier: () -> String?
    var hasFileProviderCarrier: () -> Bool

    /// Chưa cấu hình: giả định bản ký đầy đủ (App Group + carrier) để tầng UI
    /// hiển thị đúng "tuyến danh nghĩa" thay vì báo thiếu.
    static let unconfigured = AccessRouteProbes(
        version: {
            let v = ProcessInfo.processInfo.operatingSystemVersion
            return (v.majorVersion, v.minorVersion, v.patchVersion)
        },
        build: { "Unknown" },
        appGroupIdentifier: { nil },
        hasFileProviderCarrier: { true }
    )
}

enum AccessRouteCoordinator {

    private static let lock = NSLock()
    private static var probes: AccessRouteProbes?
    private static var cached: AccessPlan?

    // MARK: Cấu hình

    /// Cài nguồn dò thật (gọi một lần lúc khởi động, trước khi đọc tuyến).
    static func configure(_ probes: AccessRouteProbes) {
        lock.lock()
        self.probes = probes
        cached = nil
        lock.unlock()
    }

    /// Xoá cache — dùng khi đổi Access Route trong Settings hoặc sau khi chọn
    /// carrier mới, để lần đọc sau dò lại.
    static func invalidate() {
        lock.lock()
        cached = nil
        lock.unlock()
    }

    // MARK: Đọc

    /// Kế hoạch đã cache, hoặc kế hoạch danh nghĩa nếu chưa dò.
    ///
    /// An toàn khi gọi trên main thread: không chạm SecTask/containermanagerd.
    static var plan: AccessPlan {
        lock.lock()
        let value = cached
        let source = probes
        lock.unlock()
        if let value { return value }
        return nominalPlan(from: source)
    }

    /// Dò (nếu chưa có) rồi trả kế hoạch. Có thể chậm lần đầu — gọi off-main.
    @discardableResult
    static func resolveIfNeeded() -> AccessPlan {
        lock.lock()
        if let value = cached {
            lock.unlock()
            return value
        }
        let source = probes ?? .unconfigured
        lock.unlock()

        let value = resolve(source)

        lock.lock()
        // Một luồng khác có thể đã dò xong trong lúc ta dò; giữ kết quả đầu.
        if cached == nil { cached = value }
        let settled = cached ?? value
        lock.unlock()
        return settled
    }

    /// Dò không cache — dùng trong self-check.
    static func resolve(_ source: AccessRouteProbes) -> AccessPlan {
        let version = source.version()
        let carrier = source.hasFileProviderCarrier()
        return AccessRouteMatrix.plan(
            major: version.major,
            minor: version.minor,
            patch: version.patch,
            build: source.build(),
            appGroupAvailable: source.appGroupIdentifier() != nil,
            carrierAvailable: carrier
        ).applying(.current, major: version.major, carrierAvailable: carrier)
    }

    // MARK: Truy vấn tiện dụng

    static var usesKernel: Bool { plan.chain.contains(.kernel3105) }
    static var usesWorseQuery: Bool { plan.chain.contains(.worseQuery) || plan.chain.contains(.badQuery) }
    static var usesHotdog: Bool { plan.chain.contains(.hotdog) }
    static var usesAirLift: Bool { plan.chain.contains(.airLift) }

    /// Nhãn ngắn cho Log/Cài đặt, ví dụ "hotd0g → AirLift".
    static var routeLabel: String {
        plan.chain.map(\.displayName).joined(separator: " → ")
    }

    private static func nominalPlan(from source: AccessRouteProbes?) -> AccessPlan {
        let version = (source ?? .unconfigured).version()
        let build = (source ?? .unconfigured).build()
        return AccessRouteMatrix.plan(major: version.major, minor: version.minor,
                                      patch: version.patch, build: build,
                                      appGroupAvailable: true, carrierAvailable: true)
            .applying(.current, major: version.major, carrierAvailable: true)
    }
}

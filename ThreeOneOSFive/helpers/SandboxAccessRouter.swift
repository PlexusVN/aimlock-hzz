//
//  SandboxAccessRouter.swift
//  ThreeOneOSFive / Astra
//
//  Một cửa duy nhất cho mọi thao tác tệp ngoài sandbox.
//
//  Trước đây mỗi nơi tự quyết định: có chỗ gọi thẳng `open()`, có chỗ dùng
//  WorseQueryHelper, có chỗ chặn hẳn khi thiếu App Group. File này gom lại:
//  lấy kế hoạch từ AccessRouteCoordinator rồi THỬ LẦN LƯỢT theo chuỗi
//  (primary → fallbacks). Nhờ vậy iOS 15–16, iOS 18.7.2+ và iOS 26.7.3+ có
//  đường đi thay vì báo "không hỗ trợ".
//
//  Nguyên tắc: thiếu một tuyến KHÔNG phải lỗi chặn — chỉ khi cả chuỗi đều từ
//  chối mới báo lỗi, và lỗi đó nêu rõ đã thử những tuyến nào.
//

import Foundation

enum SandboxAccessError: LocalizedError {
    /// OS/build nằm ngoài ma trận (chưa xác minh).
    case unsupportedOS(String)
    /// Đã thử hết chuỗi mà không tuyến nào cấp được quyền.
    case noRouteAvailable([String])
    /// Một tuyến cụ thể từ chối đường dẫn này.
    case routeRefused(AccessRoute, String)

    var errorDescription: String? {
        switch self {
        case .unsupportedOS(let detail):
            return "Phiên bản này chưa nằm trong ma trận truy cập tệp: \(detail)"
        case .noRouteAvailable(let tried):
            return "Không tuyến nào cấp được quyền truy cập. Đã thử: \(tried.joined(separator: ", "))."
        case .routeRefused(let route, let detail):
            return "\(route.displayName) từ chối đường dẫn này: \(detail)"
        }
    }
}

/// Quyền truy cập đã cấp cho một đường dẫn.
struct SandboxGrant {
    let route: AccessRoute
    /// Handle sandbox-extension; `-1` nghĩa là quyền đã có sẵn (không cần token).
    let handle: Int64

    var needsRelease: Bool { handle >= 0 }
}

enum SandboxAccessRouter {

    /// Cấp quyền cho `path`, thử lần lượt theo chuỗi tuyến.
    static func grant(_ path: String) throws -> SandboxGrant {
        let plan = AccessRouteCoordinator.plan
        guard plan.isSupported else {
            throw SandboxAccessError.unsupportedOS(plan.reason)
        }

        var tried: [String] = []
        for route in plan.chain {
            switch route {
            case .kernel3105, .mobileHouseArrest:
                if hasReadWriteAccess(to: path) {
                    return SandboxGrant(route: route, handle: -1)
                }
                tried.append("\(route.displayName): chưa có quyền ghi")

            case .badQuery, .worseQuery:
                do {
                    let handle = try WorseQueryHelper.acquireAccess(for: path)
                    return SandboxGrant(route: route, handle: handle)
                } catch {
                    tried.append("\(route.displayName): \(error.localizedDescription)")
                }

            case .hotdog:
                guard HotdogAccess.supports(path) else {
                    tried.append("\(route.displayName): ngoài gốc hỗ trợ")
                    continue
                }
                let token = HotdogAccess.token(for: path)
                if token >= 0 {
                    return SandboxGrant(route: route, handle: token)
                }
                tried.append("\(route.displayName): \(HotdogAccess.status) (mã \(token))")

            case .airLift:
                // AirLift chỉ mở tunnel; việc cấp quyền từng đường dẫn vẫn do
                // tầng gọi thực hiện. Không tính là đã cấp.
                tried.append("\(route.displayName): chỉ mở tunnel")

            case .none:
                break
            }
        }
        throw SandboxAccessError.noRouteAvailable(tried.isEmpty ? plan.chain.map(\.displayName) : tried)
    }

    /// Giải phóng quyền. An toàn khi gọi nhiều lần.
    static func release(_ grant: SandboxGrant) {
        guard grant.needsRelease else { return }
        WorseQueryHelper.releaseAccess(handle: grant.handle)
    }

    /// Chạy `body` trong phạm vi đã được cấp quyền, luôn giải phóng sau khi xong.
    static func withAccess<T>(to path: String, _ body: () throws -> T) throws -> T {
        let grant = try grant(path)
        defer { release(grant) }
        return try body()
    }

    // MARK: Thao tác thường dùng

    static func listDirectory(_ path: String) throws -> [String] {
        // hotd0g liệt kê trực tiếp được sau khi cấp quyền; với worse_query thì
        // API tệp thường đã đủ. Thử hotd0g trước để không phải quét inode.
        if AccessRouteCoordinator.usesHotdog, HotdogAccess.supports(path),
           let children = HotdogAccess.listDirectory(path) {
            return children
        }
        return try withAccess(to: path) {
            try FileManager.default.contentsOfDirectory(atPath: path)
        }
    }

    static func read(_ path: String) throws -> Data {
        try withAccess(to: path) {
            try Data(contentsOf: URL(fileURLWithPath: path))
        }
    }

    static func write(_ data: Data, to path: String) throws {
        try withAccess(to: path) {
            try data.write(to: URL(fileURLWithPath: path))
        }
    }

    /// Dòng trạng thái cho Cài đặt → Chẩn đoán.
    static var diagnostics: String {
        let plan = AccessRouteCoordinator.plan
        return "Tuyến: \(AccessRouteCoordinator.routeLabel)\nLý do: \(plan.reason)"
    }
}

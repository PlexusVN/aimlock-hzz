//
//  AccessRouteRuntime.swift
//  ThreeOneOSFive / Astra
//
//  Cài đặt nguồn dò THẬT cho AccessRouteCoordinator.
//
//  Tách riêng khỏi AccessRouteCoordinator để coordinator vẫn thuần Foundation
//  (self-check chạy được trên Linux). File này chỉ tồn tại trong app, nơi có
//  AppInfo / WorseQueryHelper / HotdogAccess.
//

import Foundation

extension AccessRouteProbes {
    /// Nguồn dò thật của thiết bị. Gọi off-main: `WorseQueryHelper` và
    /// `HotdogAccess` đều có thể chạm containermanagerd / siriactionsd.
    static func live() -> AccessRouteProbes {
        AccessRouteProbes(
            version: { AppInfo.versionTuple },
            build: { AppInfo.osBuild },
            appGroupIdentifier: { WorseQueryHelper.resolveActiveAppGroup() },
            hasFileProviderCarrier: { HotdogAccess.hasCarrier }
        )
    }
}

enum AccessRouteRuntime {
    /// Cài nguồn dò. Gọi một lần trong `ThreeOneOSFiveApp.init()`.
    static func install() {
        AccessRouteCoordinator.configure(.live())
    }

    /// Dò lại rồi cache — dùng sau khi đổi Access Route hoặc chọn carrier mới.
    @discardableResult
    static func refresh() -> AccessPlan {
        AccessRouteCoordinator.invalidate()
        return AccessRouteCoordinator.resolveIfNeeded()
    }
}

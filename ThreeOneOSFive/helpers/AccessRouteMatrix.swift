//
//  AccessRouteMatrix.swift
//  ThreeOneOSFive / Astra
//
//  Ma trận định tuyến truy cập tệp.
//
//  Nguyên tắc: tuyến được chọn theo OS + build + khả năng ký (App Group,
//  FileProvider carrier), KHÔNG theo phỏng đoán lúc chạy và KHÔNG theo lựa
//  chọn cũ còn lưu trong Settings.
//
//  Khác bản 34 (Astra 2.2):
//    - Thêm tuyến `hotd0g` (siriactionsd bookmark forgery) và mở rộng phạm vi
//      xuống iOS 15.0 (trước đây trả `.unsupported`).
//    - Tuyến trở thành một CHUỖI (primary + fallback): iOS 15–16 ưu tiên MHA
//      rồi hotd0g; iOS 17–18.7.1 ưu tiên kernel 3105 rồi hotd0g; iOS 26–27.2
//      ưu tiên worse_query rồi hotd0g; iOS 18.7.2+ và 26.7.3+/27.3b2+ ưu
//      tiên hotd0g rồi AirLift giới hạn.
//    - Tách "engine" khỏi "năng lực": mỗi tuyến trả `AccessCapabilities` để
//      tầng UI biết vùng nào đọc/ghi được (SystemGroup, SystemData, Crash Logs,
//      App Icons, kernel R/W) thay vì đoán theo số hiệu iOS.
//    - Thiếu App Group ⇒ tự động rơi xuống hotd0g (dữ liệu app container)
//      thay vì báo lỗi chặn toàn bộ tính năng.
//
//  Nguồn đối chiếu:
//    - 3105-main/SupportPolicy.swift (nhánh MHA/kernel)
//    - worse_query/README.md (26.0 → 27.2, vá ở 27.3 beta 2 = 24C5049d)
//    - hotd0g/WQHotdog.h (mọi iOS ≥ 15, không cần App Group, không cần pairing)
//    - airlift port (18.7.2+ và 26.7.3+ khi hotd0g không dùng được)
//
//  Đây là tầng chính sách thuần (pure policy): không đọc I/O, không gọi hệ
//  thống, nên chạy được trong self-check trên Linux lẫn trên thiết bị.
//

import Foundation

// MARK: - Tuyến truy cập

/// Một nguyên hàm thoát sandbox (sandbox-escape primitive).
///
/// Thứ tự khai báo KHÔNG phải thứ tự ưu tiên; thứ tự ưu tiên do
/// `AccessRouteMatrix.plan(...)` trả về.
enum AccessRoute: String, CaseIterable, Sendable {
    /// MobileHouseArrest — đường MCM/container có sẵn của bản ký App Store,
    /// dùng cho iOS 15–16 và nhánh tương thích iOS 16 của Astra.
    case mobileHouseArrest = "mha"
    /// 3105 kernel exploit (kexploit_opa334 → sandbox_escape) trên iOS 17–18.7.1.
    case kernel3105 = "kernel3105"
    /// bad_query: liệt kê inode qua 3105, dùng khi cần SystemGroup/SystemData.
    case badQuery = "bad_query"
    /// worse_query: token sandbox-extension qua App Group (iOS 26.0–27.2.1,
    /// 27.3 beta 1).
    case worseQuery = "worse_query"
    /// hotd0g: giả mạo bookmark FileProvider để siriactionsd cấp token.
    /// Chạy mọi iOS ≥ 15, không cần App Group, không cần pairing.
    case hotdog = "hotd0g"
    /// AirLift: tunnel AirTraffic qua file pairing nhập từ máy tính.
    case airLift = "airlift"
    /// Không có tuyến nào được xác minh cho OS/build này.
    case none = "none"

    /// Nhãn hiển thị (tiếng Việt) cho Log và màn hình Cài đặt.
    var displayName: String {
        switch self {
        case .mobileHouseArrest: return "MHA (container có sẵn)"
        case .kernel3105: return "Kernel 3105"
        case .badQuery: return "bad_query"
        case .worseQuery: return "worse_query"
        case .hotdog: return "hotd0g"
        case .airLift: return "AirLift"
        case .none: return "Không hỗ trợ"
        }
    }
}

// MARK: - Năng lực

/// Vùng dữ liệu mà tuyến hiện tại THỰC SỰ chạm được.
///
/// `false` nghĩa là tầng UI phải ẩn/khoá mục đó, không phải "thử rồi báo lỗi".
struct AccessCapabilities: Equatable, Sendable {
    /// /private/var/mobile/Containers/Data/Application
    var applicationContainers = false
    /// .../Data/PluginKitPlugin (app extension)
    var extensionContainers = false
    /// .../Data/System (daemon nội bộ)
    var daemonContainers = false
    /// /private/var/mobile/Containers/Shared/AppGroup
    var appGroups = false
    /// /private/var/containers/Shared/SystemGroup
    var systemGroups = false
    /// /private/var/containers/Data/System (System Data)
    var systemData = false
    /// /private/var/mobile/Media
    var media = false
    /// /private/var/mobile/Library (một phần tuỳ OS)
    var library = false
    /// /private/var/mobile/Library/Logs/CrashReporter
    var crashLogs = false
    /// Đọc được bundle để lấy icon ứng dụng khác
    var appIcons = false
    /// Đọc/ghi kernel (vnode redirect) — chỉ nhánh kernel 3105
    var fullKernelReadWrite = false

    // Yêu cầu tiên quyết của tuyến. Tầng UI dùng để quyết định có mở màn
    // hình chuẩn bị / nhập pairing / chọn carrier hay không.
    /// worse_query cần một App Group ghi được làm chỗ đặt token cache.
    var requiresAppGroup = false
    /// AirLift cần file pairing nhập từ máy tính.
    var requiresPairing = false
    /// hotd0g trên iOS 18 và 27 cần một FileProvider carrier (iOS 15/16/17 không cần).
    var requiresFileProviderCarrier = false

    /// Không chạm được gì (tuyến `.none`).
    static let sandboxOnly = AccessCapabilities()

    /// MHA: container ứng dụng/extension/daemon + App Group + Media + Library.
    /// Không chạm SystemGroup, SystemData hay kernel.
    static let mobileHouseArrest = AccessCapabilities(
        applicationContainers: true,
        extensionContainers: true,
        daemonContainers: true,
        appGroups: true,
        media: true,
        library: true,
        appIcons: true
    )

    /// Kernel 3105: toàn bộ cây tệp + kernel R/W.
    static let kernel = AccessCapabilities(
        applicationContainers: true,
        extensionContainers: true,
        daemonContainers: true,
        appGroups: true,
        systemGroups: true,
        systemData: true,
        media: true,
        library: true,
        crashLogs: true,
        appIcons: true,
        fullKernelReadWrite: true
    )

    /// worse_query / bad_query khi có App Group: đầy đủ kể cả SystemGroup.
    /// Không có kernel R/W (iOS 26/27 không chạy kernel exploit).
    static let worseQueryWithAppGroup = AccessCapabilities(
        applicationContainers: true,
        extensionContainers: true,
        daemonContainers: true,
        appGroups: true,
        systemGroups: true,
        systemData: true,
        media: true,
        library: true,
        crashLogs: true,
        appIcons: false,
        requiresAppGroup: true
    )

    /// hotd0g: container ứng dụng + App Group + Media + phần Library mà
    /// siriactionsd cấp được. Không bao giờ chạm /private/var/containers
    /// (SystemGroup, SystemData).
    static func hotdogCapabilities(major: Int) -> AccessCapabilities {
        var value = AccessCapabilities(
            applicationContainers: true,
            extensionContainers: true,
            daemonContainers: true,
            appGroups: true,
            media: true,
            library: true,
            // iPadOS 27 mở được Library/Logs/CrashReporter, iOS 15–18 bị từ chối.
            crashLogs: major >= 27,
            appIcons: true
        )
        // iOS 18 và 27 cần một FileProvider carrier làm bàn đạp; 15/16/17 không.
        value.requiresFileProviderCarrier = (major == 18 || major >= 27)
        return value
    }

    /// AirLift giới hạn: chỉ app container và Media. Đọc/ghi ngoài phạm vi FFI
    /// vẫn phải báo "không hỗ trợ" chứ không im lặng thất bại.
    static let airLiftLimited = AccessCapabilities(
        applicationContainers: true,
        media: true,
        requiresPairing: true
    )
}

// MARK: - Kế hoạch

/// Kết quả phân giải: tuyến chính, các tuyến dự phòng theo thứ tự, và năng lực
/// của tuyến chính.
struct AccessPlan: Equatable, Sendable {
    let primary: AccessRoute
    let fallbacks: [AccessRoute]
    let capabilities: AccessCapabilities
    /// Giải thích ngắn gọn (tiếng Việt) — hiển thị trong Log/Diagnostics.
    let reason: String

    /// Toàn bộ chuỗi theo thứ tự thử: [primary, fallback...]
    var chain: [AccessRoute] { [primary] + fallbacks }

    var isSupported: Bool { primary != .none }

    /// Áp lựa chọn của người dùng lên kế hoạch.
    ///
    /// Lựa chọn chỉ ĐỔI THỨ TỰ hoặc LỌC BỚT tuyến, không bao giờ tạo ra tuyến
    /// ngoài ma trận; nếu lọc còn rỗng thì giữ nguyên kế hoạch gốc để không tự
    /// tay khoá quyền truy cập.
    func applying(_ preference: AccessRoutePreference, major: Int,
                  carrierAvailable: Bool) -> AccessPlan {
        guard preference != .auto, isSupported else { return self }
        let preferred: [AccessRoute]
        switch preference {
        case .auto:
            return self
        case .preferHotdog:
            guard chain.contains(.hotdog) else { return self }
            preferred = [.hotdog] + chain.filter { $0 != .hotdog }
        case .worseQueryOnly:
            preferred = chain.filter { $0 == .worseQuery || $0 == .badQuery }
        case .airLiftOnly:
            preferred = chain.filter { $0 == .airLift }
        }
        guard let primary = preferred.first else { return self }
        return AccessPlan(
            primary: primary,
            fallbacks: Array(preferred.dropFirst()),
            capabilities: AccessRouteMatrix.capabilities(for: primary, major: major,
                                                         carrierAvailable: carrierAvailable),
            reason: "\(reason) · người dùng chọn: \(preference.title)"
        )
    }

    static func unsupported(_ reason: String) -> AccessPlan {
        AccessPlan(primary: .none, fallbacks: [], capabilities: .sandboxOnly, reason: reason)
    }
}

// MARK: - Lựa chọn của người dùng

/// Lựa chọn tuyến trong Cài đặt (tương đương "Access Route" của WQ Files).
///
/// Mặc định `.auto`: chạy đúng thứ tự ma trận. Ba lựa chọn còn lại chỉ để xử
/// lý sự cố khi tuyến chính bị máy chặn (ví dụ worse_query bị daemon từ chối).
enum AccessRoutePreference: Int, CaseIterable, Sendable {
    case auto = 0
    case preferHotdog = 1
    case worseQueryOnly = 2
    case airLiftOnly = 3

    /// Khoá UserDefaults.
    static let storageKey = "aimlock.accessRoute"

    var title: String {
        switch self {
        case .auto: return "Tự động (theo ma trận)"
        case .preferHotdog: return "Ưu tiên hotd0g"
        case .worseQueryOnly: return "Chỉ worse_query"
        case .airLiftOnly: return "Chỉ AirLift"
        }
    }

    static var current: AccessRoutePreference {
        let raw = UserDefaults.standard.integer(forKey: storageKey)
        return AccessRoutePreference(rawValue: raw) ?? .auto
    }

    static func store(_ value: AccessRoutePreference) {
        UserDefaults.standard.set(value.rawValue, forKey: storageKey)
    }
}

// MARK: - Ma trận

enum AccessRouteMatrix {

    // MARK: Build đã vá worse_query

    /// Cổng build mà Apple đã vá worse_query: iOS 27.3 beta 2 (24C5049d).
    ///
    /// Quy ước build của Apple: `major` (iOS + 3) + một chữ cái cho mỗi nhánh
    /// minor + số build (beta 5xxx, bản phát hành dưới 1000).
    /// Port 1:1 từ `WQWorseQueryPatchedBuild` của worse_query để hai bên không
    /// lệch nhau khi Apple ra build mới.
    static func isWorseQueryPatched(build: String) -> Bool {
        let trimmed = build.trimmingCharacters(in: .whitespacesAndNewlines)
        let bytes = Array(trimmed.utf8)
        guard !bytes.isEmpty else { return false }
        var index = 0

        func readNumber(_ limit: Int) -> Int? {
            var value = 0
            var digits = 0
            while index < bytes.count, digits < limit, bytes[index] >= 48, bytes[index] <= 57 {
                value = value * 10 + Int(bytes[index] - 48)
                digits += 1
                index += 1
            }
            return digits > 0 ? value : nil
        }

        guard let major = readNumber(6) else { return false }
        guard index < bytes.count, bytes[index] >= 65, bytes[index] <= 90 else { return false }
        let train = bytes[index]
        index += 1
        guard let number = readNumber(6) else { return false }

        if major != 24 { return major > 24 }
        if train != 67 { return train > 67 } // "C"
        // Nhánh 24C: mọi build từ 24C5049 trở đi đã vá; beta trước đó thì chưa.
        return !(number >= 5000 && number < 5049)
    }

    // MARK: Phân giải

    /// Phân giải tuyến cho một OS/build cụ thể.
    ///
    /// - Parameters:
    ///   - appGroupAvailable: bản ký có App Group ghi được hay không (chỉ ảnh
    ///     hưởng nhánh worse_query). Truyền `true` khi chỉ cần chính sách danh
    ///     nghĩa; truyền kết quả dò thật khi chạy trên máy.
    ///   - carrierAvailable: đã có FileProvider carrier chưa (chỉ ảnh hưởng
    ///     nhánh hotd0g trên iOS 18/27). Truyền `true` khi chưa dò.
    static func plan(major: Int, minor: Int, patch: Int, build: String,
                     appGroupAvailable: Bool = true,
                     carrierAvailable: Bool = true) -> AccessPlan {

        // Giá trị âm / không đọc được ⇒ không được tự chọn engine khác.
        guard minor >= 0, patch >= 0 else {
            return .unsupported("Phiên bản không hợp lệ (\(major).\(minor).\(patch)); không tự chọn tuyến thay thế.")
        }

        // iOS 27.0.0 cần build để tách nhóm beta 24A53xx (3105) khỏi bản sau.
        if major == 27 && minor == 0 && patch == 0 {
            let value = build.trimmingCharacters(in: .whitespacesAndNewlines)
            if value.isEmpty || value.caseInsensitiveCompare("Unknown") == .orderedSame {
                return .unsupported("iOS 27.0.0 cần build (kern.osversion) để phân biệt nhóm beta 3105; không đoán.")
            }
        }

        switch major {
        case ..<15:
            return .unsupported("iOS \(major) thấp hơn 15.0 — ngoài phạm vi hỗ trợ.")

        case 15:
            return AccessPlan(
                primary: .mobileHouseArrest,
                fallbacks: [.hotdog],
                capabilities: hotdogAware(.mobileHouseArrest, major: major, carrierAvailable: carrierAvailable),
                reason: "iOS 15.0–15.7.x: MHA cho container, hotd0g dự phòng (không cần App Group)."
            )

        case 16:
            return AccessPlan(
                primary: .mobileHouseArrest,
                fallbacks: [.hotdog],
                capabilities: hotdogAware(.mobileHouseArrest, major: major, carrierAvailable: carrierAvailable),
                reason: "iOS 16.0–16.7.x: MHA / TrollStore (.tipa) + hotd0g (TrollStore giữ nguyên entitlement của IPA)."
            )

        case 17:
            // Kernel 3105 chỉ tới 17.7.x. 17.8+ không tồn tại, nhưng nếu người
            // dùng chạy build lạ thì không được tuyên bố kernel: rơi xuống hotd0g.
            guard minor <= 7 else {
                return AccessPlan(
                    primary: .hotdog,
                    fallbacks: [],
                    capabilities: hotdogAware(.hotdogCapabilities(major: major), major: major, carrierAvailable: carrierAvailable),
                    reason: "iOS 17.8+ nằm ngoài phạm vi kernel 3105 (17.7.x là bản cuối); dùng hotd0g."
                )
            }
            return AccessPlan(
                primary: .kernel3105,
                fallbacks: [.hotdog],
                capabilities: .kernel,
                reason: "iOS 17.0–17.7.x: kernel 3105 đầy đủ, hotd0g tuỳ chọn."
            )

        case 18:
            if minor < 7 || (minor == 7 && patch <= 1) {
                return AccessPlan(
                    primary: .kernel3105,
                    fallbacks: [.hotdog],
                    capabilities: .kernel,
                    reason: "iOS 18.0–18.7.1: kernel 3105 đầy đủ, hotd0g tuỳ chọn."
                )
            }
            // 18.7.2–18.7.10: hotd0g không cần pairing cho app container;
            // AirLift chỉ còn là dự phòng giới hạn.
            return AccessPlan(
                primary: .hotdog,
                fallbacks: [.airLift],
                capabilities: hotdogAware(.hotdogCapabilities(major: major), major: major, carrierAvailable: carrierAvailable),
                reason: "iOS 18.7.2–18.7.10: hotd0g (không cần pairing) hoặc AirLift giới hạn."
            )

        case 19...25:
            // Chưa từng có bản iOS nào trong khoảng này; không tuyên bố hỗ trợ.
            return .unsupported("iOS \(major) chưa có trong ma trận; cần bổ sung cột trước khi bật.")

        case 26:
            if minor < 7 || (minor == 7 && patch <= 2) {
                // 26.0–26.6.1: 3105 (MHA class 2) vẫn chạy; 26.6.2–26.7.2: worse_query.
                let earlier = (minor < 6) || (minor == 6 && patch <= 1)
                if earlier {
                    return AccessPlan(
                        primary: .kernel3105,
                        fallbacks: worseQueryFallbacks(appGroupAvailable: appGroupAvailable,
                                                       build: build, major: major),
                        capabilities: .kernel,
                        reason: "iOS 26.0–26.6.1: 3105 (MHA/MCM class 2, bad_query), không chạy kernel."
                    )
                }
                return worseQueryPlan(major: major, build: build,
                                      appGroupAvailable: appGroupAvailable,
                                      carrierAvailable: carrierAvailable)
            }
            // 26.7.3 trở đi: worse_query đã bị vá trên nhánh này.
            return AccessPlan(
                primary: .hotdog,
                fallbacks: [.airLift],
                capabilities: hotdogAware(.hotdogCapabilities(major: major), major: major, carrierAvailable: carrierAvailable),
                reason: "iOS 26.7.3+: hotd0g cho container ứng dụng, AirLift giới hạn."
            )

        case 27:
            if minor == 0 && patch == 0 {
                // Nhóm beta 24A53xx vẫn đi 3105.
                let legacyBeta = ["24A5355q", "24A5370h", "24A5380h", "24A5390f"]
                if legacyBeta.contains(build.trimmingCharacters(in: .whitespacesAndNewlines)) {
                    return AccessPlan(
                        primary: .kernel3105,
                        fallbacks: worseQueryFallbacks(appGroupAvailable: appGroupAvailable,
                                                       build: build, major: major),
                        capabilities: .kernel,
                        reason: "iOS 27.0 beta 1–4: 3105 theo allowlist upstream."
                    )
                }
            }
            if minor <= 2 {
                return worseQueryPlan(major: major, build: build,
                                      appGroupAvailable: appGroupAvailable,
                                      carrierAvailable: carrierAvailable)
            }
            if minor == 3 && patch == 0 && !isWorseQueryPatched(build: build) {
                // 27.3 beta 1 (24C5037i) vẫn còn worse_query; mọi build 27.3.0
                // khác đã bị vá nên rơi xuống nhánh hotd0g bên dưới.
                return worseQueryPlan(major: major, build: build,
                                      appGroupAvailable: appGroupAvailable,
                                      carrierAvailable: carrierAvailable)
            }
            return AccessPlan(
                primary: .hotdog,
                fallbacks: [],
                capabilities: hotdogAware(.hotdogCapabilities(major: major), major: major, carrierAvailable: carrierAvailable),
                reason: "iOS 27.3 beta 2 trở lên (RC): chỉ hotd0g cho container ứng dụng; SystemGroup chưa hỗ trợ."
            )

        default:
            return .unsupported("iOS \(major) chưa có trong ma trận; cần xác minh trên máy thật trước khi bật.")
        }
    }

    // MARK: Nhánh worse_query

    /// Nhánh worse_query: cần App Group và build chưa bị vá. Thiếu một trong hai
    /// thì rơi xuống hotd0g (dữ liệu app container) thay vì báo lỗi chặn.
    private static func worseQueryPlan(major: Int, build: String,
                                       appGroupAvailable: Bool,
                                       carrierAvailable: Bool) -> AccessPlan {
        if isWorseQueryPatched(build: build) {
            return AccessPlan(
                primary: .hotdog,
                fallbacks: [],
                capabilities: hotdogAware(.hotdogCapabilities(major: major), major: major, carrierAvailable: carrierAvailable),
                reason: "Build \(build) đã vá worse_query; chỉ còn hotd0g."
            )
        }
        guard appGroupAvailable else {
            return AccessPlan(
                primary: .hotdog,
                fallbacks: [],
                capabilities: hotdogAware(.hotdogCapabilities(major: major), major: major, carrierAvailable: carrierAvailable),
                reason: "Bản ký không có App Group nên worse_query không chạy được; tự động dùng hotd0g cho dữ liệu app container."
            )
        }
        return AccessPlan(
            primary: .badQuery,
            fallbacks: [.worseQuery, .hotdog],
            capabilities: .worseQueryWithAppGroup,
            reason: "Có App Group: bad_query / worse_query đầy đủ kể cả SystemGroup."
        )
    }

    /// Fallback dùng chung cho nhánh 3105: chỉ thêm worse_query khi còn dùng được.
    private static func worseQueryFallbacks(appGroupAvailable: Bool, build: String, major: Int) -> [AccessRoute] {
        guard appGroupAvailable, !isWorseQueryPatched(build: build), major >= 26 else {
            return [.hotdog]
        }
        return [.worseQuery, .hotdog]
    }

    /// hotd0g trên iOS 18/27 cần carrier; thiếu carrier thì năng lực vẫn khai
    /// báo đúng thứ chạm được, và cờ `requiresFileProviderCarrier` cho tầng UI
    /// biết phải mở màn hình chọn carrier trước.
    private static func hotdogAware(_ base: AccessCapabilities, major: Int,
                                    carrierAvailable: Bool) -> AccessCapabilities {
        var value = base
        if base == .mobileHouseArrest {
            // MHA không phải hotd0g: giữ nguyên năng lực MHA.
            return value
        }
        let needsCarrier = (major == 18 || major >= 27)
        value.requiresFileProviderCarrier = needsCarrier
        if needsCarrier && !carrierAvailable {
            // Chưa có carrier: vẫn giữ container ứng dụng (hotd0g tự dò carrier
            // từ On My iPhone), nhưng tầng UI phải mời người dùng chọn một thư mục.
            value.appIcons = false
        }
        return value
    }
}

// MARK: - Truy vấn tiện dụng

extension AccessRouteMatrix {

    /// Tuyến chính cho thiết bị hiện tại, dùng khi chưa dò App Group/carrier.
    ///
    /// Chỉ dùng cho hiển thị/nhãn. Quyết định thật phải đi qua
    /// `AccessRouteCoordinator` (dò một lần, cache lại).
    static func nominalPlan(version: (major: Int, minor: Int, patch: Int), build: String) -> AccessPlan {
        plan(major: version.major, minor: version.minor, patch: version.patch, build: build)
    }

    /// Năng lực của một tuyến cụ thể trên một OS cụ thể.
    static func capabilities(for route: AccessRoute, major: Int,
                             carrierAvailable: Bool) -> AccessCapabilities {
        switch route {
        case .mobileHouseArrest:
            return .mobileHouseArrest
        case .kernel3105:
            return .kernel
        case .badQuery, .worseQuery:
            return .worseQueryWithAppGroup
        case .hotdog:
            var value = AccessCapabilities.hotdogCapabilities(major: major)
            value.requiresFileProviderCarrier = (major == 18 || major >= 27)
            if value.requiresFileProviderCarrier && !carrierAvailable {
                // Chưa chọn carrier: vẫn dùng được app container, nhưng chưa đọc
                // được bundle ứng dụng khác để lấy icon.
                value.appIcons = false
            }
            return value
        case .airLift:
            return .airLiftLimited
        case .none:
            return .sandboxOnly
        }
    }

    /// Toàn bộ mốc biên cần kiểm thử. Giữ ở đây để self-check và tài liệu dùng
    /// chung một nguồn, tránh lệch bảng.
    static let boundaryVersions: [(Int, Int, Int, String)] = [
        (15, 0, 0, ""), (15, 7, 9, ""),
        (16, 0, 0, ""), (16, 7, 9, ""),
        (17, 0, 0, ""), (17, 7, 9, ""),
        (18, 0, 0, ""), (18, 7, 1, ""), (18, 7, 2, ""), (18, 7, 10, ""),
        (26, 0, 0, ""), (26, 6, 1, ""), (26, 6, 2, ""), (26, 7, 2, ""), (26, 7, 3, ""),
        (27, 0, 0, "24A5355q"), (27, 0, 0, "24A437"), (27, 0, 1, ""),
        (27, 1, 9, ""), (27, 2, 1, ""), (27, 3, 0, "24C5037i"),
        (27, 3, 0, "24C5049d"), (27, 3, 1, ""), (27, 4, 0, "")
    ]
}

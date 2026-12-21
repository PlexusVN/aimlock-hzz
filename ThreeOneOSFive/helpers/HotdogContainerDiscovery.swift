//
//  HotdogContainerDiscovery.swift
//  ThreeOneOSFive / Astra
//
//  Dò container ứng dụng bằng tuyến hotd0g.
//
//  Vì sao cần file này: các tuyến khác đều có sẵn đường dò container
//  (MHA-C2 cho bản ký App Store, pathleak/kernel cho 3105, IOS27ContainerSession
//  cho worse_query). Riêng hotd0g — tuyến duy nhất chạy được trên bản ký doanh
//  nghiệp KHÔNG có App Group — thì chưa có: `ContainerStore` chặn hết bằng
//  `guard currentAccessProvider == .legacy3105`. Hệ quả: bật bất kỳ tính năng
//  nào cũng ném `WorseQueryError.unsupportedOS` và UI hiện câu chung
//  "Không hoàn tất được thao tác…".
//
//  Cách dò: hotd0g cấp được quyền cho /private/var/mobile/Containers, nên sau
//  khi lấy token ta đọc được chính các thư mục container như thư mục thường.
//  Bundle ID nằm trong `.com.apple.mobile_container_manager.metadata.plist`
//  (`MCMMetadataIdentifier`) của từng container.
//
//  Nguyên tắc: chỉ dò khi tuyến hotd0g đang là tuyến chạy được; kết quả được
//  nhớ đệm nhưng luôn kiểm lại metadata trước khi tin — container có thể bị
//  xoá hoặc cài lại với UUID khác.
//

import Foundation

enum HotdogContainerDiscovery {

    /// Gốc container dữ liệu ứng dụng. hotd0g chạm được gốc này
    /// (`wq_hotdog_supports` trả YES cho /private/var/mobile/Containers).
    static let applicationRoot = "/private/var/mobile/Containers/Data/Application"

    private static let cachePrefix = "astra.hotdog.container."
    private static let metadataFileName = ".com.apple.mobile_container_manager.metadata.plist"

    // MARK: - Điểm vào

    /// Đường dẫn container của `bundleID`, hoặc nil khi tuyến này không dùng được
    /// hay không tìm thấy ứng dụng.
    ///
    /// Chạy I/O + XPC nên phải gọi ngoài main thread, giống mọi lần cấp quyền khác.
    static func containerPath(bundleID: String) -> String? {
        guard AccessRouteCoordinator.usesHotdog,
              HotdogAccess.supports(applicationRoot) else {
            return nil
        }

        let cacheKey = cachePrefix + bundleID

        // 1. Đệm cũ — chỉ dùng khi metadata vẫn đúng bundle ID.
        if let cached = UserDefaults.standard.string(forKey: cacheKey) {
            let cleanCached = ContainerDiscoveryMerger.canonicalPath(cached)
            if ContainerStore.isApplicationContainerPath(cleanCached),
               metadataIdentifier(ofContainerAt: cleanCached) == bundleID {
                log("hotd0g: container lấy từ đệm cho \(bundleID) -> \(cleanCached)")
                return cleanCached
            }
            UserDefaults.standard.removeObject(forKey: cacheKey)
        }

        // 2. Quyền cho gốc: một lần cấp là đọc được cả cây con.
        let rootToken = HotdogAccess.token(for: applicationRoot)
        defer {
            if rootToken >= 0 { WorseQueryHelper.releaseAccess(handle: rootToken) }
        }
        let fastPath = rootToken >= 0

        guard let children = try? SandboxAccessRouter.listDirectory(applicationRoot) else {
            log("hotd0g: không liệt kê được \(applicationRoot) — \(HotdogAccess.status)")
            return nil
        }

        for child in children {
            let directory = child.hasPrefix("/") ? child : applicationRoot + "/" + child
            let clean = ContainerDiscoveryMerger.canonicalPath(directory)
            guard ContainerStore.isApplicationContainerPath(clean) else { continue }
            guard let identifier = metadataIdentifier(ofContainerAt: clean, fastPath: fastPath),
                  identifier == bundleID else {
                continue
            }
            UserDefaults.standard.set(clean, forKey: cacheKey)
            log("hotd0g: dò được container cho \(bundleID) -> \(clean)")
            return clean
        }

        log("hotd0g: không có container nào khớp \(bundleID) trong \(children.count) mục")
        return nil
    }

    /// Xoá đệm của một ứng dụng (dùng khi cài lại / đổi bundle ID).
    static func invalidate(bundleID: String) {
        UserDefaults.standard.removeObject(forKey: cachePrefix + bundleID)
    }

    // MARK: - Đọc metadata

    /// `MCMMetadataIdentifier` của container, nil khi không đọc được.
    private static func metadataIdentifier(ofContainerAt directory: String,
                                          fastPath: Bool = false) -> String? {
        let metadataPath = directory + "/" + metadataFileName

        // fastPath: đã giữ token cho gốc, đọc thẳng trước cho đỡ một vòng XPC.
        if fastPath, let data = try? Data(contentsOf: URL(fileURLWithPath: metadataPath)),
           let identifier = decodeIdentifier(data) {
            return identifier
        }

        guard let data = try? SandboxAccessRouter.read(metadataPath) else {
            return nil
        }
        return decodeIdentifier(data)
    }

    private static func decodeIdentifier(_ data: Data) -> String? {
        guard let plist = try? PropertyListSerialization.propertyList(from: data, options: [], format: nil),
              let dictionary = plist as? [String: Any] else {
            return nil
        }
        return dictionary["MCMMetadataIdentifier"] as? String
    }
}

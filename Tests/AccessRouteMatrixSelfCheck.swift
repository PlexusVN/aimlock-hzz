import Foundation

// Self-check cho ma trận định tuyến truy cập tệp (AccessRouteMatrix).
//
// Chạy được trên Linux/macOS bằng swiftc — không cần thiết bị:
//   swiftc ThreeOneOSFive/helpers/AccessRouteMatrix.swift \
//          Tests/AccessRouteMatrixSelfCheck.swift -o /tmp/access-route-matrix-check
//   /tmp/access-route-matrix-check
//
// Phạm vi: chỉ chính sách (OS + build + khả năng ký). Việc tuyến thật sự cấp
// được token trên máy vẫn là UNTESTED ở đây.

@main struct AccessRouteMatrixSelfCheck {
    static func main() {
        typealias M = AccessRouteMatrix
        var checks = 0

        func expect(_ major: Int, _ minor: Int, _ patch: Int, _ build: String,
                    primary: AccessRoute, fallbacks: [AccessRoute],
                    appGroup: Bool = true, carrier: Bool = true,
                    _ label: String) {
            let plan = M.plan(major: major, minor: minor, patch: patch, build: build,
                              appGroupAvailable: appGroup, carrierAvailable: carrier)
            precondition(plan.primary == primary,
                         "\(label): \(major).\(minor).\(patch) \(build) → \(plan.primary.rawValue), cần \(primary.rawValue)")
            precondition(plan.fallbacks == fallbacks,
                         "\(label): \(major).\(minor).\(patch) \(build) fallback \(plan.fallbacks.map(\.rawValue)), cần \(fallbacks.map(\.rawValue))")
            precondition(plan.chain.first == plan.primary)
            precondition(Set(plan.chain).count == plan.chain.count, "\(label): chuỗi trùng tuyến")
            precondition(plan.isSupported == (primary != .none))
            checks += 4
        }

        // ── iOS 15–16: MHA / TrollStore + hotd0g ────────────────────────────
        expect(15, 0, 0, "", primary: .mobileHouseArrest, fallbacks: [.hotdog], "iOS 15.0")
        expect(15, 7, 9, "", primary: .mobileHouseArrest, fallbacks: [.hotdog], "iOS 15.7.x")
        expect(16, 0, 0, "", primary: .mobileHouseArrest, fallbacks: [.hotdog], "iOS 16.0")
        expect(16, 7, 9, "", primary: .mobileHouseArrest, fallbacks: [.hotdog], "iOS 16.7.x")

        // ── iOS 17.0–18.7.1: kernel đầy đủ + hotd0g tuỳ chọn ───────────────
        for version in [(17, 0, 0), (17, 7, 12), (18, 0, 0), (18, 7, 1)] {
            expect(version.0, version.1, version.2, "", primary: .kernel3105,
                   fallbacks: [.hotdog], "kernel route")
        }
        // 17.7.x là bản cuối của nhánh 17; 17.8+ không được tuyên bố kernel,
        // phải khớp `ExploitSupportPolicy.supportsKernelExploit(minor <= 7)`.
        expect(17, 8, 0, "", primary: .hotdog, fallbacks: [], "iOS 17.8 ngoài phạm vi 3105")

        // ── iOS 18.7.2–18.7.10: hotd0g (không pairing) + AirLift giới hạn ──
        for patch in [2, 8, 10] {
            expect(18, 7, patch, "", primary: .hotdog, fallbacks: [.airLift], "iOS 18.7.x hotd0g")
        }

        // ── iOS 26: 3105 → worse_query → hotd0g ────────────────────────────
        expect(26, 0, 0, "", primary: .kernel3105,
               fallbacks: [.worseQuery, .hotdog], "iOS 26.0 3105")
        expect(26, 6, 1, "", primary: .kernel3105,
               fallbacks: [.worseQuery, .hotdog], "iOS 26.6.1 3105")
        for version in [(26, 6, 2), (26, 7, 0), (26, 7, 2)] {
            expect(version.0, version.1, version.2, "", primary: .badQuery,
                   fallbacks: [.worseQuery, .hotdog], "iOS 26.6.2–26.7.2 worse_query")
        }
        expect(26, 7, 3, "", primary: .hotdog, fallbacks: [.airLift], "iOS 26.7.3+ hotd0g")
        expect(26, 8, 0, "", primary: .hotdog, fallbacks: [.airLift], "iOS 26.8 hotd0g")

        // ── iOS 27 ─────────────────────────────────────────────────────────
        for build in ["24A5355q", "24A5370h", "24A5380h", "24A5390f"] {
            expect(27, 0, 0, build, primary: .kernel3105,
                   fallbacks: [.worseQuery, .hotdog], "27.0 beta 3105 \(build)")
        }
        for build in ["", "Unknown", "unknown", "  "] {
            expect(27, 0, 0, build, primary: .none, fallbacks: [], "27.0.0 thiếu build → không đoán")
        }
        expect(27, 0, 0, "24A437", primary: .badQuery,
               fallbacks: [.worseQuery, .hotdog], "27.0 final worse_query")
        expect(27, 0, 1, "24A5355q", primary: .badQuery,
               fallbacks: [.worseQuery, .hotdog], "27.0.1 worse_query")
        expect(27, 1, 9, "", primary: .badQuery,
               fallbacks: [.worseQuery, .hotdog], "27.1 worse_query")
        expect(27, 2, 1, "", primary: .badQuery,
               fallbacks: [.worseQuery, .hotdog], "27.2.1 worse_query")
        expect(27, 3, 0, "24C5037i", primary: .badQuery,
               fallbacks: [.worseQuery, .hotdog], "27.3 beta 1 vẫn worse_query")
        expect(27, 3, 0, "24C5049d", primary: .hotdog, fallbacks: [], "27.3 beta 2 đã vá")
        expect(27, 3, 1, "", primary: .hotdog, fallbacks: [], "27.3.1 RC hotd0g")
        expect(27, 4, 0, "", primary: .hotdog, fallbacks: [], "27.4 hotd0g")

        // ── Ngoài ma trận ─────────────────────────────────────────────────
        expect(14, 9, 0, "", primary: .none, fallbacks: [], "iOS 14 ngoài phạm vi")
        for major in 19...25 {
            expect(major, 0, 0, "", primary: .none, fallbacks: [], "iOS \(major) chưa xác minh")
        }
        expect(28, 0, 0, "", primary: .none, fallbacks: [], "iOS 28 chưa xác minh")
        expect(26, -1, 0, "", primary: .none, fallbacks: [], "minor âm")
        expect(18, 7, -1, "", primary: .none, fallbacks: [], "patch âm")

        // ── Không App Group ⇒ tự động rơi xuống hotd0g ──────────────────────
        expect(26, 7, 2, "", primary: .hotdog, fallbacks: [], appGroup: false,
               "26.7.2 không App Group → hotd0g")
        expect(27, 2, 1, "", primary: .hotdog, fallbacks: [], appGroup: false,
               "27.2.1 không App Group → hotd0g")
        // Có App Group nhưng build đã vá vẫn phải là hotd0g.
        expect(27, 3, 0, "24C5049d", primary: .hotdog, fallbacks: [], appGroup: true,
               "đã vá thì App Group không cứu được")

        // ── Năng lực ──────────────────────────────────────────────────────
        let kernelPlan = M.plan(major: 18, minor: 7, patch: 1, build: "")
        precondition(kernelPlan.capabilities.fullKernelReadWrite)
        precondition(kernelPlan.capabilities.systemGroups)
        precondition(kernelPlan.capabilities.systemData)
        precondition(kernelPlan.capabilities.crashLogs)
        precondition(!kernelPlan.capabilities.requiresAppGroup)
        checks += 5

        let worsePlan = M.plan(major: 27, minor: 2, patch: 1, build: "")
        precondition(worsePlan.capabilities.systemGroups, "worse_query phải chạm được SystemGroup")
        precondition(worsePlan.capabilities.systemData)
        precondition(worsePlan.capabilities.requiresAppGroup)
        precondition(!worsePlan.capabilities.fullKernelReadWrite)
        checks += 4

        let hotdog18 = M.plan(major: 18, minor: 7, patch: 8, build: "")
        precondition(!hotdog18.capabilities.systemGroups, "hotd0g không bao giờ chạm SystemGroup")
        precondition(!hotdog18.capabilities.systemData, "hotd0g không bao giờ chạm /private/var/containers")
        precondition(hotdog18.capabilities.applicationContainers)
        precondition(hotdog18.capabilities.requiresFileProviderCarrier, "iOS 18 cần carrier")
        precondition(!hotdog18.capabilities.requiresAppGroup, "hotd0g không cần App Group")
        checks += 5

        let hotdog15 = M.plan(major: 15, minor: 7, patch: 9, build: "")
        precondition(!hotdog15.capabilities.requiresFileProviderCarrier, "iOS 15 không cần carrier")
        precondition(!hotdog15.capabilities.crashLogs, "iOS 15 chặn CrashReporter")
        checks += 2

        let hotdog27 = M.plan(major: 27, minor: 3, patch: 1, build: "")
        precondition(hotdog27.capabilities.requiresFileProviderCarrier, "iOS 27 cần carrier")
        precondition(hotdog27.capabilities.crashLogs, "iPadOS 27 mở được CrashReporter")
        checks += 2

        let airLift = M.plan(major: 18, minor: 7, patch: 8, build: "")
        precondition(airLift.fallbacks.contains(.airLift))
        precondition(AccessCapabilities.airLiftLimited.requiresPairing, "AirLift cần pairing")
        precondition(!AccessCapabilities.airLiftLimited.systemGroups)
        checks += 3

        // hotd0g không bao giờ khai báo SystemGroup/SystemData ở mọi mốc biên.
        for (major, minor, patch, build) in M.boundaryVersions {
            let plan = M.plan(major: major, minor: minor, patch: patch, build: build)
            if plan.primary == .hotdog {
                precondition(!plan.capabilities.systemGroups, "\(major).\(minor).\(patch): hotd0g khai báo SystemGroup")
                precondition(!plan.capabilities.systemData, "\(major).\(minor).\(patch): hotd0g khai báo SystemData")
                precondition(!plan.capabilities.fullKernelReadWrite)
            }
            if plan.primary == .airLift {
                precondition(plan.capabilities.requiresPairing)
            }
            checks += 3
        }

        // ── Cổng vá worse_query (port 1:1 từ worse_query) ──────────────────
        let buildTable: [(String, Bool)] = [
            ("24C5037i", false), ("24C5048a", false), ("24C5049d", true),
            ("24C5050z", true), ("24D0000a", true), ("25A0000a", true),
            ("23C5000a", false), ("", false), ("Unknown", false), ("24C", false)
        ]
        for (build, patched) in buildTable {
            precondition(M.isWorseQueryPatched(build: build) == patched,
                         "cổng vá sai cho build \(build.debugDescription)")
            checks += 1
        }

        // ── Biên: mọi mốc trong boundaryVersions phải phân giải được ───────
        for (major, minor, patch, build) in M.boundaryVersions {
            _ = M.plan(major: major, minor: minor, patch: patch, build: build)
            checks += 1
        }

        // ── Lựa chọn tuyến của người dùng ───────────────────────────────────
        // .auto phải giữ nguyên kế hoạch.
        let autoBase = M.plan(major: 26, minor: 7, patch: 2, build: "")
        precondition(autoBase.applying(.auto, major: 26, carrierAvailable: true) == autoBase)
        checks += 1

        // Ưu tiên hotd0g: đẩy hotd0g lên đầu, giữ phần còn lại làm dự phòng.
        let preferHotdog = autoBase.applying(.preferHotdog, major: 26, carrierAvailable: true)
        precondition(preferHotdog.primary == .hotdog)
        precondition(preferHotdog.fallbacks == [.badQuery, .worseQuery])
        checks += 2

        // "Chỉ worse_query" trên iOS 18.7.2 (chuỗi không có worse_query) phải
        // giữ nguyên kế hoạch gốc, không được khoá quyền truy cập.
        let ios18 = M.plan(major: 18, minor: 7, patch: 8, build: "")
        let worseOnly = ios18.applying(.worseQueryOnly, major: 18, carrierAvailable: true)
        precondition(worseOnly == ios18, "lọc rỗng phải giữ kế hoạch gốc")
        checks += 1

        // "Chỉ AirLift" lọc đúng tuyến khi có trong chuỗi.
        let airOnly = ios18.applying(.airLiftOnly, major: 18, carrierAvailable: true)
        precondition(airOnly.primary == .airLift)
        precondition(airOnly.capabilities.requiresPairing)
        precondition(!airOnly.capabilities.systemGroups)
        checks += 3

        // Ưu tiên hotd0g trên iOS 16 (MHA + hotd0g).
        let ios16 = M.plan(major: 16, minor: 7, patch: 9, build: "")
        let ios16Hotdog = ios16.applying(.preferHotdog, major: 16, carrierAvailable: true)
        precondition(ios16Hotdog.primary == .hotdog)
        precondition(ios16Hotdog.fallbacks == [.mobileHouseArrest])
        checks += 2

        // Tuyến không hỗ trợ thì mọi lựa chọn đều là no-op.
        let nonePlan = M.plan(major: 19, minor: 0, patch: 0, build: "")
        for preference in [AccessRoutePreference.auto, .preferHotdog, .worseQueryOnly, .airLiftOnly] {
            precondition(nonePlan.applying(preference, major: 19, carrierAvailable: true) == nonePlan)
            checks += 1
        }

        print("[PASS] Access route matrix: \(checks) assertions")
        print("[INFO] Tuyến thật trên máy (token hotd0g / worse_query / kernel) vẫn là UNTESTED — cần chạy trên iPhone thật.")
    }
}

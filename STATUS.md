## CI bước catalog decoding đỏ ở PatchTransaction: stub ContainerStore thiếu member (20/12/2026)
- Log: `error: type 'ContainerStore' has no member 'currentRouteSupportsContainerAccess'`
  tại `PatchTransaction.swift:2279` và `:2455` → lỗi compile fixture, không phải UI/Liquid Glass.
- Nguyên nhân: bước CI "Verify actual catalog decoding…" biên dịch **source production thật**
  cạnh `Tests/CatalogApplicationSelfCheck.swift`; self-check khai `enum ContainerStore` rút gọn,
  thiếu member mà PatchTransaction dùng từ 2.4.1 (cổng tuyến cho bản ký không có App Group).
- Sửa: stub thêm `currentRouteSupportsContainerAccess` (`.legacy3105` → true,
  `.worseQuery` → false); guard `Tests/test_fixture_contract_symbols.py` giờ đọc `build.yml`,
  kiểm mọi bước `swiftc` biên dịch file trong repo, đòi mọi `Type.member` production dùng phải
  có trong fixture của chính bước đó; thêm canh `switch` phủ hết `AccessProvider` case của stub.
- Đã chạy: swiftc -parse OK, swiftc -typecheck phần stub OK (thay CryptoKit bằng khai báo cục bộ),
  143 test Python OK (29 skip vì cần macOS), check_production OK; thử ngược cả 2 canh đều đỏ đúng chỗ.
- UNTESTED: chưa có Xcode/iOS SDK → chưa chạy trọn bước CI (cần CryptoKit), chưa build IPA,
  chưa chạy trên máy thật; tuyến thật hotd0g/worse_query/kernel vẫn UNTESTED.

## CI macOS SIGTRAP ở test_airlift_isolation (20/12/2026) — fixture tự tạo race bằng sleep
- Log: binary `airlift-isolation` biên dịch xong rồi chết lúc chạy, không có dòng `error:`
  → **chết lúc chạy**, không phải lỗi compile, không phải UI/Liquid Glass.
- Nguyên nhân: fixture dùng `Task.sleep` 5/30ms làm hàng rào thứ tự. Trên máy rảnh task luôn
  kịp; trên macOS/CI tải cao task chưa vào thì `invalidate()`/`cancelPendingChecks()` đã đất
  trước → production khởi đầu ở generation mới và báo healthy **hợp lệ** → `precondition` trap.
- Sửa (chỉ fixture, 0 dòng code app):
  1. `ProbeGate` + `holdProbe` cho ca "health báo cũ" (HealthHarness) và "pairing về muộn"
     (AirTrafficProtocolClient): probe dừng, check đổi trạng thái rồi `open()`.
  2. Ca queue bị treo / caller bị cancel: task `hit()` một `NativeBoundary` khi vào closure,
     test chờ `count != 0` → mutation chắc chắn sau khi đã xếp vào queue, rồi mới `resume()`.
  3. Ca probe tunnel: chờ `pendingProbe != nil` thay cho 5ms.
- Đã chạy Linux: `unittest discover` **140 OK (11 skip)**; `test_airlift_isolation` 100/100 lượt
  OK; 20/20 lượt OK khi 6 tiến trình chiếm CPU; `check_production.py` OK.
  Thêm `Tests/test_airlift_isolation_ordering.py` canh tĩnh chống quay lại sleep-as-barrier.
- **UNTESTED**: chưa chạy trên macOS runner (kết luận hết trap phải do CI macOS xác nhận);
  chưa build IPA, chưa chạy trên iPhone thật.


## CI macOS SIGTRAP ở self-check container resolver (20/12/2026) — kỳ vọng cũ sau khi mở cổng hotd0g
- Log: `test_actual_production_container_resolver_and_grant_routing` chết `Signals.SIGTRAP` (macOS) /
  `SIGILL` (Linux), không có dòng `error:` biên dịch — tức **chết lúc chạy**.
- Tái hiện thật: cài Swift 6.0.3 (ubuntu24.04) vào `/tmp`, chạy đúng lượt `swiftc` của CI →
  `Fatal error: Error raised at top level: PatchPackageError.targetAppUnavailable("com.example.game")`.
- Nguyên nhân: từ 2.4.1/2.4.3, bản ký không App Group rơi xuống hotd0g **và được** vào tầng
  container (`currentRouteSupportsContainerAccess` nhận `.legacy3105` + `.hotd0g`). Self-check vẫn
  khai 6 phiên bản hotd0g-only (18.7.2, 18.11.0, 26.7.3, 26.8.0, 17.8.0, 27.4.0) là "phải ném
  `unsupportedOS`", nên lỗi `targetAppUnavailable` không được bắt → thoát khỏi `main() throws` → trap.
  Lỗi **không** ở UI/Liquid Glass, **không** ở code app, **không** ở ma trận tuyến.
- Sửa (2 file, 0 dòng code app):
  1. `Tests/EngineDispatchSelfCheck.swift`: vòng hotd0g (dò ra path → trả đúng path, chỉ event hotd0g,
     grant `-1`, không rót `bad_query`; dò không ra → `targetAppUnavailable` đúng bundle ID);
     chỉ 25.0.0 mới `unsupportedOS`. `Calls.reset()` xoá path dò.
  2. `Tests/test_strict_engine_routing.py`: stub `HotdogContainerDiscovery` cho đặt `path`, ghi event.
- Đã chạy trên Linux (có `swiftc` thật): `unittest discover -s Tests -p 'test_*.py'` **137 OK (11 skip)**;
  `check_production.py` OK; 6 script CI chạy tay OK; 4 bước `swiftc` chạy được trên Linux đều PASS.
- **UNTESTED**: các bước `swiftc` cần CryptoKit/MachO/Security/ObjC (download interop, license
  transport, device identity, recovery, pinned-TLS, catalog) không biên dịch được trên Linux → CI macOS;
  chưa build IPA, chưa chạy trên iPhone thật.


- Log: `test_actual_container_discovery_and_background_preparation` exit 1; swiftc báo
  `cannot find 'HotdogContainerDiscovery' in scope` và
  `value of type 'ContainerStore' has no member 'currentRouteSupportsContainerAccess'`.
- Nguyên nhân: fixture trong `Tests/test_worse_query_integration.py` cắt
  `resolveAppContainerForPatch` (2.4.1 thêm nhánh hotd0g) nhưng chưa cắt kèm cổng tuyến
  và không mang file discovery (bản thật gọi cầu ObjC nên không dùng được trong lượt thuần Swift).
- Sửa (3 file, 0 dòng code app):
  1. `Tests/container_discovery_fixture.py` (mới): gom phần ghép nguồn; cắt nguyên văn
     `currentRouteSupportsContainerAccess` từ production (có assert tên), stub
     `HotdogContainerDiscovery` khớp chữ ký, danh sách nguồn kèm theo.
  2. `Tests/test_worse_query_integration.py`: dùng fixture trên (bớt ~50 dòng inline).
  3. `Tests/test_container_discovery_fixture.py` (mới, 4 test): canh tĩnh trên Linux.
- Đã chạy: 131 test OK (29 skip), `check_production.py` OK. Thử ngược: bỏ stub → đỏ,
  bỏ cổng tuyến → đỏ (guard thật sự bắt).
- **UNTESTED**: không có swiftc trên máy này → lượt biên dịch fixture vẫn phải CI macOS xác nhận.


## Bug "Không hoàn tất được thao tác" trên bản ký doanh nghiệp (20/12/2026) — hotd0g chưa có đường dò container
- Triệu chứng: bật bất kỳ chức năng nào cũng chỉ hiện một câu chung; carrier hotd0g đã chọn được (ảnh chụp).
- Nguyên nhân: tầng container/patch chỉ nhận `.legacy3105` (+ worse_query). Bản ký doanh nghiệp
  không có App Group → kế hoạch rơi xuống hotd0g → `ContainerStore.resolveAppContainerForPatch`
  ném `WorseQueryError.unsupportedOS`, hai cửa cấp quyền trong `PatchTransaction` ném
  `appGroupUnavailable`; `FeaturesView` nuốt thành câu chung. Không phải UI/Liquid Glass.
- Sửa (5 file, +1 test mới):
  1. `helpers/HotdogContainerDiscovery.swift` (mới): liệt kê `.../Containers/Data/Application`
     bằng hotd0g, đọc `MCMMetadataIdentifier`, đệm có kiểm lại metadata, giải phóng token gốc.
  2. `helpers/ContainerStore.swift`: `currentRouteSupportsContainerAccess` (nhận `.legacy3105` + `.hotd0g`);
     nhánh hotd0g trong `resolveAppContainerPath` / `resolveAppContainerForPatch`;
     `grantContainerAccess` cấp token hotd0g.
  3. `helpers/PatchTransaction.swift`: 2 cửa dùng `currentRouteSupportsContainerAccess`.
  4. `views/FeaturesView.swift`: `failureMessage` giữ giai đoạn P01–P06 + lý do đã lọc đường dẫn.
  5. `Tests/test_hotdog_container_discovery.py`: 11 test canh dây nối trên.
- Đã chạy trên Linux: 127 test OK (29 skip), `check_production.py` OK.
- **UNTESTED**: không có Xcode/iOS SDK ở đây → chưa build IPA, chưa chạy trên máy thật.


## CI AirliftFFI (19/12/2026, vòng 2) — chốt nguyên nhân bằng log thật + gate tự giải thích
- Ảnh log mới: bước `Build App (Unsigned)` (20s) không có dòng `error:` của compiler nào;
  dòng cuối trước `Error: Process completed with exit code 65` là
  warning của script phase `Verify Native iOS Compatibility` → chết đúng ở script phase, không phải lỗi Swift.
- Đã chạy lại kiểm tra trên chính archive trong cây src:
  - `ios-arm64/libairlift_ffi.a`: 969 object `iOS=18.0.0` → exit 1
  - `ios-arm64-simulator/libairlift_ffi.a`: 969 object `iOS=18.0.0` → exit 1
  ⇒ archive trong repo **vẫn là bản iOS 18**, tức bước rebuild trong CI chưa hề ghi đè (workflow cũ hoặc step không chạy).
- Thay đổi lần này (3 file, 0 dòng Swift):
  1. `ReleaseTools/verify_native_gate.sh` (mới): in archive + size + sha256, in nguyên văn lỗi,
     tách riêng case "incompatible objects" kèm hướng dẫn rebuild; chỉ khi
     `AIRLIFT_ALLOW_IOS18_ARCHIVE=1` mới hạ xuống warning (dùng cho build UI local, KHÔNG phát hành).
  2. `project.pbxproj`: phase chỉ còn gọi gate script; thêm `alwaysOutOfDate = 1` để hết warning
     "will be run during every build because it does not specify any outputs".
  3. `build.yml`: giữ nguyên như vòng 1 (preflight + rebuild + verify sau rebuild + artifact log).
- Đã kiểm thật trên Linux: gate với archive 18.0 → exit 1, thông báo rõ; với flag → exit 0 + warning;
  script tách từ pbxproj qua `bash -n` OK; YAML 30 step parse OK; pbxproj cân bằng ngoặc.
- **UNTESTED**: chưa build được trên macOS/Xcode; chưa rebuild được Rust→iOS ở đây.

## CI (19/12/2026, vòng 3) — tìm ra lỗi làm job đỏ: test CI, không phải compile
- Chạy đúng loạt test Python mà CI chạy trước bước build, trên cây src đã gộp UI:
  `Tests/test_ios16_compatibility.py::BuildWiringTests.test_ci_and_xcode_reject_wrong_native_target_before_distribution`
  FAIL vì `assertIn('--max-ios 16.0', project)` — phase Xcode vẫn truyền tham số kiểu cũ `"16.0"`.
  ⇒ Đây chính là step fail (exit 1) trước cả bước rebuild, nên rebuild không bao giờ chạy tới.
- Sửa (2 file, 0 dòng Swift):
  1. `ThreeOneOSFive.xcodeproj/project.pbxproj`: phase gọi
     `verify_native_gate.sh --archive <path> --platform <device|simulator> --max-ios 16.0`.
  2. `ReleaseTools/verify_native_gate.sh`: nhận cờ `--archive/--platform/--max-ios` (kèm `--x=y`),
     vẫn nhận kiểu vị trí cũ `<archive> [device|simulator] [max-ios]`; thiếu archive → exit 2.
- Kiểm thật trên Linux: gate kiểu cờ → exit 1 (969 object iOS 18), kiểu cũ → exit 1, cờ + `AIRLIFT_ALLOW_IOS18_ARCHIVE=1` → exit 0, thiếu tham số → exit 2; `bash -n` OK; YAML 32 step parse OK.
- **Toàn bộ test: 115 test OK (29 skipped)** — hết lỗi đỏ.
- Vẫn còn: `patches/airlift-source.lock.json` ghim `rust_toolchain = "1.98.1"` (không tồn tại thật);
  `build_airlift_compat.sh` đã có fallback sang stable (rustup không cài được 1.98.1 → tự dùng toolchain mặc định).
- **UNTESTED**: chưa build được trên macOS/Xcode; chưa rebuild Rust→iOS ở môi trường này.

## CI step "Verify production public configuration" (20/12/2026) — đỏ do test, không phải UI
- Log: fail ở `Tests/test_worse_query_integration.py:139` (`test_actual_container_discovery_and_background_preparation`),
  `swiftc` báo thiếu 6 khai báo trong file `Discovery.swift` do test tự ghép:
  `AccessPlan` ×1, `AccessRouteMatrix` ×1, `AccessRouteCoordinator` ×4.
- Nguyên nhân: test cắt `enum ExploitSupportPolicy` từ `KernelExploit.swift` rồi ghép vào file tạm,
  nhưng chỉ truyền `ContainerScanProgress.swift` + `IOS27ContainerPreparation.swift` +
  `ContainerDiscoverySelfCheck.swift` cho `swiftc` — thiếu ma trận + coordinator. Không thiếu file,
  không liên quan Liquid Glass / giao diện.
- Sửa (2 file test, 0 dòng Swift app):
  1. `Tests/test_worse_query_integration.py`: thêm `AccessRouteMatrix.swift` +
     `AccessRouteCoordinator.swift` vào lệnh `swiftc` (giống bước CI
     "Verify access route matrix and hotd0g fallbacks" và `Tests/extract_support_policy.py`).
  2. `Tests/test_access_route_wiring.py`: thêm contract test — file nào ghép policy mà không kèm
     hai nguồn route thì fail, để lỗi này không tái diễn.
- Đã kiểm trên Linux: `test_worse_query_integration.py` 15 test (6 skip vì cần macOS),
  `test_access_route_wiring.py` 17 test, `unittest discover` 116 test OK,
  `ReleaseTools/check_production.py` OK. Quét ký hiệu tĩnh: mọi type trong file ghép đều có khai báo,
  không trùng khai báo top-level giữa 5 nguồn.
- **UNTESTED**: máy này không có Swift/Xcode nên chưa chạy `swiftc` và chưa chạy binary self-check;
  phải để CI macOS xác nhận.

## CI đỏ 3 bước fixture còn lại (20/12/2026 07:00) — 2.4.3
- Log CI: `Tests/test_toggle_recovery_flow.py`, `Tests/test_patch_operation_boundaries.py`,
  `Tests/test_catalog_recovery.py` đỏ ở bước `swiftc` (fixture ghép từ production).
- Nguyên nhân chung: fixture thiếu thứ production mới dùng —
  `ContainerStore.currentRouteSupportsContainerAccess` (boundary),
  `Self.failureMessage` + `PatchOperationError: LocalizedError` (toggle, catalog),
  `Self.isPatchOperationCancellation`/`encodedRecord`/`maximumJournalBytes` (catalog).
- Sửa (0 dòng Swift app, chỉ Tests + workflow + CHANGELOG):
  1. `Tests/test_patch_operation_boundaries.py`: thêm cổng tuyến; tách
     `container_commit_sources()` ra mức module.
  2. `Tests/test_toggle_recovery_flow.py` + `Tests/test_catalog_recovery.py` +
     `Tests/CatalogRecoveryFixtures.swift`: biên dịch nguyên văn
     `PatchOperationStage` / `PatchOperationError` từ `PatchProjectModels.swift`,
     `PatchPackageError` theo đúng hợp đồng `LocalizedError`, bỏ enum tự chế.
  3. `Tests/test_fixture_contract_symbols.py` (mới, 6 test): dựng cả 4 fixture trên Linux,
     đòi mọi `Type.member` / `Self.member` phải có khai báo; đã thử ngược thấy đỏ đúng chỗ.
  4. `.github/workflows/build.yml`: chạy tường minh test trên trong bước
     "Verify production public configuration".
- Đã kiểm trên Linux: `unittest discover` 137 test OK (29 skip vì cần macOS),
  `check_production.py` OK, 5 script wiring OK, ngoặc 4 fixture cân bằng 0.
- **UNTESTED**: chưa chạy `swiftc` (máy không có Xcode) — vẫn cần CI macOS xác nhận.

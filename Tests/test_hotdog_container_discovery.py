"""Canh tuyến hotd0g trong tầng dò container / cấp quyền khi patch.

Lỗi được canh: `ContainerStore` chỉ chấp nhận `.legacy3105` (và worse_query),
nên bản ký doanh nghiệp KHÔNG có App Group — nơi kế hoạch rơi xuống hotd0g —
bị chặn toàn bộ: bật chức năng nào cũng ném `WorseQueryError.unsupportedOS`
rồi UI hiện câu chung "Không hoàn tất được thao tác…".

Bộ này chỉ kiểm tra dây nối tĩnh (không có Xcode/Swift trên Linux). Hành vi
thật trên máy vẫn là UNTESTED cho tới khi CI macOS chạy.
"""
from pathlib import Path
import re
import unittest

ROOT = Path(__file__).resolve().parents[1]
APP = ROOT / 'ThreeOneOSFive'
HELPERS = APP / 'helpers'
CONTAINER_STORE = HELPERS / 'ContainerStore.swift'
PATCH_TRANSACTION = HELPERS / 'PatchTransaction.swift'
FEATURES_VIEW = APP / 'views' / 'FeaturesView.swift'
DISCOVERY = HELPERS / 'HotdogContainerDiscovery.swift'


def _slice(text: str, start: str, end: str) -> str:
    """Đoạn văn bản từ `start` tới lần xuất hiện kế tiếp của `end`."""
    index = text.index(start)
    stop = text.index(end, index + len(start))
    return text[index:stop]


class HotdogContainerDiscoveryWiringTests(unittest.TestCase):

    def setUp(self):
        self.discovery = DISCOVERY.read_text(encoding='utf-8')
        self.store = CONTAINER_STORE.read_text(encoding='utf-8')
        self.transaction = PATCH_TRANSACTION.read_text(encoding='utf-8')

    def test_discovery_file_exists(self):
        self.assertTrue(DISCOVERY.is_file(), "Thiếu HotdogContainerDiscovery.swift")
        self.assertGreater(DISCOVERY.stat().st_size, 0, "HotdogContainerDiscovery.swift rỗng")

    def test_discovery_uses_hotdog_route_and_metadata(self):
        """Bundle ID phải lấy từ metadata của container, không đoán theo thứ tự."""
        self.assertIn('AccessRouteCoordinator.usesHotdog', self.discovery)
        self.assertIn('HotdogAccess.supports(applicationRoot)', self.discovery)
        self.assertIn('MCMMetadataIdentifier', self.discovery)
        self.assertIn('.com.apple.mobile_container_manager.metadata.plist', self.discovery)
        self.assertIn('ContainerStore.isApplicationContainerPath', self.discovery)

    def test_discovery_releases_root_token(self):
        """Token lấy cho gốc container phải được giải phóng, nếu không sẽ rò handle."""
        self.assertIn('WorseQueryHelper.releaseAccess(handle: rootToken)', self.discovery)
        self.assertRegex(self.discovery, r'defer \{[^}]*releaseAccess\(handle: rootToken\)')

    def test_resolve_for_patch_has_hotdog_branch(self):
        body = _slice(self.store,
                      'static func resolveAppContainerForPatch(bundleID: String) throws -> String {',
                      'private static var worseQueryResume')
        self.assertIn('HotdogContainerDiscovery.containerPath(bundleID: bundleID)', body,
                      "resolveAppContainerForPatch thiếu nhánh hotd0g")
        self.assertIn('currentRouteSupportsContainerAccess', body)

    def test_resolve_path_has_hotdog_branch(self):
        body = _slice(self.store,
                      'static func resolveAppContainerPath(bundleID: String, allowMetadataScan: Bool = true,',
                      'guard ExploitSupportPolicy.currentAccessProvider == .legacy3105 else { return nil }')
        self.assertIn('HotdogContainerDiscovery.containerPath(bundleID: bundleID)', body,
                      "resolveAppContainerPath thiếu nhánh hotd0g")

    def test_grant_container_access_supports_hotdog(self):
        body = _slice(self.store,
                      'static func grantContainerAccess(_ containerPath: String) -> Int64 {',
                      'static func containersFromFilesystem')
        self.assertIn('HotdogAccess.token(for: clean)', body,
                      "grantContainerAccess không cấp token hotd0g")

    def test_route_capability_covers_hotdog(self):
        body = _slice(self.store,
                      'static var currentRouteSupportsContainerAccess: Bool {',
                      'static func grantContainerAccess')
        self.assertIn('.hotd0g', body)
        self.assertIn('.legacy3105', body)

    def test_patch_pipeline_gates_accept_hotdog(self):
        """Hai cửa cấp quyền trong PatchTransaction không được chặn hotd0g."""
        self.assertEqual(self.transaction.count('ContainerStore.currentRouteSupportsContainerAccess'), 2,
                         "PatchTransaction phải dùng currentRouteSupportsContainerAccess ở cả hai cửa")
        self.assertNotRegex(
            self.transaction,
            r'guard ExploitSupportPolicy\.currentAccessProvider == \.legacy3105 else \{\s*\n\s*throw WorseQueryError\.appGroupUnavailable',
            "PatchTransaction còn chặn cứng bằng .legacy3105",
        )

    def test_features_view_surfaces_operation_error(self):
        """Toast phải nêu giai đoạn P01–P06 thay vì câu chung chung."""
        view = FEATURES_VIEW.read_text(encoding='utf-8')
        self.assertIn('static func failureMessage(for error: Error) -> String', view)
        self.assertIn('as? PatchOperationError', view)
        self.assertIn('as? DirectPatchExecutionError', view)

    def test_xcode_project_registers_discovery(self):
        proj = (ROOT / 'ThreeOneOSFive.xcodeproj' / 'project.pbxproj').read_text(encoding='utf-8')
        self.assertIn('HotdogContainerDiscovery.swift in Sources', proj)
        self.assertRegex(proj, r'HDF011 /\* HotdogContainerDiscovery\.swift \*/ = \{isa = PBXFileReference')
        self.assertIn('\t\t\t\tHDB011 /* HotdogContainerDiscovery.swift in Sources */,', proj)
        self.assertIn('\t\t\t\tHDF011 /* HotdogContainerDiscovery.swift */,', proj)

    def test_no_private_paths_in_discovery_logs(self):
        """Log không được nối chuỗi đường dẫn container của ứng dụng khác."""
        for line in self.discovery.splitlines():
            if 'log(' in line:
                self.assertNotIn('directory)', line, f"Log lộ đường dẫn: {line.strip()}")


if __name__ == '__main__':
    unittest.main()

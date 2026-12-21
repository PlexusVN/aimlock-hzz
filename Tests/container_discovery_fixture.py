"""Ghép nguồn fixture ContainerStore mà test biên dịch bằng swiftc.

Vì sao tách ra file riêng: fixture này cắt nguyên văn một số hàm production rồi
đưa cho swiftc. Mọi file mà đoạn cắt dùng tới phải nằm trong cùng lượt biên dịch
— thiếu một file thì lỗi chỉ hiện trên CI macOS ("cannot find X in scope"), còn
trên Linux bộ Python vẫn xanh. Tách ra đây để test Linux
Tests/test_container_discovery_fixture.py kiểm tĩnh cùng một nguồn.
"""
from pathlib import Path

from check_airlift_pairing_finish import extract_function

ROOT = Path(__file__).resolve().parents[1]
HELPERS = ROOT / 'ThreeOneOSFive/helpers'

# Các file production phải đi kèm trong cùng lượt swiftc.
CONTAINER_DISCOVERY_COMPANIONS = [
    'AccessRouteMatrix.swift',
    'AccessRouteCoordinator.swift',
    'ContainerScanProgress.swift',
    'IOS27ContainerPreparation.swift',
]

# Lớp dò container hotd0g gọi cầu Objective-C wq_hotdog_* nên không thể đưa
# nguyên bản vào lượt swiftc chỉ có Swift. Fixture giữ đúng hợp đồng chữ ký;
# test Linux đối chiếu chữ ký này với file production.
HOTDOG_DISCOVERY_FIXTURE = '''
/// Fixture của HotdogContainerDiscovery (bản thật cần cầu Objective-C).
enum HotdogContainerDiscovery {
    static var lookups: [String] = []
    static var paths: [String: String] = [:]
    static func containerPath(bundleID: String) -> String? {
        lookups.append(bundleID)
        return paths[bundleID]
    }
}
'''


def container_route_support_source(store: str) -> str:
    """Cắt nguyên văn ContainerStore.currentRouteSupportsContainerAccess."""
    marker = 'static var currentRouteSupportsContainerAccess: Bool {'
    if marker not in store:
        raise AssertionError(
            'ContainerStore.currentRouteSupportsContainerAccess đã đổi tên/bị xoá: '
            'cập nhật Tests/container_discovery_fixture.py theo production.')
    tail = store.split(marker, 1)[1]
    tail = tail.split('\n    static func grantContainerAccess', 1)[0]
    return marker + tail + '\n'


def container_discovery_source() -> str:
    """Ghép nguồn fixture container discovery từ các file production."""
    store = (HELPERS / 'ContainerStore.swift').read_text(encoding='utf-8')
    helper = (HELPERS / 'WorseQueryHelper.swift').read_text(encoding='utf-8')
    validator = (HELPERS / 'PatchProjectModels.swift').read_text(encoding='utf-8')
    merger = (HELPERS / 'ContainerBrowserLogic.swift').read_text(encoding='utf-8')
    policy = (HELPERS / 'KernelExploit.swift').read_text(encoding='utf-8')
    policy = policy.split('enum ExploitSupportPolicy {', 1)[1].split('// MARK: - Sandbox & Filesystem Access Helpers', 1)[0]
    code = helper.split('public final class WorseQueryHelper')[0] + '\nenum ExploitSupportPolicy {' + policy
    code += merger.split('enum ContainerAccessPolicy {')[0].replace('import Foundation', '')
    code += '\nenum PatchPathValidator {\n' + extract_function(validator, 'static func canonicalBundleIdentifier(') + '\n}\n'
    code += store.split('// BEGIN CONTAINER IDENTITY EVIDENCE', 1)[1].split('// END CONTAINER IDENTITY EVIDENCE', 1)[0]
    code += '\nenum ContainerStore {\nstatic let discoveryLock = NSLock()\nprivate static var worseQueryResume: [String: (next: UInt64, maximum: UInt64)] = [:]\nprivate static var worseQueryGeneralCandidates: [String] = []\nstatic let appDataRoot = "/var/mobile/Containers/Data/Application"\n'
    for signature in ['static func prepareWorseQueryFilesystemAccess(', 'static func prepareIOS27Access(', 'static func resolveAppContainerForPatch(',
                      'static func isApplicationContainerPath(', 'static func metadataPath(', 'static func readWorseQueryIdentity(']:
        code += extract_function(store, signature).replace('ContainerScanProgress.shared', 'DiscoveryFixture.progress') + '\n'
    # resolveAppContainerForPatch đọc cổng tuyến hiện tại (legacy3105/hotd0g).
    code += container_route_support_source(store)
    code += 'static func resolveAppContainerPath(bundleID: String, allowMetadataScan: Bool = true, retainAccess: Bool = true) -> String? { DiscoveryFixture.legacyCalls += 1; return nil }\n}\n'
    code += HOTDOG_DISCOVERY_FIXTURE
    code = code.replace('static func resolveAppContainerPath(bundleID:', 'static func resolveContainerWithWorseQuery(bundleID: String) throws -> String { preconditionFailure("legacy scan reached on iOS27") }\nstatic func resolveAppContainerPath(bundleID:')
    return code

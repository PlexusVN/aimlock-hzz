"""Canh tĩnh lỗi "fixture ghép thiếu nguồn" ngay trên Linux.

Lượt biên dịch thật của fixture ContainerStore chỉ chạy trên macOS. Nếu fixture
cắt một hàm production mà hàm đó dùng tới kiểu/thành viên chưa có trong cùng lượt
swiftc, Linux vẫn xanh còn CI macOS mới đỏ ("cannot find X in scope", exit 1) —
đã xảy ra hai lần. Bộ test này đối chiếu tĩnh để lỗi lộ ra trước khi push.
"""
import re
import unittest
from pathlib import Path

from container_discovery_fixture import (CONTAINER_DISCOVERY_COMPANIONS,
                                         HOTDOG_DISCOVERY_FIXTURE,
                                         HELPERS, ROOT,
                                         container_discovery_source,
                                         container_route_support_source)

FIXTURE = ROOT / 'Tests' / 'ContainerDiscoverySelfCheck.swift'


def without_comments_and_strings(text: str) -> str:
    text = re.sub(r'/\*.*?\*/', '', text, flags=re.S)
    text = re.sub(r'//[^\n]*', '', text)
    text = re.sub(r'"(?:[^"\\\n]|\\.)*"', '""', text)
    return text


def declared_types(text: str) -> set:
    return set(re.findall(r'\b(?:enum|struct|class|protocol|actor|typealias)\s+([A-Z]\w*)', text))


def production_types() -> set:
    found = set()
    for source in (ROOT / 'ThreeOneOSFive').rglob('*.swift'):
        found |= declared_types(without_comments_and_strings(source.read_text(encoding='utf-8', errors='ignore')))
    return found


class ContainerDiscoveryFixtureClosure(unittest.TestCase):
    def test_every_production_type_used_by_fixture_is_declared_or_compiled(self):
        code = without_comments_and_strings(container_discovery_source())
        available = declared_types(code)
        for name in CONTAINER_DISCOVERY_COMPANIONS:
            available |= declared_types(without_comments_and_strings((HELPERS / name).read_text(encoding='utf-8')))
        available |= declared_types(without_comments_and_strings(FIXTURE.read_text(encoding='utf-8')))

        used = set(re.findall(r'\b([A-Z][A-Za-z0-9_]+)\b', code))
        missing = sorted(used & production_types() - available)
        self.assertEqual(missing, [], (
            'Fixture dùng kiểu production nhưng lượt swiftc không có nguồn khai báo: '
            + ', '.join(missing)
            + '. Thêm file vào CONTAINER_DISCOVERY_COMPANIONS (hoặc stub trong Tests/container_discovery_fixture.py).'))

    def test_container_store_members_used_by_fixture_exist_in_fixture(self):
        # ContainerStore trong fixture che bản production, nên mọi thành viên gọi
        # qua ContainerStore. đều phải được chép vào chính fixture.
        code = without_comments_and_strings(container_discovery_source())
        used = set(re.findall(r'\bContainerStore\.(\w+)', code))
        declared = set(re.findall(r'(?:func|var|let)\s+(\w+)', code))
        self.assertEqual(sorted(used - declared), [], 'Thiếu thành viên ContainerStore trong fixture')

    def test_route_gate_is_cut_verbatim_from_production(self):
        store = (HELPERS / 'ContainerStore.swift').read_text(encoding='utf-8')
        source = without_comments_and_strings(container_discovery_source())
        for branch in ['.legacy3105, .hotd0g', '.worseQuery, .airLift, .unsupported']:
            self.assertIn(branch, source)
        self.assertIn(container_route_support_source(store).split('\n')[0], source)
        # Cổng này phải nằm trước mọi lời gọi dò container cũ.
        patch = source.split('static func resolveAppContainerForPatch(')[1]
        self.assertLess(patch.index('currentRouteSupportsContainerAccess'),
                        patch.index('HotdogContainerDiscovery.containerPath'))

    def test_hotdog_stub_keeps_production_signature(self):
        production = (HELPERS / 'HotdogContainerDiscovery.swift').read_text(encoding='utf-8')
        self.assertIn('static func containerPath(bundleID: String) -> String?', production)
        self.assertIn('static func containerPath(bundleID: String) -> String?', HOTDOG_DISCOVERY_FIXTURE)
        # Bản production cần cầu Objective-C nên không được đưa vào lượt swiftc thuần Swift.
        self.assertNotIn('HotdogContainerDiscovery.swift', CONTAINER_DISCOVERY_COMPANIONS)
        store = (HELPERS / 'ContainerStore.swift').read_text(encoding='utf-8')
        self.assertIn('HotdogContainerDiscovery.containerPath(bundleID: bundleID)', store)


if __name__ == '__main__':
    unittest.main()

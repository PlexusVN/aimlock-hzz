"""Verify AccessRouteMatrix / hotd0g wiring in Astra (Aimlock Hzz).

Bộ này canh phần "một cửa" mới: ma trận tuyến, coordinator, cầu hotd0g và
router. Nó KHÔNG kiểm tra hành vi trên máy thật — phần đó vẫn là UNTESTED.
"""
from pathlib import Path
import plistlib
import re
import unittest

ROOT = Path(__file__).resolve().parents[1]
APP = ROOT / 'ThreeOneOSFive'
HELPERS = APP / 'helpers'
HOTDOG = APP / 'exploit' / 'hotdog'
MATRIX = HELPERS / 'AccessRouteMatrix.swift'


class AccessRouteWiringTests(unittest.TestCase):

    def test_route_files_exist(self):
        for name in ['AccessRouteMatrix.swift', 'AccessRouteCoordinator.swift',
                     'AccessRouteRuntime.swift', 'HotdogAccess.swift',
                     'SandboxAccessRouter.swift']:
            path = HELPERS / name
            self.assertTrue(path.is_file(), f"Thiếu {name}")
            self.assertGreater(path.stat().st_size, 0, f"{name} rỗng")

    def test_hotdog_port_files_exist(self):
        for name in ['WQHotdog.h', 'WQHotdog.m',
                     'AimlockHotdogSupport.h', 'AimlockHotdogSupport.m']:
            path = HOTDOG / name
            self.assertTrue(path.is_file(), f"Thiếu exploit/hotdog/{name}")
            self.assertGreater(path.stat().st_size, 0, f"{name} rỗng")

    def test_hotdog_license_preserved(self):
        """hotd0g là GPL-3.0-or-later: không được xoá ghi công khi port."""
        for name in ['WQHotdog.h', 'WQHotdog.m', 'AimlockHotdogSupport.h',
                     'AimlockHotdogSupport.m']:
            text = (HOTDOG / name).read_text(encoding='utf-8')
            self.assertIn('GPL-3.0', text, f"{name}: mất ghi công giấy phép")
        self.assertIn('lostfnm', (HOTDOG / 'WQHotdog.m').read_text(encoding='utf-8'))

    def test_hotdog_shim_covers_only_three_symbols(self):
        """WQHotdog.m chỉ được phụ thuộc đúng ba ký hiệu của WQ Files."""
        shim = (HOTDOG / 'AimlockHotdogSupport.m').read_text(encoding='utf-8')
        for symbol in ['wq_log', 'WQLocalized', 'WQLocalizedFormat']:
            self.assertIn(symbol, shim, f"Shim thiếu {symbol}")
        self.assertIn('WQSiriClientBundleID', (HOTDOG / 'AimlockHotdogSupport.h').read_text(encoding='utf-8'))
        # Không được kéo nguyên WQ Files (SQLite, trình duyệt tệp…) vào app.
        for banned in ['WQAccess.h', 'WQAccessSafety.h', 'WQLocalization.h', 'WQLaunchServices.h']:
            self.assertNotIn(f'#import "{banned}"', shim,
                             f"Shim không được import {banned}")

    def test_bridging_header_includes_both_hotdog_headers(self):
        content = (APP / 'ThreeOneOSFive-Bridging-Header.h').read_text(encoding='utf-8')
        self.assertIn('#import "exploit/hotdog/WQHotdog.h"', content)
        self.assertIn('#import "exploit/hotdog/AimlockHotdogSupport.h"', content)

    def test_xcode_project_wiring(self):
        proj = (ROOT / 'ThreeOneOSFive.xcodeproj' / 'project.pbxproj').read_text(encoding='utf-8')
        pairs = [
            ('HDB001', 'WQHotdog.m'),
            ('HDB002', 'AimlockHotdogSupport.m'),
            ('HDB003', 'AccessRouteMatrix.swift'),
            ('HDB004', 'AccessRouteCoordinator.swift'),
            ('HDB005', 'AccessRouteRuntime.swift'),
            ('HDB006', 'HotdogAccess.swift'),
            ('HDB007', 'SandboxAccessRouter.swift'),
        ]
        for build_id, name in pairs:
            self.assertIn(f'{build_id} /* {name} in Sources */', proj,
                          f"{name} chưa vào target Sources")
            self.assertIn(f'/* {name} */', proj)
        # File tham chiếu phải trỏ đúng thư mục con.
        self.assertTrue((HOTDOG / 'WQHotdog.m').is_file())

    def test_matrix_has_single_source_of_truth_for_ranges(self):
        text = MATRIX.read_text(encoding='utf-8')
        # Các mốc then chốt phải nằm trong ma trận, không rải rác nơi khác.
        for marker in ['18.7.2', '26.6.1', '26.7.2', '26.7.3', '27.2', '27.3',
                       '24C5049', '24A5355q']:
            self.assertIn(marker, text, f"Ma trận thiếu mốc {marker}")
        # Bốn tuyến + none phải có trong enum.
        for case in ['mobileHouseArrest', 'kernel3105', 'badQuery', 'worseQuery',
                     'hotdog', 'airLift', 'none']:
            self.assertIn(f'case {case}', text, f"Thiếu tuyến {case}")

    def test_patched_build_gate_keeps_upstream_numbering(self):
        """Cổng build đã vá phải đọc theo cùng quy ước với worse_query upstream."""
        text = MATRIX.read_text(encoding='utf-8')
        self.assertIn('isWorseQueryPatched', text)
        self.assertIn('if major != 24', text,
                      'Cổng build phải khoá nhánh 24x, không đoán nhánh khác')
        self.assertIn('return !(number >= 5000 && number < 5049)', text,
                      'Ngưỡng beta 24C5049 phải giữ nguyên như upstream')

    def test_kernel_exploit_delegates_to_matrix(self):
        text = (HELPERS / 'KernelExploit.swift').read_text(encoding='utf-8')
        self.assertIn('AccessRouteMatrix.plan(', text)
        self.assertIn('AccessRouteCoordinator.plan', text)
        self.assertIn('case .hotdog:', text)
        # Không được tự quyết định tuyến bằng cách khớp build rải rác nữa.
        self.assertNotIn('case "24A53', text)

    def test_app_installs_runtime_probes_and_log_sink(self):
        text = (APP / 'App.swift').read_text(encoding='utf-8')
        self.assertIn('AccessRouteRuntime.install()', text)
        self.assertIn('HotdogLogging.install()', text)

    def test_settings_expose_route_preference(self):
        text = (APP / 'views' / 'SettingsView.swift').read_text(encoding='utf-8')
        self.assertIn('AccessRoutePreference.allCases', text)
        self.assertIn('AccessRouteRuntime.refresh()', text)

    def test_sandbox_access_router_uses_whole_chain(self):
        text = (HELPERS / 'SandboxAccessRouter.swift').read_text(encoding='utf-8')
        self.assertIn('for route in plan.chain', text,
                      'Router phải thử cả chuỗi, không chỉ tuyến chính')
        self.assertIn('HotdogAccess.token(for: path)', text)
        self.assertIn('WorseQueryHelper.acquireAccess(for: path)', text)
        self.assertIn('SandboxAccessError.noRouteAvailable', text)

    def test_coordinator_is_foundation_only(self):
        """Coordinator phải chạy được trên Linux để self-check không cần Xcode."""
        text = (HELPERS / 'AccessRouteCoordinator.swift').read_text(encoding='utf-8')
        imports = re.findall(r'^import\s+(\w+)', text, re.MULTILINE)
        self.assertEqual(imports, ['Foundation'],
                         f"Coordinator chỉ được import Foundation, đang có {imports}")

    def test_matrix_is_pure_policy(self):
        """Ma trận là hàm thuần: không được đọc UserDefaults/SecTask/thiết bị."""
        text = MATRIX.read_text(encoding='utf-8')
        body = text.split('enum AccessRoutePreference', 1)[-1]
        # UserDefaults chỉ được xuất hiện trong phần lưu lựa chọn, không trong plan().
        plan_start = body.find('static func plan(')
        self.assertGreater(plan_start, 0)
        plan_body = body[plan_start:]
        for banned in ['UserDefaults', 'SecTask', 'ProcessInfo', 'FileManager']:
            self.assertNotIn(banned, plan_body,
                             f"plan() không được chạm {banned} — phải là hàm thuần")

    def test_preference_defaults_to_auto(self):
        text = MATRIX.read_text(encoding='utf-8')
        self.assertIn('return AccessRoutePreference(rawValue: raw) ?? .auto', text)
        self.assertIn('static let storageKey = "aimlock.accessRoute"', text)

    def test_entitlements_untouched(self):
        """Port hotd0g không được nới quyền: entitlement giữ nguyên."""
        with open(APP / 'ThreeOneOSFive.entitlements', 'rb') as handle:
            plist = plistlib.load(handle)
        groups = plist.get('com.apple.security.application-groups', [])
        for expected in ['group.cc.forcequit.worse-query', 'group.com.novax.app']:
            self.assertIn(expected, groups, f"Entitlement App Group bị mất: {expected}")
        self.assertNotIn('com.apple.developer.siri', plist,
                         'hotd0g không cần entitlement Siri; không thêm vào bản ký')

    def test_self_checks_inlining_policy_also_compile_route_sources(self):
        """Ghép enum ExploitSupportPolicy vào file Swift tạm thì phải biên dịch
        kèm AccessRouteMatrix.swift + AccessRouteCoordinator.swift.

        Enum đọc AccessPlan/AccessRouteMatrix/AccessRouteCoordinator; thiếu hai
        file đó là CI đỏ ngay ở bước swiftc (đã xảy ra ở
        test_worse_query_integration), dù UI không liên quan.
        """
        inlines_policy = re.compile(r"(split|index)\(['\"]enum ExploitSupportPolicy \{")
        offenders = []
        for path in sorted((ROOT / 'Tests').glob('test_*.py')):
            text = path.read_text(encoding='utf-8')
            if not ('swiftc' in text and inlines_policy.search(text)):
                continue
            if 'AccessRouteMatrix.swift' not in text or 'AccessRouteCoordinator.swift' not in text:
                offenders.append(path.name)
        self.assertEqual(offenders, [],
                         f"Thiếu route sources khi ghép policy: {offenders}")


if __name__ == '__main__':
    unittest.main()

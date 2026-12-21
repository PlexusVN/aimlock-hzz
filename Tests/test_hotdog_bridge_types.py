"""Canh kiểu ở cầu nối Swift ↔ Objective-C (hotd0g / WQHotdog.h).

Lỗi được canh: CI macOS dừng ở

    ThreeOneOSFive/helpers/HotdogAccess.swift:76:55:
    Cannot convert value of type 'AutoreleasingUnsafeMutablePointer<String?>'
    to expected argument type 'AutoreleasingUnsafeMutablePointer<NSString?>?'

Nghĩa là: tham số thứ hai của `wq_hotdog_probe_service` là
`NSString *_Nullable *_Nullable`, Swift nhập thành
`AutoreleasingUnsafeMutablePointer<NSString?>?`. Truyền `&detail` khi
`detail` là `String?` thì sinh ra `AutoreleasingUnsafeMutablePointer<String?>`
— kiểu khác hẳn, Swift không tự bridge tại chỗ.

Vì sao đáng canh: `&x` (inout-to-pointer) KHÔNG đi qua cầu nối String ↔ NSString,
nên đây là cái bẫy im lặng — code đọc rất tự nhiên mà chỉ macOS mới báo.

Bộ này có hai tầng:
  1. Tĩnh (chạy mọi nơi, kể cả Linux): đọc header, suy ra kiểu Swift bắt buộc cho
     mọi biến được truyền bằng `&` vào tham số con trỏ-cấp-2, và so với khai báo.
     Kèm kiểm nullability: hàm ObjC trả `nil` mà header thiếu `_Nullable` thì
     Swift coi là non-optional → chết lúc chạy.
  2. Động (khi có swiftc, chỉ trên Linux): dựng fixture từ chính HotdogAccess.swift,
     thay `AutoreleasingUnsafeMutablePointer` bằng shim cùng ngữ nghĩa rồi
     typecheck thật. Bản đúng phải qua; bản `String?` phải đỏ đúng thông điệp.
     macOS không chạy tầng này: ở đó Xcode build thật đã là phép thử cuối.
"""
from pathlib import Path
import re
import shutil
import subprocess
import sys
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[1]
APP = ROOT / 'ThreeOneOSFive'
HEADER = APP / 'exploit' / 'hotdog' / 'WQHotdog.h'
IMPLEMENTATION = APP / 'exploit' / 'hotdog' / 'WQHotdog.m'
ACCESS = APP / 'helpers' / 'HotdogAccess.swift'

# Kiểu Swift bắt buộc cho biến truyền `&` vào từng loại pointee trong header.
# Giá trị là tập hợp các khai báo được chấp nhận (không có ngoại lệ nào khác).
EXPECTED_SWIFT_TYPE = {
    'NSString': {'NSString?', 'NSString'},
    'NSError': {'NSError?', 'NSError'},
    'char': {'UnsafeMutablePointer<CChar>?', 'UnsafeMutablePointer<CChar>'},
    'void': {'UnsafeMutableRawPointer?', 'UnsafeMutableRawPointer'},
}

DECL_RE = re.compile(
    r'^\s*(?P<ret>[A-Za-z_][\w \t\*]*?)\s+'
    r'(?P<name>wq_\w+|[A-Za-z_]\w*)\s*\((?P<params>[^;]*)\)\s*;',
    re.M,
)


def _strip_comments(text: str) -> str:
    text = re.sub(r'/\*.*?\*/', '', text, flags=re.S)
    return re.sub(r'//[^\n]*', '', text)


def _split_args(text: str):
    """Tách tham số ở mức ngoặc ngoài cùng."""
    args, depth, current = [], 0, ''
    for ch in text:
        if ch in '([<{':
            depth += 1
        elif ch in ')]>}':
            depth -= 1
        if ch == ',' and depth == 0:
            args.append(current.strip())
            current = ''
        else:
            current += ch
    if current.strip():
        args.append(current.strip())
    return args


def _pointer_params():
    """{tên hàm: [(chỉ số tham số, kiểu pointee, có nullable không)]} cho tham số cấp 2."""
    text = _strip_comments(HEADER.read_text(encoding='utf-8'))
    result = {}
    for match in DECL_RE.finditer(text):
        params = _split_args(match.group('params'))
        out = []
        for index, param in enumerate(params):
            if param in ('void', ''):
                continue
            stars = param.count('*')
            if stars < 2:
                continue
            # `NSString *_Nullable *_Nullable detail` → pointee là NSString
            head = param.split('*')[0]
            head = re.sub(r'\b(_Nullable|_Nonnull|_Null_unspecified|const|__strong)\b', '', head)
            pointee = head.strip().split()[-1] if head.strip() else 'id'
            out.append((index, pointee))
        if out:
            result[match.group('name')] = out
    return result


def _calls(text: str, names):
    """Mọi lời gọi hàm trong `names`: [(tên, [tham số theo thứ tự])]."""
    found = []
    for name in names:
        for match in re.finditer(r'(?<![\w.])' + re.escape(name) + r'\s*\(', text):
            start = match.end() - 1
            depth, end = 0, None
            for pos in range(start, len(text)):
                if text[pos] == '(':
                    depth += 1
                elif text[pos] == ')':
                    depth -= 1
                    if depth == 0:
                        end = pos + 1
                        break
            if end is None:
                continue
            found.append((name, _split_args(text[start + 1:end - 1])))
    return found


def _var_types(text: str):
    """{tên biến: kiểu khai báo} cho `var x: T` / `let x: T`."""
    types = {}
    for match in re.finditer(r'\b(?:var|let)\s+(\w+)\s*:\s*([^=\n{]+)', text):
        types[match.group(1)] = match.group(2).strip()
    return types


def _swift_files():
    return sorted(APP.rglob('*.swift'))


class BridgePointerTypeTests(unittest.TestCase):
    """Biến truyền `&x` vào con trỏ-cấp-2 phải đúng kiểu Swift mà header sinh ra."""

    def test_probe_service_is_the_only_second_level_pointer(self):
        params = _pointer_params()
        self.assertIn('wq_hotdog_probe_service', params)
        self.assertEqual([p[1] for p in params['wq_hotdog_probe_service']], ['NSString'])

    def test_inout_arguments_match_header_pointee_type(self):
        params = _pointer_params()
        problems = []
        for path in _swift_files():
            text = path.read_text(encoding='utf-8')
            variables = _var_types(text)
            for name, args in _calls(text, params):
                for index, pointee in params[name]:
                    if index >= len(args):
                        continue
                    arg = args[index]
                    if not arg.startswith('&'):
                        continue
                    variable = arg[1:].strip()
                    declared = variables.get(variable)
                    allowed = EXPECTED_SWIFT_TYPE.get(pointee)
                    if allowed is None or declared is None:
                        continue
                    if declared not in allowed:
                        problems.append(
                            f'{path.relative_to(ROOT)}: `{variable}` khai là `{declared}` '
                            f'nhưng `{name}` nhận `{pointee} **` → phải là '
                            f'{"/".join(sorted(allowed))}')
        self.assertEqual(problems, [], 'Kiểu cầu nối sai:\n' + '\n'.join(problems))

    def test_probe_service_declares_nsstring(self):
        text = ACCESS.read_text(encoding='utf-8')
        body = self._probe_body(text)
        self.assertIn('var detail: NSString?', body,
                      "probeService phải dùng `NSString?` (kiểu do NSString **_Nullable sinh ra)")
        self.assertNotIn('var detail: String?', body,
                         "`String?` + `&` sinh AutoreleasingUnsafeMutablePointer<String?> — CI đỏ")
        self.assertIn('wq_hotdog_probe_service(&seconds, &detail)', body)
        self.assertIn('detail.map { $0 as String }', body,
                      'Phải bridge ngược về String cho chữ ký công khai của probeService')

    def test_probe_service_public_signature_unchanged(self):
        text = ACCESS.read_text(encoding='utf-8')
        body = self._probe_body(text)
        self.assertIn(
            'static func probeService() -> (state: WQHotdogServiceState, '
            'seconds: TimeInterval, detail: String?)', body,
            'HotdogCarrierSetupView đọc tuple này: đổi chữ ký công khai là phải sửa cả view')

    def _probe_body(self, text: str) -> str:
        start = text.index('static func probeService()')
        depth = 0
        for pos in range(text.index('{', start), len(text)):
            if text[pos] == '{':
                depth += 1
            elif text[pos] == '}':
                depth -= 1
                if depth == 0:
                    return text[start:pos + 1]
        self.fail('Không tìm thấy thân probeService')


class BridgeNullabilityTests(unittest.TestCase):
    """Hàm ObjC trả nil được mà header thiếu `_Nullable` → Swift coi là non-optional."""

    def test_identity_problem_is_nullable_in_header(self):
        header = _strip_comments(HEADER.read_text(encoding='utf-8'))
        line = [l for l in header.splitlines() if 'wq_hotdog_identity_problem' in l]
        self.assertTrue(line, 'Thiếu khai báo wq_hotdog_identity_problem trong header')
        self.assertIn('_Nullable', line[0],
                      'wq_hotdog_identity_problem trả nil khi không có vấn đề: thiếu _Nullable '
                      'thì Swift nhập thành `String` và nổ khi mở Cài đặt')

    def test_identity_problem_implementations_agree(self):
        implementation = _strip_comments(IMPLEMENTATION.read_text(encoding='utf-8'))
        definitions = [l for l in implementation.splitlines()
                       if re.search(r'wq_hotdog_identity_problem\(void\)', l)]
        self.assertEqual(len(definitions), 2,
                         'Có đúng hai nhánh (device / simulator): '
                         f'thấy {len(definitions)}')
        for definition in definitions:
            self.assertIn('_Nullable', definition,
                          f'Nhánh trả nil phải khai _Nullable: {definition.strip()}')

    def test_swift_optional_property_matches_nullable_declaration(self):
        header = _strip_comments(HEADER.read_text(encoding='utf-8'))
        text = ACCESS.read_text(encoding='utf-8')
        problems = []
        for match in re.finditer(
                r'static\s+var\s+(\w+)\s*:\s*String\?\s*\{\s*(\w+)\s*\(', text):
            prop, function = match.group(1), match.group(2)
            declaration = [l for l in header.splitlines() if f'{function}(' in l]
            if not declaration:
                continue
            if '_Nullable' not in declaration[0]:
                problems.append(f'{prop} dùng `{function}` trả `String?` nhưng header thiếu _Nullable')
        self.assertEqual(problems, [], '\n'.join(problems))


@unittest.skipUnless(shutil.which('swiftc'), 'không có swiftc')
@unittest.skipUnless(sys.platform.startswith('linux'),
                     'trên macOS fixture shim sẽ trùng tên với stdlib; ở đó Xcode build là phép thử cuối')
class BridgeFixtureTypecheckTests(unittest.TestCase):
    """Typecheck thật trên phần production của HotdogAccess.swift."""

    SHIM = '''import Foundation

// Linux không có AutoreleasingUnsafeMutablePointer (Darwin-only). UnsafeMutablePointer
// có cùng ngữ nghĩa inout-to-pointer cho phép thử này.
typealias AutoreleasingUnsafeMutablePointer<T> = UnsafeMutablePointer<T>

enum WQHotdogServiceState: Int {
    case answering = 0
    case notRunning = 1
    case notAnswering = 2
    case refusing = 3
    case unknown = 4
}

func wq_hotdog_probe_service(_ seconds: UnsafeMutablePointer<TimeInterval>?,
                             _ detail: AutoreleasingUnsafeMutablePointer<NSString?>?) -> WQHotdogServiceState {
    if let seconds { seconds.pointee = 0 }
    if let detail { detail.pointee = nil }
    return .answering
}

enum HotdogAccess {
'''

    def _fixture(self, body: str) -> str:
        return self.SHIM + body + '\n}\n'

    def _typecheck(self, source: str):
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory) / 'fixture.swift'
            path.write_text(source, encoding='utf-8')
            return subprocess.run([shutil.which('swiftc'), '-typecheck', str(path)],
                                  capture_output=True, text=True, timeout=180)

    def _production_body(self) -> str:
        text = ACCESS.read_text(encoding='utf-8')
        start = text.index('static func probeService()')
        depth = 0
        for pos in range(text.index('{', start), len(text)):
            if text[pos] == '{':
                depth += 1
            elif text[pos] == '}':
                depth -= 1
                if depth == 0:
                    return text[start:pos + 1]
        self.fail('Không tìm thấy thân probeService')

    def test_production_body_typechecks(self):
        result = self._typecheck(self._fixture(self._production_body()))
        self.assertEqual(result.returncode, 0,
                         'probeService trong production không typecheck:\n' + result.stderr[:4000])

    def test_string_variant_still_fails(self):
        """Khống chế: bản `String?` phải đỏ — nếu không, phép thử trên vô nghĩa."""
        body = self._production_body()
        broken = body.replace('var detail: NSString?', 'var detail: String?')
        broken = broken.replace('detail.map { $0 as String }', 'detail')
        self.assertNotEqual(broken, body, 'Không tạo được biến thể lỗi')
        result = self._typecheck(self._fixture(broken))
        self.assertNotEqual(result.returncode, 0, 'Bản `String?` lại qua — fixture không còn bắt lỗi')
        self.assertIn('cannot convert value of type', result.stderr,
                      'Thông điệp lỗi khác dự kiến:\n' + result.stderr[:2000])


if __name__ == '__main__':
    unittest.main()

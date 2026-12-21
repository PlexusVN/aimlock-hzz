"""Static contract check for the Swift fixtures, runnable without a Swift toolchain.

The fixtures splice production bodies into a generated file and compile it on
macOS (or Windows+WSL) only, so a production edit can break the build while every
Linux check stays green. That is exactly how three fixtures went red in CI:
production gained `ContainerStore.currentRouteSupportsContainerAccess`,
`Self.failureMessage` and a `LocalizedError` operation error, but the fixtures
referenced them without declaring or inlining them.

This module builds the same fixture sources the Swift checks compile and asserts
every `Type.member` / `Self.member` reference resolves inside the fixture. It is a
contract check, not a compiler: it proves the symbols exist, not that the fixture
type-checks.
"""
from pathlib import Path
import re
import unittest

import test_catalog_recovery as catalog
import test_patch_operation_boundaries as boundaries
import test_strict_engine_routing as routing
import test_toggle_recovery_flow as toggle

ROOT = Path(__file__).resolve().parents[1]
HELPERS = ROOT / 'ThreeOneOSFive/helpers'
CI_WORKFLOW = ROOT / '.github/workflows/build.yml'

DECL = re.compile(r'\b(?:enum|struct|final class|class|actor|protocol|extension)\s+([A-Z][A-Za-z0-9_]*)')
REF = re.compile(r'\b([A-Z][A-Za-z0-9_]*)\.([a-zA-Z_][A-Za-z0-9_]*)')
SELF_REF = re.compile(r'\bSelf\.([a-zA-Z_][A-Za-z0-9_]*)')
KEYWORD = re.compile(r'\b(?:case|func|var|let|typealias|init|subscript)\b')
IDENT = re.compile(r'[A-Za-z_][A-Za-z0-9_]*')
STRING_LITERAL = re.compile(r'"(?:[^"\\\n]|\\.)*"')
FILE_EXTENSIONS = {'swift', 'm', 'mm', 'h', 'plist', 'json', 'md', 'pbxproj', 'xcodeproj'}

# Types the fixtures legitimately borrow from the standard library or from
# compiler synthesis (Codable's CodingKeys); a reference to these is never a stub.
IGNORE_TYPES = {'String', 'Array', 'Dictionary', 'Set', 'Data', 'URL', 'Date',
                'JSONEncoder', 'JSONDecoder', 'FileManager', 'Task', 'UUID',
                'CharacterSet', 'Result', 'Optional', 'Int', 'Double', 'Bool',
                'NSError', 'NSLock', 'DispatchWorkItem', 'CheckedContinuation',
                'Swift', 'Foundation', 'Self', 'Locale', 'NumberFormatter',
                'ISO8601DateFormatter', 'TimeZone', 'CodingKeys', 'Bundle',
                'DispatchQueue', 'Thread', 'Notification', 'NotificationCenter'}


def declared_types(text):
    return set(DECL.findall(text))


def _top_level_segments(tail):
    """Split `a=0, b=(1,2), c` into segments, ignoring commas inside parentheses."""
    segments, depth, current = [], 0, ''
    for char in tail:
        if char == '(':
            depth += 1
        elif char == ')':
            depth -= 1
        if char == ',' and depth == 0:
            segments.append(current)
            current = ''
            continue
        current += char
    segments.append(current)
    return segments


def declared_members(text):
    """Names introduced by case/func/var/let/typealias anywhere in the source."""
    names = set()
    for match in KEYWORD.finditer(text):
        keyword = match.group(0)
        tail = text[match.end():match.end() + 240].split('\n', 1)[0].partition('{')[0]
        if keyword in ('var', 'let', 'case'):
            for segment in _top_level_segments(tail):
                found = IDENT.search(segment)
                if found:
                    names.add(found.group(0))
        else:
            found = IDENT.search(tail)
            if found:
                names.add(found.group(0))
    return names


def strip_string_literals(code):
    """Drop string literals so paths like "AccessRouteMatrix.swift" are not read as refs."""
    return STRING_LITERAL.sub('""', code)


def unresolved(code, extra_sources=()):
    sources = [code] + list(extra_sources)
    types = set().union(*(declared_types(source) for source in sources))
    members = set().union(*(declared_members(source) for source in sources))
    # nested types (`Parent.Child`) are declared here too, not just members
    members |= types
    missing = set()
    for type_name, member in REF.findall(code):
        if member == 'self' or type_name in IGNORE_TYPES or type_name not in types:
            continue
        if member in FILE_EXTENSIONS:
            continue
        if member not in members:
            missing.add(f'{type_name}.{member}')
    return missing


def unresolved_self(code, extra_sources=()):
    sources = [code] + list(extra_sources)
    members = set().union(*(declared_members(source) for source in sources))
    return {f'Self.{member}' for member in SELF_REF.findall(code) if member not in members}


def ci_swiftc_steps():
    """Steps in the CI workflow that invoke swiftc directly on repository sources.

    Steps that compile a file generated in $RUNNER_TEMP are skipped here: those
    fixtures come from the extract_*.py helpers and are covered by the fixture
    tests above. What remains is the class that broke the catalog step - the
    compiler sees the real production file plus the checked-in self-check, so
    every stub the self-check declares must cover what production uses.
    """
    joined = re.sub(r'\\\n', ' ', CI_WORKFLOW.read_text(encoding='utf-8'))
    steps = []
    for line in joined.splitlines():
        stripped = line.strip()
        if not stripped.startswith('swiftc '):
            continue
        files = [token.strip('\'"') for token in stripped.split()[1:] if token.endswith('.swift')]
        if not files or any('$' in path for path in files):
            continue
        if not all((ROOT / path).is_file() for path in files):
            continue
        steps.append(files)
    return steps


class FixtureContractSymbols(unittest.TestCase):
    maxDiff = None

    def fixtures(self):
        return {
            'boundary': boundaries.container_commit_sources(),
            'routing': routing.routing_sources(),
            'catalog': catalog.production_sources(),
            'toggle': toggle.toggle_sources(),
        }

    def test_fixtures_reference_only_declared_symbols(self):
        problems = {}
        for name, code in self.fixtures().items():
            missing = unresolved(code) | unresolved_self(code)
            if missing:
                problems[name] = sorted(missing)
        self.assertEqual(problems, {}, f'fixture references undeclared symbols: {problems}')

    def test_routing_fixture_compiles_the_production_route_gate(self):
        code = routing.routing_sources()
        self.assertIn('static var currentRouteSupportsContainerAccess', code)
        self.assertIn('enum HotdogContainerDiscovery', code)
        self.assertIn('enum HotdogAccess', code)
        self.assertIn('enum ExploitSupportPolicy', code)

    def test_hotdog_stubs_match_production_signatures(self):
        access = (HELPERS / 'HotdogAccess.swift').read_text(encoding='utf-8')
        discovery = (HELPERS / 'HotdogContainerDiscovery.swift').read_text(encoding='utf-8')
        code = routing.routing_sources()
        for signature in ('static func supports(_ path: String) -> Bool',
                          'static func token(for path: String) -> Int64',
                          'static var status: String'):
            self.assertIn(signature, access)
            self.assertIn(signature, code)
        self.assertIn('static func containerPath(bundleID: String) -> String?', discovery)
        self.assertIn('static func containerPath(bundleID: String) -> String?', code)

    def test_operation_error_keeps_production_localized_contract(self):
        # showFailure formats through Self.failureMessage -> PatchOperationError.errorDescription,
        # so the fixture must compile the production type instead of a bare stub.
        code = toggle.toggle_sources()
        self.assertIn('static func failureMessage(for error: Error) -> String', code)
        self.assertIn('struct PatchOperationError: LocalizedError', code)
        self.assertIn('var errorDescription: String?', code)
        self.assertIn('enum PatchOperationStage: String', code)
        for stage in ('download', 'staging', 'decode', 'target', 'access', 'write'):
            self.assertIn(stage, code)

    def test_fixtures_do_not_redeclare_production_types(self):
        code = catalog.production_sources()
        for type_name in ('PatchOperationStage', 'PatchOperationError'):
            self.assertEqual(len(re.findall(rf'\b(?:enum|struct|class)\s+{type_name}\b', code)), 1,
                             f'{type_name} must be declared exactly once in the catalog fixture')
        self.assertEqual(len(re.findall(r'\benum\s+PatchPackageError\b', code)), 1,
                         'PatchPackageError stub must stay a single declaration')

    def test_boundary_fixture_declares_the_route_gate(self):
        self.assertIn('static var currentRouteSupportsContainerAccess',
                      boundaries.container_commit_sources())

    def test_ci_swiftc_steps_supply_every_symbol_the_production_files_use(self):
        # CI compiles real production files next to a checked-in self-check. When
        # production starts calling a member of a type the self-check stubs, the
        # stub has to grow too or swiftc fails on macOS only. The catalog step
        # broke exactly that way: PatchTransaction gained
        # ContainerStore.currentRouteSupportsContainerAccess and the stub did not.
        steps = ci_swiftc_steps()
        self.assertTrue(steps, 'the CI workflow exposes no swiftc step on repository sources')
        problems = {}
        for files in steps:
            sources = {path: (ROOT / path).read_text(encoding='utf-8') for path in files}
            pool = list(sources.values())
            for path, code in sources.items():
                if not path.startswith('ThreeOneOSFive/'):
                    continue
                missing = unresolved(strip_string_literals(code), pool)
                if missing:
                    problems.setdefault(path, set()).update(missing)
        self.assertEqual({path: sorted(names) for path, names in problems.items()}, {},
                         'a CI self-check stub is missing a member production now uses')

    def test_catalog_fixture_covers_the_route_gate_it_stubs(self):
        fixture = (ROOT / 'Tests/CatalogApplicationSelfCheck.swift').read_text(encoding='utf-8')
        self.assertIn('enum ContainerStore {', fixture)
        self.assertIn('static var currentRouteSupportsContainerAccess', fixture)
        self.assertIn('static var currentRouteSupportsContainerAccess: Bool {\n        switch ExploitSupportPolicy.currentAccessProvider',
                      fixture)

    def test_catalog_route_gate_covers_the_providers_the_fixture_declares(self):
        # The catalog fixture narrows AccessProvider to the routes it actually
        # runs, so the mirrored gate must switch over that narrowed set without a
        # default; a new stub case would otherwise make the switch non-exhaustive
        # on macOS only. The stub must also stay a subset of production.
        fixture = (ROOT / 'Tests/CatalogApplicationSelfCheck.swift').read_text(encoding='utf-8')
        production = (HELPERS / 'KernelExploit.swift').read_text(encoding='utf-8')
        declared = re.search(r'enum AccessProvider[^{]*\{[^{}]*?case ([^{}]+)\}', fixture)
        self.assertIsNotNone(declared, 'the catalog fixture no longer stubs AccessProvider')
        cases = [name.strip().lstrip('.') for name in declared.group(1).split(',') if name.strip()]
        gate = re.search(r'static var currentRouteSupportsContainerAccess: Bool \{(.*?)\n    \}', fixture, re.S)
        self.assertIsNotNone(gate, 'the fixture no longer mirrors the route gate')
        for case in cases:
            self.assertIn(f'case .{case}:', gate.group(1),
                          f'the route gate does not switch over the stubbed .{case} provider')
        route_block = production.split('enum AccessProvider')[1].split('enum StorageMode')[0]
        production_cases = set(re.findall(r'^\s*case ([a-z][A-Za-z0-9_]*)', route_block, re.M))
        self.assertTrue(production_cases, 'production AccessProvider parsed as empty')
        self.assertLessEqual(set(cases), production_cases,
                             'the fixture stubs a provider production does not define')


if __name__ == '__main__':
    unittest.main()

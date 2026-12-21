"""Ordering contract for Tests/AirLiftIsolationSelfCheck.swift.

The fixture used to order state mutations against in-flight production calls
with fixed `Task.sleep` budgets (5ms / 30ms). On an idle box the spawned task
always wins that race; on a loaded macOS or CI runner it can lose, the
invalidate/cancel then legitimately lands before the call captures its
generation, the call reports healthy, and the self-check traps with no message
(observed as SIGTRAP in the isolation self-check).

These assertions keep the rendezvous deterministic: each parked probe is opened
by the check itself after the mutation, never by a timer.
"""
from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[1]
FIXTURE = ROOT / 'Tests' / 'AirLiftIsolationSelfCheck.swift'


class AirLiftIsolationOrderingContract(unittest.TestCase):
    def test_fixture_parks_probes_instead_of_timing_them(self):
        source = FIXTURE.read_text(encoding='utf-8')
        self.assertIn('final class ProbeGate', source)
        self.assertGreaterEqual(source.count('waitUntilHeld()'), 2)
        self.assertGreaterEqual(source.count('probeGate.open()'), 2)
        self.assertIn('lateHealth.holdProbe = true', source)
        self.assertIn('AirTrafficProtocolClient.shared.holdProbe = true', source)
        self.assertIn('AirTrafficProtocolClient.shared.holdProbe = false', source)

    def test_no_timer_budget_orders_a_state_change(self):
        source = FIXTURE.read_text(encoding='utf-8')
        for hazard in (
            'Task.sleep(nanoseconds: 5_000_000)',
            'Task.sleep(nanoseconds: 30_000_000)',
            'AirTrafficProtocolClient.shared.delay =',
            'lateHealth.delay =',
        ):
            self.assertNotIn(hazard, source)

    def test_spawned_calls_report_entry_before_the_mutation(self):
        source = FIXTURE.read_text(encoding='utf-8')
        for marker in (
            'while enqueued.count == 0',
            'while cancelledEnqueued.count == 0',
            'while tunnel.pendingProbe == nil',
        ):
            self.assertIn(marker, source)


if __name__ == '__main__':
    unittest.main()

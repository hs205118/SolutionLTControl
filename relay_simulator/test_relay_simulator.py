import unittest
import importlib.util
import sys
from pathlib import Path

MODULE_PATH = Path(__file__).resolve().parent / "tools" / "relay_simulator.py"
spec = importlib.util.spec_from_file_location("relay_simulator_cli", MODULE_PATH)
relay_simulator_cli = importlib.util.module_from_spec(spec)
assert spec and spec.loader
sys.modules["relay_simulator_cli"] = relay_simulator_cli
spec.loader.exec_module(relay_simulator_cli)

build_frame = relay_simulator_cli.build_frame
compute_signature = relay_simulator_cli.compute_signature
validate_frame = relay_simulator_cli.validate_frame


class RelaySimulatorTests(unittest.TestCase):
    def test_build_frame_checksum(self):
        frame = build_frame(device_code=1, unit_code=1, value="26.37", decimal_places=2)
        self.assertEqual(frame.hex(), "100801010002060307021e")
        self.assertTrue(validate_frame(frame))

    def test_hmac_signature_is_stable(self):
        frame = bytes.fromhex("100801010002060307021e")
        sig = compute_signature("LTControlRelaySecret2026", "2026-06-11T00:00:00Z", frame)
        self.assertEqual(
            sig,
            "168dbcf65309a507770368a092df38d990f93b72da562fd0af7714fd01047bb0",
        )


if __name__ == "__main__":
    unittest.main()

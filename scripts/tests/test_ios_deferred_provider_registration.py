"""Keep iOS RTC and chat plugin registration off the app startup path."""
from pathlib import Path
import re
import unittest

RUNNER = Path(__file__).resolve().parents[2] / "example/ios/Runner"


class DeferredProviderRegistrationTest(unittest.TestCase):
    def setUp(self):
        self.source = (RUNNER / "DeferredProviderRegistrant.m").read_text()
        self.startup = self.source.split("+ (void)registerWithRegistry:", 1)[1].split(
            "+ (BOOL)activateProvider:", 1
        )[0]

    def test_app_delegate_uses_deferred_registrant(self):
        delegate = (RUNNER / "AppDelegate.swift").read_text()
        self.assertIn("DeferredProviderRegistrant.register", delegate)
        self.assertNotIn("GeneratedPluginRegistrant.register", delegate)

    def test_startup_registers_only_general_plugins(self):
        self.assertEqual(
            set(re.findall(r"REGISTER_PLUGIN\((\w+)\)", self.startup)),
            {"ConnectivityPlusPlugin", "FPPDeviceInfoPlusPlugin",
             "FlutterRealtimeProcessedVideoPlugin", "IntegrationTestPlugin",
             "PermissionHandlerPlugin", "SharedPreferencesPlugin",
             "URLLauncherPlugin"},
        )

    def test_all_generated_plugins_have_one_explicit_registration_path(self):
        generated = RUNNER / "GeneratedPluginRegistrant.m"
        if not generated.exists():
            self.skipTest("Run flutter pub get to generate the plugin catalog")
        expected = set(re.findall(
            r"\[(\w+) registerWithRegistrar:", generated.read_text()
        ))
        registered = re.findall(r"REGISTER_PLUGIN\((\w+)\);", self.source)
        self.assertEqual(expected, set(registered))
        self.assertEqual(len(registered), len(set(registered)))

    def test_activation_is_idempotent_per_engine(self):
        self.assertIn("[registry hasPlugin:key]", self.source)


if __name__ == "__main__":
    unittest.main()

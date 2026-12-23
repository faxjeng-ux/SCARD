import base64
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch
import hashlib
import android_signing as signing


class ReleaseSigningTests(unittest.TestCase):
    def test_kotlin_preserves_plugins_and_app_id(self):
        source = 'plugins { id("com.android.application") }\nandroid { applicationId = "com.swicovp.s_card"\nsigningConfig = signingConfigs.getByName("debug")\n}'
        result = signing.configure_gradle(source, True)
        self.assertTrue(result.startswith("plugins {"))
        self.assertIn('applicationId = "com.swicovp.s_card"', result)
        self.assertNotIn('getByName("debug")', result)
        self.assertIn('getByName("swicoRelease")', result)

    def test_groovy_replaces_debug(self):
        result = signing.configure_gradle("android { signingConfig signingConfigs.debug }", False)
        self.assertNotIn("signingConfigs.debug", result)
        self.assertIn("signingConfigs.swicoRelease", result)

    def test_unknown_or_repeated_template_fails(self):
        for source in ("android {}", 'signingConfig = signingConfigs.getByName("debug")\n' * 2, signing.MARKER):
            with self.assertRaises(ValueError):
                signing.configure_gradle(source, True)

    def test_every_secret_is_required(self):
        env = dict.fromkeys(signing.SECRET_NAMES, "fixture")
        for name in signing.SECRET_NAMES:
            with self.subTest(name=name), tempfile.TemporaryDirectory() as directory:
                missing = env.copy()
                missing.pop(name)
                with self.assertRaisesRegex(ValueError, name):
                    signing.prepare(Path(directory), missing)
                self.assertEqual(list(Path(directory).iterdir()), [])

    def test_invalid_base64_does_not_write_files(self):
        with tempfile.TemporaryDirectory() as directory:
            with self.assertRaisesRegex(ValueError, "Base64"):
                signing.prepare(Path(directory), dict.fromkeys(signing.SECRET_NAMES, "!invalid!"))
            self.assertEqual(list(Path(directory).iterdir()), [])

    def test_passwords_never_embedded_and_key_not_overwritten(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            app = root / "android/app"
            app.mkdir(parents=True)
            gradle = app / "build.gradle.kts"
            source = 'signingConfig = signingConfigs.getByName("debug")'
            gradle.write_text(source)
            env = dict.fromkeys(signing.SECRET_NAMES, 'fixture:"secret\\with=unicode密碼')
            env["ANDROID_KEYSTORE_BASE64"] = base64.b64encode(b"TEST ONLY").decode()
            signing.prepare(root, env)
            self.assertNotIn(env["ANDROID_KEY_PASSWORD"], gradle.read_text())
            self.assertFalse((root / "android/key.properties").exists())
            self.assertEqual((app / "swico-release.jks").read_bytes(), b"TEST ONLY")
            gradle.write_text(source)
            with self.assertRaises(FileExistsError):
                signing.prepare(root, env)
            self.assertEqual(gradle.read_text(), source)

    def test_verification_rejects_other_or_multiple_signers(self):
        digest = hashlib.sha256(b"certificate fixture").hexdigest()
        with tempfile.TemporaryDirectory() as directory, patch.dict(signing.os.environ, {"ANDROID_KEY_ALIAS":"test"}):
            root = Path(directory)
            target = root / "build/app/outputs/flutter-apk"
            target.mkdir(parents=True)
            for output in (
                b"Signer #1 certificate SHA-256 digest: 0000",
                (f"Signer #1 certificate SHA-256 digest: {digest}\nSigner #2 certificate SHA-256 digest: {digest}").encode(),
            ):
                with patch.object(signing, "checked", side_effect=[b"certificate fixture", output]):
                    with self.assertRaises(ValueError):
                        signing.verify(root, "apksigner")
            self.assertFalse((target / "signing-verification.txt").exists())
            with patch.object(signing, "checked", side_effect=[
                b"certificate fixture", f"Signer #1 certificate SHA-256 digest: {digest}".encode()
            ]):
                signing.verify(root, "apksigner")
            self.assertTrue((target / "signing-verification.txt").exists())
            with patch.object(signing, "checked", side_effect=[
                b"certificate fixture",
                f"V2 Signer: certificate SHA-256 digest: {digest}\nV3 Signer: certificate SHA-256 digest: {digest}".encode()
            ]):
                signing.verify(root, "apksigner")


if __name__ == "__main__":
    unittest.main()

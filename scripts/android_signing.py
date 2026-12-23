"""Configure and verify release signing without writing passwords to disk."""
import argparse
import base64
import binascii
import hashlib
import os
from pathlib import Path
import re
import subprocess
import sys

MARKER = "// S-CARD fixed release signing"
SECRET_NAMES = (
    "ANDROID_KEYSTORE_BASE64", "ANDROID_KEYSTORE_PASSWORD",
    "ANDROID_KEY_ALIAS", "ANDROID_KEY_PASSWORD",
)


def configure_gradle(source, kotlin):
    if MARKER in source:
        raise ValueError("Signing already configured; regenerate the Android template.")
    pattern = (r'signingConfig\s*=\s*signingConfigs\.getByName\("debug"\)'
               if kotlin else r"signingConfig\s*(?:=\s*)?signingConfigs\.debug")
    if len(re.findall(pattern, source)) != 1:
        raise ValueError("Unexpected Gradle signing template; review before building.")
    source = re.sub(pattern, "// Release signing configured below.", source)
    if kotlin:
        block = '''
android {
    signingConfigs {
        create("swicoRelease") {
            storeFile = file("swico-release.jks")
            storePassword = requireNotNull(System.getenv("ANDROID_KEYSTORE_PASSWORD"))
            keyAlias = requireNotNull(System.getenv("ANDROID_KEY_ALIAS"))
            keyPassword = requireNotNull(System.getenv("ANDROID_KEY_PASSWORD"))
        }
    }
    buildTypes {
        getByName("release") {
            signingConfig = signingConfigs.getByName("swicoRelease")
            isMinifyEnabled = false
            isShrinkResources = false
        }
    }
}
'''
    else:
        block = '''
android {
    signingConfigs {
        swicoRelease {
            storeFile file("swico-release.jks")
            storePassword System.getenv("ANDROID_KEYSTORE_PASSWORD")
            keyAlias System.getenv("ANDROID_KEY_ALIAS")
            keyPassword System.getenv("ANDROID_KEY_PASSWORD")
        }
    }
    buildTypes {
        release {
            signingConfig signingConfigs.swicoRelease
            minifyEnabled false
            shrinkResources false
        }
    }
}
'''
    return source + "\n" + MARKER + "\n" + block


def prepare(root, env):
    missing = [name for name in SECRET_NAMES if not env.get(name)]
    if missing:
        raise ValueError("Missing required signing secrets: " + ", ".join(missing))
    try:
        encoded = "".join(env["ANDROID_KEYSTORE_BASE64"].split())
        key = base64.b64decode(encoded, validate=True)
    except (ValueError, binascii.Error):
        raise ValueError("Keystore secret is not valid Base64.") from None
    if not key:
        raise ValueError("Keystore is empty.")
    candidates = [root / "android/app" / name for name in
                  ("build.gradle.kts", "build.gradle")]
    candidates = [path for path in candidates if path.is_file()]
    if len(candidates) != 1:
        raise ValueError("Expected exactly one Android app Gradle file.")
    gradle = candidates[0]
    patched = configure_gradle(gradle.read_text(encoding="utf-8"), gradle.suffix == ".kts")
    target = gradle.parent / "swico-release.jks"
    # Refuse to overwrite any existing signing material.
    descriptor = os.open(target, os.O_WRONLY | os.O_CREAT | os.O_EXCL, 0o600)
    with os.fdopen(descriptor, "wb") as stream:
        stream.write(key)
    gradle.write_text(patched, encoding="utf-8")


def checked(command, label):
    result = subprocess.run(command, capture_output=True, check=False)
    if result.returncode:
        # Do not forward subprocess output that might include sensitive values.
        raise ValueError(label + " failed; no APK will be published.")
    return result.stdout


def verify(root, signer):
    apk = root / "build/app/outputs/flutter-apk/app-release.apk"
    certificate = checked([
        "keytool", "-exportcert", "-keystore", str(root / "android/app/swico-release.jks"),
        "-storepass:env", "ANDROID_KEYSTORE_PASSWORD",
        "-alias", os.environ["ANDROID_KEY_ALIAS"],
    ], "Release certificate export")
    expected = hashlib.sha256(certificate).hexdigest()
    output = checked([signer, "verify", "--verbose", "--print-certs", str(apk)],
                     "APK signature verification").decode("utf-8", errors="replace")
    # Recent SDK tools label scheme-specific certificates "V2 Signer:".
    digests = re.findall(
        r"^(?:Signer #\d+|V[123](?:\.\d+)? Signer):? certificate SHA-256 digest:\s*([0-9a-fA-F]+)\s*$",
        output, re.M,
    )
    extra_signers = any(int(n) != 1 for n in re.findall(r"Signer #(\d+)", output))
    if not digests or extra_signers or any(digest.lower() != expected for digest in digests):
        print("Expected public certificate SHA-256: " + expected)
        for line in output.splitlines():
            if "certificate SHA-256 digest:" in line:
                print(line)
        raise ValueError("APK signer does not match the configured release certificate.")
    (apk.parent / "signing-verification.txt").write_text(
        "APK signature verified; signer matches the configured release keystore.\n"
        f"Certificate SHA-256: {expected}\n", encoding="utf-8")
    print("APK signature verified and matches the configured release certificate.")


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("action", choices=["prepare", "verify"])
    parser.add_argument("--apksigner")
    args = parser.parse_args()
    try:
        if args.action == "prepare":
            prepare(Path.cwd(), os.environ)
            print("Fixed release signing configured. Debug fallback is disabled.")
        elif args.apksigner:
            verify(Path.cwd(), args.apksigner)
        else:
            raise ValueError("--apksigner is required.")
    except (ValueError, OSError, KeyError) as error:
        print("::error::" + str(error), file=sys.stderr)
        sys.exit(1)

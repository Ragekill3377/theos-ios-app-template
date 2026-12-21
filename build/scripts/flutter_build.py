#!/usr/bin/env python3
"""Flutter iOS AOT build pipeline for Linux hosts.

This script replaces `flutter build ios` on systems without Xcode:
  1. flutter pub get
  2. frontend_server (AOT kernel) -> app.dill
  3. gen_snapshot (Linux AOT compiler) -> App.framework/App (Mach-O arm64 dylib)
  4. flutter_assets: assets, MaterialIcons, AssetManifest.bin, FontManifest.json, shaders
  5. App.framework + Flutter.framework staging for Theos and IPA packaging

It relies on the pinned Flutter engine artifacts and xcross_gen_snapshot prebuilt
AOT compiler, both cached outside the repository.
"""
import hashlib
import json
import os
import plistlib
import re
import shutil
import struct
import subprocess
import sys
import zipfile
from pathlib import Path

import yaml

ROOT = Path(__file__).resolve().parents[2]
APP_DIR = ROOT / "app"
BUILD_DIR = ROOT / "build" / "flutter"
ASSETS_DIR = BUILD_DIR / "App.framework" / "flutter_assets"
FRAMEWORKS_DIR = BUILD_DIR / "Frameworks"
CACHE_ROOT = Path(os.environ.get("CACHE_ROOT") or Path.home() / ".cache" / "theos-ios-template")
FLUTTER_SDK = Path(os.environ.get("FLUTTER_SDK") or "")
HIKARI_BIN = Path(os.environ.get("HIKARI_BIN") or os.environ.get("HIKARI_BIN_DIR") or "")
ENGINE_HASH = os.environ.get("FLUTTER_ENGINE_HASH", "95122026668d749d712dbdb069255e7385e5029f")
GEN_SNAPSHOT_VERSION = os.environ.get("GEN_SNAPSHOT_VERSION", "3.50.3")
FLUTTER_VERSION = os.environ.get("FLUTTER_VERSION", "3.50.3")
BUILD_MODE = os.environ.get("BUILD_MODE", "release")

APP_NAME = os.environ.get("APP_NAME", "AppTemplate")
DISPLAY_NAME = os.environ.get("DISPLAY_NAME", "App Template")
BUNDLE_ID = os.environ.get("BUNDLE_ID", "com.example.apptemplate")
APP_VERSION = os.environ.get("APP_VERSION", "1.0.0")
BUILD_NUMBER = os.environ.get("BUILD_NUMBER", "1")
DEPLOYMENT_TARGET = os.environ.get("DEPLOYMENT_TARGET", "15.0")


def say(message: str) -> None:
    print(f"==> {message}", flush=True)


def fail(message: str) -> "None":
    print(f"error: {message}", file=sys.stderr, flush=True)
    sys.exit(1)


def run(command, cwd=None, env=None, capture=False):
    display = " ".join(str(part) for part in command)
    print(f"    $ {display}", flush=True)
    try:
        result = subprocess.run(
            [str(part) for part in command],
            cwd=str(cwd) if cwd else None,
            env=env,
            check=not capture,
            text=True,
            stdout=subprocess.PIPE if capture else None,
            stderr=subprocess.STDOUT if capture else None,
        )
    except subprocess.CalledProcessError as error:
        fail(f"Command failed with exit code {error.returncode}: {display}")
    if capture and result.returncode != 0:
        print(result.stdout, file=sys.stderr)
        fail(f"Command failed with exit code {result.returncode}: {display}")
    return result.stdout if capture else None


def sha256_file(path: Path) -> str:
    digest = hashlib.sha256()
    with open(path, "rb") as handle:
        for block in iter(lambda: handle.read(1 << 20), b""):
            digest.update(block)
    return digest.hexdigest()


def require_paths() -> None:
    if not FLUTTER_SDK or not (FLUTTER_SDK / "bin" / "flutter").exists():
        fail("Flutter SDK not found. Set FLUTTER_ROOT or install Flutter, then run: make setup")
    if not HIKARI_BIN or not (HIKARI_BIN / "ld64.lld").exists():
        fail("Hikari toolchain not found. Run: make setup")
    for path in [
        FLUTTER_SDK / "bin" / "cache" / "dart-sdk" / "bin" / "dartaotruntime",
        FLUTTER_SDK / "bin" / "cache" / "dart-sdk" / "bin" / "snapshots" / "frontend_server_aot.dart.snapshot",
        FLUTTER_SDK / "bin" / "cache" / "artifacts" / "engine" / "common" / "flutter_patched_sdk_product",
    ]:
        if not path.exists():
            fail(f"Required Flutter tool is missing: {path}")


def engine_cache() -> Path:
    return CACHE_ROOT / "flutter-engine" / ENGINE_HASH / "ios-release"


def gen_snapshot_path() -> Path:
    return CACHE_ROOT / "gen_snapshot" / GEN_SNAPSHOT_VERSION / "gen_snapshot"


def verify_cached_tools() -> None:
    framework = engine_cache() / "Flutter.xcframework" / "ios-arm64" / "Flutter.framework"
    if not (framework / "Flutter").exists():
        fail(f"Flutter engine artifacts missing at {engine_cache()}. Run: make setup")
    info = plistlib.loads((framework / "Info.plist").read_bytes())
    if info.get("FlutterEngine") != ENGINE_HASH:
        fail(
            f"Cached Flutter.framework engine {info.get('FlutterEngine')} does not match "
            f"SDK engine {ENGINE_HASH}. Run: make setup"
        )
    compiler = gen_snapshot_path()
    if not compiler.exists():
        fail(f"Android-free AOT compiler missing at {compiler}. Run: make setup")
    compiler.chmod(compiler.stat().st_mode | 0o111)
    version = run([compiler, "--version"], capture=True) or ""
    if "gen_snapshot" not in version.lower() and "dart" not in version.lower():
        print(f"    gen_snapshot version output: {version.strip()[:120]}")


def flutter_pub_get() -> None:
    say("Resolving Dart dependencies")
    env = os.environ.copy()
    env["PATH"] = f"{FLUTTER_SDK / 'bin'}{os.pathsep}{env.get('PATH', '')}"
    run([FLUTTER_SDK / "bin" / "flutter", "pub", "get"], cwd=APP_DIR, env=env)


def read_pubspec() -> dict:
    with open(APP_DIR / "pubspec.yaml", "r", encoding="utf-8") as handle:
        return yaml.safe_load(handle) or {}


def compile_kernel(pubspec: dict) -> Path:
    say("Compiling Dart to an AOT kernel")
    output = BUILD_DIR / "app.dill"
    depfile = BUILD_DIR / "kernel_snapshot.d"
    recorded = BUILD_DIR / "recorded_uses.json"
    defines = {
        "AT_APP_NAME": APP_NAME,
        "AT_DISPLAY_NAME": DISPLAY_NAME,
        "AT_BUNDLE_ID": BUNDLE_ID,
        "AT_VERSION": APP_VERSION,
        "AT_BUILD_NUMBER": BUILD_NUMBER,
        "AT_DEPLOYMENT_TARGET": DEPLOYMENT_TARGET,
        "AT_FLUTTER_VERSION": FLUTTER_VERSION,
        "AT_BUILD_MODE": BUILD_MODE,
    }
    args = [
        FLUTTER_SDK / "bin" / "cache" / "dart-sdk" / "bin" / "dartaotruntime",
        FLUTTER_SDK / "bin" / "cache" / "dart-sdk" / "bin" / "snapshots" / "frontend_server_aot.dart.snapshot",
        "--sdk-root",
        str(FLUTTER_SDK / "bin" / "cache" / "artifacts" / "engine" / "common" / "flutter_patched_sdk_product") + os.sep,
        "--target=flutter",
        "--aot",
        "--tfa",
        "--target-os",
        "ios",
        "-Ddart.vm.profile=false",
        "-Ddart.vm.product=true",
        f"--recorded-uses={recorded}",
        "--packages",
        str(APP_DIR / ".dart_tool" / "package_config.json"),
        "--output-dill",
        str(output),
        "--depfile",
        str(depfile),
        "--verbosity=error",
        "--no-print-incremental-dependencies",
    ]
    for key, value in defines.items():
        args.append(f"-D{key}={value}")
    args.append(str(APP_DIR / "lib" / "main.dart"))
    run(args, cwd=APP_DIR)
    if not output.exists() or output.stat().st_size == 0:
        fail("frontend_server did not produce app.dill")
    return output


def compile_aot(app_dill: Path) -> None:
    say(f"Compiling Dart AOT snapshot (gen_snapshot, {BUILD_MODE})")
    app_framework = BUILD_DIR / "App.framework"
    binary = app_framework / "App"
    args = [
        gen_snapshot_path(),
        "--deterministic",
        "--snapshot_kind=app-aot-macho-dylib",
        f"--macho={binary}",
        f"--macho-object={BUILD_DIR / 'app.o'}",
        f"--macho-min-os-version={DEPLOYMENT_TARGET}",
        "--macho-rpath=@executable_path/Frameworks,@loader_path/Frameworks",
        "--macho-install-name=@rpath/App.framework/App",
        str(app_dill),
    ]
    run(args, cwd=BUILD_DIR)
    if not binary.exists():
        fail("gen_snapshot did not produce App.framework/App")
    binary.chmod(binary.stat().st_mode | 0o755)
    strip = HIKARI_BIN / "llvm-strip"
    if strip.exists():
        run([strip, "-x", binary, "-o", binary])


def find_variant_dpr(path: Path) -> float | None:
    parent = path.parent.name
    match = re.fullmatch(r"(\d+(?:\.\d*)?)x", parent)
    return float(match.group(1)) if match else None


def asset_key_for(path: Path) -> str:
    relative = path.relative_to(APP_DIR).as_posix()
    parts = relative.split("/")
    if len(parts) >= 2 and re.fullmatch(r"(\d+(?:\.\d*)?)x", parts[-2]):
        del parts[-2]
    return "/".join(parts)


def collect_assets(pubspec: dict) -> dict[str, list[tuple[str, float | None]]]:
    flutter = pubspec.get("flutter") or {}
    manifest: dict[str, list[tuple[str, float | None]]] = {}
    for entry in flutter.get("assets") or []:
        if not isinstance(entry, str):
            continue
        source = APP_DIR / entry
        if source.is_dir():
            files = sorted(p for p in source.rglob("*") if p.is_file())
        elif source.is_file():
            files = [source]
        else:
            fail(f"pubspec.yaml asset not found: {entry}")
        for file in files:
            relative = file.relative_to(APP_DIR).as_posix()
            key = asset_key_for(file)
            dpr = find_variant_dpr(file)
            manifest.setdefault(key, []).append((relative, dpr))
    return manifest


def parse_fonts(pubspec: dict) -> list[dict]:
    flutter = pubspec.get("flutter") or {}
    fonts = []
    if flutter.get("uses-material-design"):
        fonts.append(
            {
                "family": "MaterialIcons",
                "fonts": [{"asset": "fonts/MaterialIcons-Regular.otf"}],
            }
        )
    for family in flutter.get("fonts") or []:
        name = family.get("family")
        entries = []
        for font in family.get("fonts") or []:
            item = {"asset": font["asset"]}
            if "weight" in font:
                item["weight"] = int(font["weight"])
            if "style" in font:
                item["style"] = str(font["style"])
            entries.append(item)
        if name:
            fonts.append({"family": str(name), "fonts": entries})
    return fonts


def message_encode(value) -> bytes:
    """Encode a value with Flutter's StandardMessageCodec wire format."""
    if value is None:
        return b"\x00"
    if value is True:
        return b"\x01"
    if value is False:
        return b"\x02"
    if isinstance(value, int):
        if -(2**31) <= value <= 2**31 - 1:
            return b"\x03" + struct.pack("<i", value)
        return b"\x04" + struct.pack("<q", value)
    if isinstance(value, float):
        return b"\x05" + struct.pack("<d", value)
    if isinstance(value, str):
        data = value.encode("utf-8")
        return b"\x06" + struct.pack("<I", len(data)) + data
    if isinstance(value, (bytes, bytearray)):
        return b"\x07" + struct.pack("<I", len(value)) + bytes(value)
    if isinstance(value, list):
        return b"\x0b" + struct.pack("<I", len(value)) + b"".join(message_encode(item) for item in value)
    if isinstance(value, dict):
        body = struct.pack("<I", len(value))
        for key, item in value.items():
            body += message_encode(key) + message_encode(item)
        return b"\x0c" + body
    raise TypeError(f"Unsupported value for StandardMessageCodec: {type(value)!r}")


def compile_shaders(asset_manifest: dict[str, list[tuple[str, float | None]]]) -> None:
    impellerc = FLUTTER_SDK / "bin" / "cache" / "artifacts" / "engine" / "linux-x64" / "impellerc"
    shader_lib = impellerc.parent / "shader_lib"
    if not impellerc.exists():
        fail(f"impellerc not found at {impellerc}. Run: flutter precache --linux")
    framework_root = FLUTTER_SDK / "packages" / "flutter" / "lib" / "src"
    candidates = {
        "shaders/ink_sparkle.frag": [framework_root / "material" / "shaders" / "ink_sparkle.frag"],
        "shaders/stretch_effect.frag": [
            framework_root / "widgets" / "shaders" / "stretch_effect.frag",
            framework_root / "material" / "shaders" / "stretch_effect.frag",
        ],
    }
    for key, paths in candidates.items():
        source = next((p for p in paths if p.exists()), None)
        if source is None:
            continue
        output = ASSETS_DIR / key
        output.parent.mkdir(parents=True, exist_ok=True)
        run(
            [
                impellerc,
                "--runtime-stage-metal",
                "--iplr",
                f"--sl={output}",
                f"--spirv={output}.spirv",
                f"--input={source}",
                "--input-type=frag",
                f"--include={source.parent}",
                f"--include={shader_lib}",
            ]
        )
        if output.exists():
            asset_manifest.setdefault(key, []).append((key, None))
        else:
            fail(f"impellerc did not produce {output}")


def copy_shader_inputs() -> None:
    pass


def bundle_assets(pubspec: dict) -> None:
    say("Bundling flutter_assets")
    if ASSETS_DIR.exists():
        shutil.rmtree(ASSETS_DIR)
    ASSETS_DIR.mkdir(parents=True, exist_ok=True)

    manifest = collect_assets(pubspec)
    for key, variants in manifest.items():
        for relative, _dpr in variants:
            destination = ASSETS_DIR / relative
            destination.parent.mkdir(parents=True, exist_ok=True)
            shutil.copy2(APP_DIR / relative, destination)

    fonts = parse_fonts(pubspec)
    if pubspec.get("flutter", {}).get("uses-material-design"):
        material_font = FLUTTER_SDK / "bin" / "cache" / "artifacts" / "material_fonts" / "MaterialIcons-Regular.otf"
        if not material_font.exists():
            fail(f"MaterialIcons font missing at {material_font}")
        destination = ASSETS_DIR / "fonts" / "MaterialIcons-Regular.otf"
        destination.parent.mkdir(parents=True, exist_ok=True)
        shutil.copy2(material_font, destination)
    for family in fonts:
        if family["family"] == "MaterialIcons":
            continue
        for font in family["fonts"]:
            source = APP_DIR / font["asset"]
            if not source.exists():
                fail(f"pubspec.yaml font not found: {font['asset']}")
            destination = ASSETS_DIR / font["asset"]
            destination.parent.mkdir(parents=True, exist_ok=True)
            shutil.copy2(source, destination)

    compile_shaders(manifest)

    manifest_values = {}
    for key in sorted(manifest):
        variants = []
        for relative, dpr in manifest[key]:
            item = {"asset": relative}
            if dpr is not None:
                item["dpr"] = dpr
            variants.append(item)
        manifest_values[key] = variants
    (ASSETS_DIR / "AssetManifest.bin").write_bytes(message_encode(manifest_values))
    (ASSETS_DIR / "FontManifest.json").write_text(json.dumps(fonts, separators=(",", ":")), encoding="utf-8")

    # A minimal compressed license notice keeps LicensePage functional.
    notices = "App Template\n\nThis application is built with Flutter and a native C/C++/Objective-C++ core.\n"
    import zlib

    (ASSETS_DIR / "NOTICES.Z").write_bytes(zlib.compress(notices.encode("utf-8")))


def write_plists() -> None:
    say("Writing Info.plist files")
    info_template = (ROOT / "platform" / "ios" / "Resources" / "Info.plist.in").read_text(encoding="utf-8")
    replacements = {
        "@APP_NAME@": APP_NAME,
        "@DISPLAY_NAME@": DISPLAY_NAME,
        "@BUNDLE_ID@": BUNDLE_ID,
        "@APP_VERSION@": APP_VERSION,
        "@BUILD_NUMBER@": BUILD_NUMBER,
        "@DEPLOYMENT_TARGET@": DEPLOYMENT_TARGET,
    }
    for key, value in replacements.items():
        info_template = info_template.replace(key, value)
    (BUILD_DIR / "Info.plist").write_text(info_template, encoding="utf-8")
    (BUILD_DIR / "PkgInfo").write_text("APPL????", encoding="utf-8")

    app_framework_plist = (ROOT / "platform" / "ios" / "Resources" / "AppFrameworkInfo.plist").read_text(encoding="utf-8")
    app_framework_plist = app_framework_plist.replace("@DEPLOYMENT_TARGET@", DEPLOYMENT_TARGET)
    (BUILD_DIR / "App.framework" / "Info.plist").write_text(app_framework_plist, encoding="utf-8")

    framework_src = engine_cache() / "Flutter.xcframework" / "ios-arm64" / "Flutter.framework"
    shutil.rmtree(FRAMEWORKS_DIR, ignore_errors=True)
    FRAMEWORKS_DIR.mkdir(parents=True, exist_ok=True)
    shutil.copytree(framework_src, FRAMEWORKS_DIR / "Flutter.framework")
    shutil.copytree(BUILD_DIR / "App.framework", FRAMEWORKS_DIR / "App.framework")


def main() -> None:
    require_paths()
    verify_cached_tools()
    BUILD_DIR.mkdir(parents=True, exist_ok=True)
    flutter_pub_get()
    pubspec = read_pubspec()
    version = str(pubspec.get("version", ""))
    if version and not version.startswith(f"{APP_VERSION}+{BUILD_NUMBER}"):
        print(
            f"warning: pubspec version '{version}' differs from config/app.mk "
            f"'{APP_VERSION}+{BUILD_NUMBER}'; config/app.mk is used for the bundle.",
            file=sys.stderr,
        )
    app_dill = compile_kernel(pubspec)
    bundle_assets(pubspec)
    compile_aot(app_dill)
    write_plists()
    digest = sha256_file(BUILD_DIR / "App.framework" / "App")
    say(f"Flutter outputs ready in {BUILD_DIR} (App sha256 {digest[:16]}…)")


if __name__ == "__main__":
    main()

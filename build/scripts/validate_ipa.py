#!/usr/bin/env python3
"""Validates an iOS IPA: bundle layout, Info.plist, Mach-O headers and load commands."""
import os
import plistlib
import struct
import sys
import zipfile
from pathlib import Path

MH_MAGIC_64 = 0xFEEDFACF
FAT_MAGIC = 0xCAFEBABE
FAT_CIGAM = 0xBEBAFECA
CPU_TYPE_ARM64 = 0x0100000C
MH_EXECUTE = 2
MH_DYLIB = 6
LC_LOAD_DYLIB = 0x0C
LC_LOAD_WEAK_DYLIB = 0x80000018
LC_RPATH = 0x8000001C
LC_CODE_SIGNATURE = 0x1D
LC_BUILD_VERSION = 0x32
PLATFORM_IOS = 2


class Validator:
    def __init__(self):
        self.errors = []
        self.checks = []

    def check(self, condition, message):
        if condition:
            self.checks.append(message)
        else:
            self.errors.append(message)
        return condition


def inspect_macho(data, expect_type, label, validator):
    if data[:4] == b"\x7fELF":
        validator.check(False, f"{label}: ELF binary found (not a Mach-O iOS executable)")
        return False
    if len(data) < 32:
        validator.check(False, f"{label}: file is too small to be Mach-O")
        return False
    magic_le = struct.unpack_from("<I", data, 0)[0]
    magic_be = struct.unpack_from(">I", data, 0)[0]
    if magic_be in (FAT_MAGIC, FAT_CIGAM):
        # Fat binary: inspect the first arm64 slice.
        nfat = struct.unpack_from(">I", data, 4)[0]
        slice_ok = False
        for index in range(nfat):
            cputype, cpusubtype, offset, size, align = struct.unpack_from(">IIIII", data, 8 + index * 20)
            if cputype == CPU_TYPE_ARM64 and offset + size <= len(data):
                slice_ok = True
                data = data[offset:offset + size]
                break
        if not validator.check(slice_ok, f"{label}: fat binary has an arm64 slice"):
            return False
    if magic_le != MH_MAGIC_64:
        validator.check(False, f"{label}: not a 64-bit Mach-O binary (magic 0x{magic_le:08x})")
        return False
    magic, cputype, cpusubtype, filetype, ncmds, sizeofcmds, flags, reserved = struct.unpack_from("<IIIIIIII", data, 0)
    ok = True
    ok &= validator.check(cputype == CPU_TYPE_ARM64, f"{label}: Mach-O cputype is ARM64")
    ok &= validator.check(filetype == expect_type, f"{label}: Mach-O filetype is {'MH_EXECUTE' if expect_type == MH_EXECUTE else 'MH_DYLIB'}")
    offset = 32
    end = min(len(data), 32 + sizeofcmds)
    dylibs = []
    rpaths = []
    build_platform = None
    has_code_signature = False
    for _ in range(ncmds):
        if offset + 8 > end:
            validator.check(False, f"{label}: truncated load commands")
            return False
        cmd, cmdsize = struct.unpack_from("<II", data, offset)
        if cmdsize < 8 or offset + cmdsize > end:
            validator.check(False, f"{label}: invalid load command size")
            return False
        if cmd in (LC_LOAD_DYLIB, LC_LOAD_WEAK_DYLIB):
            name_offset = struct.unpack_from("<I", data, offset + 8)[0]
            raw = data[offset + name_offset:offset + cmdsize]
            name = raw.split(b"\x00", 1)[0].decode("utf-8", "replace")
            dylibs.append(name)
        elif cmd == LC_RPATH:
            path_offset = struct.unpack_from("<I", data, offset + 8)[0]
            raw = data[offset + path_offset:offset + cmdsize]
            rpaths.append(raw.split(b"\x00", 1)[0].decode("utf-8", "replace"))
        elif cmd == LC_BUILD_VERSION:
            platform = struct.unpack_from("<I", data, offset + 8)[0]
            build_platform = platform
        elif cmd == LC_CODE_SIGNATURE:
            has_code_signature = True
        offset += cmdsize
    validator.check(build_platform == PLATFORM_IOS, f"{label}: LC_BUILD_VERSION platform is iOS")
    if expect_type == MH_EXECUTE:
        validator.check(
            any(name.endswith("Flutter.framework/Flutter") for name in dylibs),
            f"{label}: links Flutter.framework",
        )
        validator.check(
            any("@executable_path/Frameworks" in path for path in rpaths),
            f"{label}: has @executable_path/Frameworks rpath",
        )
    if expect_type == MH_DYLIB and label.endswith("App.framework/App"):
        validator.check(any(rpath.startswith("@executable_path/Frameworks") for rpath in rpaths),
                        f"{label}: has @executable_path/Frameworks rpath")
    validator.checks.append(f"{label}: {'ad-hoc signed' if has_code_signature else 'unsigned'} (signature command present: {has_code_signature})")
    return ok


def main():
    if len(sys.argv) < 2:
        print("Usage: validate_ipa.py <ipa-or-directory>", file=sys.stderr)
        return 2
    target = Path(sys.argv[1])
    if target.is_dir():
        ipas = sorted(target.glob("*.ipa"), key=lambda p: p.stat().st_mtime, reverse=True)
        if not ipas:
            print(f"error: no IPA files in {target}", file=sys.stderr)
            return 1
        target = ipas[0]
    if not target.is_file():
        print(f"error: IPA not found: {target}", file=sys.stderr)
        return 1

    validator = Validator()
    app_name = os.environ.get("APP_NAME", "AppTemplate")
    bundle_id = os.environ.get("BUNDLE_ID", "com.example.apptemplate")
    version = os.environ.get("APP_VERSION", "1.0.0")
    build_number = os.environ.get("BUILD_NUMBER", "1")

    print(f"Validating {target} ({target.stat().st_size} bytes)")
    with zipfile.ZipFile(target) as archive:
        names = archive.namelist()
        app_dirs = sorted({name.split("/")[1] for name in names if name.startswith("Payload/") and name.count("/") >= 2 and name.split("/")[1].endswith(".app")})
        validator.check(len(app_dirs) == 1, f"IPA contains exactly one Payload/*.app (found {app_dirs})")
        validator.check(all(name.startswith("Payload/") for name in names), "all IPA entries live under Payload/")
        if not app_dirs:
            report(validator)
            return 1
        app = app_dirs[0].removesuffix(".app")
        prefix = f"Payload/{app}.app/"
        entry_names = set(names)
        required = [
            "Info.plist",
            "PkgInfo",
            app,
            "Frameworks/Flutter.framework/Flutter",
            "Frameworks/Flutter.framework/Info.plist",
            "Frameworks/App.framework/App",
            "Frameworks/App.framework/Info.plist",
            "Frameworks/App.framework/flutter_assets/AssetManifest.bin",
            "Frameworks/App.framework/flutter_assets/FontManifest.json",
            "Frameworks/App.framework/flutter_assets/fonts/MaterialIcons-Regular.otf",
            "Frameworks/App.framework/flutter_assets/assets/data/sample_document.json",
        ]
        for item in required:
            validator.check(prefix + item in entry_names, f"bundle contains {item}")
        sample_asset = prefix + "Frameworks/App.framework/flutter_assets/assets/data/sample_document.json"
        validator.check(
            prefix + "Frameworks/App.framework/flutter_assets/shaders/ink_sparkle.frag" in entry_names,
            "bundle contains compiled Material shader",
        )

        info_path = prefix + "Info.plist"
        if info_path in entry_names:
            info = plistlib.loads(archive.read(info_path))
            validator.check(info.get("CFBundleExecutable") == app, f"Info.plist CFBundleExecutable matches {app}")
            validator.check(info.get("CFBundleIdentifier") == bundle_id, f"Info.plist CFBundleIdentifier is {bundle_id}")
            validator.check(info.get("CFBundleShortVersionString") == version, f"Info.plist CFBundleShortVersionString is {version}")
            validator.check(info.get("CFBundleVersion") == build_number, f"Info.plist CFBundleVersion is {build_number}")
            validator.check(info.get("MinimumOSVersion") == os.environ.get("DEPLOYMENT_TARGET", "15.0"), "Info.plist MinimumOSVersion matches config")
            validator.check(info.get("CFBundlePackageType") == "APPL", "Info.plist CFBundlePackageType is APPL")
            validator.check(("UILaunchScreen" in info) or ("UILaunchStoryboardName" in info), "Info.plist provides a launch screen")
            validator.checks.append(f"Info.plist: {info.get('CFBundleDisplayName')} {info.get('CFBundleShortVersionString')} ({info.get('CFBundleVersion')}), iOS >= {info.get('MinimumOSVersion')}")

        app_info_path = prefix + "Frameworks/App.framework/Info.plist"
        if app_info_path in entry_names:
            app_info = plistlib.loads(archive.read(app_info_path))
            validator.check(app_info.get("CFBundleExecutable") == "App", "App.framework Info.plist declares executable App")
            validator.check(app_info.get("CFBundlePackageType") == "FMWK", "App.framework Info.plist package type is FMWK")

        if prefix + app in entry_names:
            inspect_macho(archive.read(prefix + app), MH_EXECUTE, f"{app} executable", validator)
        if prefix + "Frameworks/Flutter.framework/Flutter" in entry_names:
            inspect_macho(archive.read(prefix + "Frameworks/Flutter.framework/Flutter"), MH_DYLIB, "Flutter.framework/Flutter", validator)
        if prefix + "Frameworks/App.framework/App" in entry_names:
            inspect_macho(archive.read(prefix + "Frameworks/App.framework/App"), MH_DYLIB, "App.framework/App", validator)
        if sample_asset in entry_names:
            validator.check(archive.read(sample_asset).startswith(b"{"), "sample JSON asset is present and readable")

    return report(validator)


def report(validator):
    for check in validator.checks:
        print(f"  OK   {check}")
    for error in validator.errors:
        print(f"  FAIL {error}", file=sys.stderr)
    if validator.errors:
        print(f"Validation failed with {len(validator.errors)} error(s).", file=sys.stderr)
        return 1
    print(f"IPA validation passed ({len(validator.checks)} checks).")
    return 0


if __name__ == "__main__":
    sys.exit(main())

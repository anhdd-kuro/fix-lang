"""Validate the native version and optionally compare it with GitHub release pages."""

import argparse
import json
import plistlib
import re
import subprocess
import sys
from pathlib import Path


NATIVE = Path(__file__).resolve().parent
STABLE = re.compile(r"(?:0|[1-9][0-9]{0,15})(?:\.(?:0|[1-9][0-9]{0,15})){2}")


def stable_parts(version):
    if STABLE.fullmatch(version):
        parts = tuple(map(int, version.split(".")))
        if max(parts) <= 2**53 - 1:
            return parts
    return None


def package_version(revision=None):
    def read(name):
        if revision:
            return subprocess.check_output(
                ["git", "show", f"{revision}:native/{name}"], cwd=NATIVE
            )
        return (NATIVE / name).read_bytes()

    manifest = read("package.blood").decode("utf-8")
    versions = re.findall(r'^\s*version:\s*"([^"\n]*)"\s*$', manifest, re.MULTILINE)
    if len(versions) != 1 or stable_parts(versions[0]) is None:
        sys.exit("Expected one stable X.Y.Z version with safe integer components in native/package.blood.")
    version = versions[0]
    info = plistlib.loads(read("Info.plist"))
    for key in ("CFBundleVersion", "CFBundleShortVersionString"):
        if info.get(key) != version:
            sys.exit(f"native/Info.plist {key} must match native/package.blood version {version}.")
    return version


def check_newer(candidate, pages):
    if not isinstance(pages, list) or not all(isinstance(page, list) for page in pages):
        sys.exit("Expected paginated release lists from GitHub.")
    latest = None
    for page in pages:
        for release in page:
            tag = release["tag_name"]
            if release["draft"] or release["prerelease"] or not tag.startswith("v"):
                continue
            parts = stable_parts(tag[1:])
            if parts and (latest is None or parts > latest):
                latest = parts
    if latest and stable_parts(candidate) <= latest:
        current = ".".join(map(str, latest))
        sys.exit(f"Package version {candidate} must exceed the latest public stable release {current}.")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--revision", help="read both version files from a Git commit")
    parser.add_argument("--check-newer", action="store_true", help="read gh api --paginate --slurp JSON on stdin")
    args = parser.parse_args()
    version = package_version(args.revision)
    if args.check_newer:
        check_newer(version, json.load(sys.stdin))
    else:
        print(version)

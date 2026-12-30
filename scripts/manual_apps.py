#!/usr/bin/env python3
"""List /Applications bundles not installed by Homebrew, the App Store, Apple, Nix, or built as org.sully.*."""

import json
import plistlib
import subprocess

from collections.abc import Iterator
from dataclasses import dataclass
from pathlib import Path

from rich.console import Console
from rich.table import Table

APPLICATIONS = Path("/Applications")


@dataclass(frozen=True)
class BrewInventory:
    """App paths owned by installed Homebrew casks, including pkg-installed ones."""

    apps: frozenset[Path]

    @classmethod
    def load(cls) -> BrewInventory:
        """Read installed casks from `brew info`."""
        output = subprocess.run(
            ["brew", "info", "--installed", "--cask", "--json=v2"],
            capture_output=True,
            check=True,
            text=True,
        ).stdout

        apps: set[Path] = set()

        for cask in json.loads(output)["casks"]:
            for artifact in cask["artifacts"]:
                if "app" in artifact and "target" in artifact:
                    apps.add(Path(artifact["target"]).resolve())

                for stanza in artifact.get("uninstall", []):
                    pkgutil: str | list[str] = stanza.get("pkgutil", []) if isinstance(stanza, dict) else []

                    for pattern in [pkgutil] if isinstance(pkgutil, str) else pkgutil:
                        apps.update(BrewInventory.pkg_apps(pattern))

        return cls(frozenset(apps))

    @staticmethod
    def pkg_apps(pattern: str) -> Iterator[Path]:
        """Yield top-level app bundles installed by pkg receipts matching a pkgutil regex."""
        for pkg_id in BrewInventory.pkgutil(f"--pkgs={pattern}"):
            info = dict(line.split(": ", 1) for line in BrewInventory.pkgutil("--pkg-info", pkg_id) if ": " in line)
            root = Path(info.get("volume", "/")) / info.get("location", "")

            for file in BrewInventory.pkgutil("--files", pkg_id):
                if file.endswith(".app") and ".app/" not in file:
                    yield (root / file).resolve()

    @staticmethod
    def pkgutil(*args: str) -> list[str]:
        return subprocess.run(["pkgutil", *args], check=False, capture_output=True, text=True).stdout.splitlines()


@dataclass(frozen=True)
class App:
    """An application bundle and the metadata used to decide where it came from."""

    path: Path

    @property
    def info(self) -> dict[str, object]:
        plist = self.path / "Contents" / "Info.plist"

        try:
            with plist.open("rb") as handle:
                info: dict[str, object] = plistlib.load(handle)
                return info

        except OSError, plistlib.InvalidFileException:
            return {}

    @property
    def bundle_id(self) -> str:
        return str(self.info.get("CFBundleIdentifier", ""))

    @property
    def version(self) -> str:
        return str(self.info.get("CFBundleShortVersionString", ""))

    def source(self, brew: BrewInventory) -> str | None:
        """Return the managing source, or None if the app was installed by hand."""
        if self.path.resolve().is_relative_to("/nix/store"):
            return "nix"

        if self.path.resolve() in brew.apps:
            return "brew"

        receipts = ("Contents/_MASReceipt/receipt", "Wrapper/iTunesMetadata.plist")

        if any((self.path / receipt).exists() for receipt in receipts):
            return "mas"

        if self.bundle_id.startswith(("com.apple.", "rbroquin.GPXRender")):
            return "apple"

        if self.bundle_id.startswith("org.sully."):
            return "mine"

        return None

    @staticmethod
    def discover(root: Path) -> Iterator[App]:
        """Yield bundles in root and one folder deep (e.g. /Applications/Utilities)."""
        for entry in sorted(root.iterdir()):
            if entry.suffix == ".app":
                yield App(entry)
            elif entry.is_dir() and not entry.is_symlink():
                yield from (App(child) for child in sorted(entry.glob("*.app")))


def main() -> None:
    """Print apps in /Applications that no package manager owns."""

    brew = BrewInventory.load()
    manual = [app for app in App.discover(APPLICATIONS) if app.source(brew) is None]

    table = Table(title=f"{len(manual)} hand-installed apps in {APPLICATIONS}")
    table.add_column("App")
    table.add_column("Version")
    table.add_column("Bundle ID")

    for app in manual:
        table.add_row(str(app.path.relative_to(APPLICATIONS)), app.version, app.bundle_id)

    Console().print(table)


if __name__ == "__main__":
    main()

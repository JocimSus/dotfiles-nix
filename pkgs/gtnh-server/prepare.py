"""Reconcile shipped files while the launcher holds the data directory lock."""

import hashlib
import json
import os
import shutil
import sys
import tempfile
from pathlib import Path


def digest(path):
    with path.open("rb") as source:
        return hashlib.file_digest(source, "sha256").hexdigest()


def install(path, *, source=None, data=None):
    path.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.NamedTemporaryFile(dir=path.parent, delete=False) as tmp:
        try:
            if source is None:
                tmp.write(data.encode())
            else:
                with source.open("rb") as stream:
                    shutil.copyfileobj(stream, tmp)
            tmp.flush()
            os.replace(tmp.name, path)
        finally:
            Path(tmp.name).unlink(missing_ok=True)


def prepare(pack, version):
    manifest = Path(".gtnh-manifest.json")
    old = json.loads(manifest.read_text()) if manifest.exists() else {}
    if old.get("pack") == str(pack):
        return
    legacy = Path(".gtnh-version")
    if not old and legacy.exists() and legacy.read_text().strip() != version:
        sys.exit("Start the previously installed version once before upgrading GTNH")

    hashes = {}
    previous = old.get("hashes", {})
    for root in ("mods", "config", "serverutilities", "scripts", "resources", "journeymap"):
        for src in sorted((pack / root).rglob("*")):
            rel = src.relative_to(pack)
            if rel.resolve() != Path.cwd() / rel:
                sys.exit(f"Cannot reconcile symlink in {rel}")
            if src.is_file():
                hashes[str(rel)] = digest(src)

    def mod_jar(name):
        return name.startswith("mods/") and name.endswith(".jar")

    for name in hashes.keys() | previous.keys():
        path = Path(name)
        if path.is_absolute() or ".." in path.parts or path.resolve() != Path.cwd() / path:
            sys.exit(f"Unsafe managed path: {name}")
        if mod_jar(name) and path.exists() and digest(path) not in (previous.get(name), hashes.get(name)):
            sys.exit(f"Locally replaced mod conflicts with the pack: {name}")

    links = [p for p in pack.iterdir() if p.name in ("libraries", "java9args.txt") or p.suffix == ".jar"]
    for src in links:
        dest = Path(src.name)
        if dest.is_symlink():
            target = dest.readlink()
            if target.parts[-3:] != ("lib", "gtnh-server", src.name) or target.parents[3] != pack.parents[2]:
                sys.exit(f"Unexpected link at {dest}")
        elif dest.exists():
            sys.exit(f"Pack link conflicts with existing {dest}")

    for root in ("mods", "config", "serverutilities", "scripts", "resources", "journeymap"):
        if (pack / root).is_dir():
            for directory in [Path(root), *(p.relative_to(pack) for p in (pack / root).rglob("*") if p.is_dir())]:
                directory.mkdir(parents=True, exist_ok=True)
                directory.chmod(directory.stat().st_mode | 0o700)

    for name, incoming in hashes.items():
        dest = Path(name)
        current = digest(dest) if dest.exists() else None
        if current == incoming:
            dest.chmod(dest.stat().st_mode | 0o600)
        elif current is None or current == previous.get(name):
            install(dest, source=pack / name)
        elif previous.get(name) != incoming:
            review = Path(".gtnh-incoming") / version / dest
            install(review, source=pack / name)
            print(f"Preserved local {name}; incoming default at {review}", file=sys.stderr)

    for name in previous.keys() - hashes.keys():
        if mod_jar(name):
            Path(name).unlink(missing_ok=True)

    for src in pack.iterdir():
        dest = Path(src.name)
        if src in links:
            if dest.is_symlink():
                dest.unlink()
            dest.symlink_to(src)
        elif src.suffix == ".json" or src.name in ("server.properties", "server-icon.png", "eula.txt"):
            if not dest.is_symlink() and not dest.exists():
                install(dest, source=src)
    install(legacy, data=version + "\n")
    install(manifest, data=json.dumps({"pack": str(pack), "hashes": hashes}))


if __name__ == "__main__":
    prepare(Path(os.environ["PACK_DIR"]), os.environ["PACK_VERSION"])

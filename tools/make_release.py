"""Builds the addon ZIP from the committed tree and publishes it as a GitHub release.

    python tools/make_release.py            # test, build and publish the TOC's version
    python tools/make_release.py --dry-run  # test and build only

Push the commit first: the release's tag is made on GitHub from it.
"""
import json
import re
import subprocess
import sys
import zipfile
from pathlib import Path

REPO = "NatAvo/Kodometer"
ROOT = Path(__file__).resolve().parents[1]
DIST = ROOT / "dist"


def run(*cmd: str) -> str:
    result = subprocess.run(cmd, cwd=ROOT, capture_output=True, text=True, encoding="utf-8")
    if result.returncode:
        sys.exit(f"{' '.join(cmd[:3])} failed: {(result.stderr or result.stdout).strip()}")
    return result.stdout.strip()


def main() -> None:
    if run("git", "status", "--porcelain"):
        sys.exit("There are uncommitted changes. Commit them first, so the release matches git.")
    run(sys.executable, "-m", "pytest", "-q", "tests")

    toc = (ROOT / "Kodometer" / "Kodometer.toc").read_text("utf-8")
    version = re.search(r"^## Version: (\S+)", toc, re.M).group(1)
    interface = int(re.search(r"^## Interface: (\d+)", toc, re.M).group(1))
    DIST.mkdir(exist_ok=True)
    zip_path = DIST / f"Kodometer-{version}-forever.zip"
    with zipfile.ZipFile(zip_path, "w", zipfile.ZIP_DEFLATED) as z:
        for name in run("git", "ls-files", "Kodometer").splitlines():
            z.write(ROOT / name, name)
    manifest = DIST / "release.json"
    manifest.write_text(json.dumps({"releases": [{
        "name": "Kodometer", "version": version, "filename": zip_path.name, "nolib": False,
        "metadata": [{"flavor": "forever", "interface": interface}]}]}), "utf-8")
    print(f"Built {zip_path} ({zip_path.stat().st_size:,} bytes)")
    if "--dry-run" in sys.argv:
        return

    commit = run("git", "rev-parse", "HEAD")
    print(run("gh", "release", "create", f"v{version}", str(zip_path), str(manifest), "--repo", REPO,
              "--target", commit, "--title", f"Kodometer {version}",
              "--notes", f"Built from {commit[:7]} for World of Warcraft: Forever (Interface {interface})."))


if __name__ == "__main__":
    main()

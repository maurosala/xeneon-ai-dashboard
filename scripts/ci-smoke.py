"""Smoke-test the assembled app and source installer with temporary destinations."""

import json
import os
from pathlib import Path
import plistlib
import re
import select
import subprocess
import tempfile
import time


ROOT = Path(__file__).resolve().parents[1]
APP = ROOT / "dist/XeneonAIDashboard.app"


def run(arguments, **options):
    return subprocess.run(arguments, check=True, timeout=60, **options)


def verify_bundle(work):
    archive = work / "XeneonAIDashboard.zip"
    run(["ditto", "-c", "-k", "--keepParent", APP, archive])
    run(["ditto", "-x", "-k", archive, work])
    app = work / APP.name
    run(["codesign", "--verify", "--deep", "--strict", app])
    executable = app / "Contents/MacOS/XeneonAIDashboard"
    previews = work / "previews"
    run([executable, "--render-preview", previews], stdout=subprocess.DEVNULL)
    required = {
        "dashboard-1280x360-still.jpg",
        "dashboard-1440x900-detail.jpg",
        "dashboard-2560x720-contrast.jpg",
        "dashboard-2560x720-manual-alert.jpg",
        "dashboard-600x900-detail.jpg",
    }
    files = sorted(previews.glob("*.jpg"))
    assert required <= {image.name for image in files}, "Dashboard preview variants are missing"
    for image in files:
        size = re.fullmatch(r"dashboard-(\d+)x(\d+)(?:-.*)?\.jpg", image.name)
        assert size is not None, image.name
        output = run(["sips", "-g", "pixelWidth", "-g", "pixelHeight", image], capture_output=True, text=True)
        dimensions = tuple(re.findall(r"pixel(?:Width|Height): (\d+)", output.stdout))
        assert dimensions == size.groups(), image.name
    print(f"Verified the signed ZIP and {len(files)} dashboard previews", flush=True)


def read_confirmation(process):
    deadline = time.monotonic() + 10
    output = bytearray()
    while not output.endswith(b"[y/N] "):
        remaining = max(0, deadline - time.monotonic())
        readable, _, _ = select.select([process.stdout], [], [], remaining)
        assert readable, f"Installer confirmation timed out\n{output.decode()}"
        chunk = os.read(process.stdout.fileno(), 4096)
        assert chunk, f"Installer exited before showing the diff\n{output.decode()}"
        output.extend(chunk)
    return output


def verify_installer(work):
    settings = work / "settings.json"
    initial = {"statusLine": {"type": "command", "command": "printf old-status"}}
    changed = {"statusLine": {"type": "command", "command": "printf new-status"}, "model": "changed"}
    data = work / "data"
    apps = work / "apps"
    agents = work / "agents"
    environment = dict(
        os.environ,
        XENEON_AI_DASHBOARD_APPS_DIR=str(apps),
        XENEON_AI_DASHBOARD_LAUNCH_AGENTS_DIR=str(agents),
        XENEON_AI_DASHBOARD_LOG_FILE=str(work / "logs/app.log"),
        XENEON_AI_DASHBOARD_CLAUDE_SETTINGS=str(settings),
        XENEON_AI_DASHBOARD_CODEX_HOOKS=str(work / "codex-hooks.json"),
        XENEON_AI_DASHBOARD_ANTIGRAVITY_HOOKS=str(work / "agy-hooks.json"),
        XENEON_AI_DASHBOARD_DATA_DIR=str(data),
    )
    install = [ROOT / "scripts/install.sh", "--no-build", "--skip-launchctl"]
    settings.write_text(json.dumps(initial))
    dry = run([*install, "--dry-run"], env=environment, capture_output=True)
    install_hook = apps / APP.name / "Contents/Resources/bin/xeneon-ai-dashboard-hook"
    assert b"old-status" in dry.stdout and b"statusLine" in dry.stdout, dry.stdout
    preview_paths = (str(install_hook), str(install_hook).removeprefix("/private"))
    assert any(path.encode() in dry.stdout for path in preview_paths), dry.stdout
    assert settings.read_text() == json.dumps(initial) and not any(p.exists() for p in (apps, agents, data))

    process = subprocess.Popen(
        install, env=environment, stdin=subprocess.PIPE, stdout=subprocess.PIPE,
        stderr=subprocess.STDOUT, bufsize=0,
    )
    try:
        shown = read_confirmation(process)
        assert b"old-status" in shown and b"new-status" not in shown, shown.decode()
        settings.write_text(json.dumps(changed))
        output, _ = process.communicate(b"y\n", timeout=10)
        assert process.returncode == 70, output.decode()
        assert settings.read_text() == json.dumps(changed)
        assert not settings.with_suffix(".json.xeneon-ai-dashboard.bak").exists()
    finally:
        if process.poll() is None:
            process.kill()
            process.communicate()

    run(install, env=environment, input=b"y\n", stdout=subprocess.DEVNULL)
    installed = apps / APP.name
    hook = installed / "Contents/Resources/bin/xeneon-ai-dashboard-hook"
    plist = next(agents.glob("*.plist"))
    assert plistlib.loads(plist.read_bytes())["ProgramArguments"] == [str(installed / "Contents/MacOS/XeneonAIDashboard")]
    assert json.loads((data / "original-statusline.json").read_text()) == changed["statusLine"]
    dry_again = run([*install, "--dry-run"], env=environment, capture_output=True)
    assert b"already configured" in dry_again.stdout, dry_again.stdout
    output = run([hook, "statusline"], env=environment, input=b"{}", capture_output=True)
    assert output.stdout == b"new-status", output
    run([ROOT / "scripts/uninstall.sh", "--skip-launchctl"], env=environment, input=b"n\n",
        stdout=subprocess.DEVNULL)
    assert json.loads(settings.read_text()) == changed
    assert data.is_dir() and not installed.exists() and not plist.exists()
    print("Verified installer review, installation, status line and uninstall", flush=True)


if __name__ == "__main__":
    with tempfile.TemporaryDirectory(prefix="xeneon-ci-") as directory:
        work = Path(directory).resolve()
        verify_bundle(work)
        verify_installer(work)

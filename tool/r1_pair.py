"""Drive the Windows QA executable and an isolated x86_64 Android emulator."""

import argparse
from contextlib import ExitStack
import json
import os
from pathlib import Path
import secrets
import subprocess
import tempfile
import time

from r1_local_access import local_api

PACKAGE = "com.varian.canvas.r1qa"
EXE = Path("build/windows/x64/runner/Debug/varian.exe").resolve()


def wait_for(read, marker, timeout=90):
    deadline = time.monotonic() + timeout
    while time.monotonic() < deadline:
        events = read()
        if "FAIL" in events:
            raise RuntimeError(events)
        if marker in events:
            return events
        time.sleep(0.5)
    raise TimeoutError(marker, events)


def run(serial, auth):
    if not __debug__:
        raise RuntimeError("Assertions required")
    status, call = local_api()
    sdk = Path(os.environ["LOCALAPPDATA"]) / "Android/Sdk"
    adb = [str(sdk / "platform-tools/adb.exe"), "-s", serial]

    def device(*args, **options):
        return subprocess.run([*adb, *args], capture_output=True, **options)

    def android_log():
        return device("shell", "run-as", PACKAGE, "cat", "files/r1-events.txt").stdout.decode()

    with ExitStack() as cleanup:
        root = Path(cleanup.enter_context(tempfile.TemporaryDirectory()))
        project = "r1-" + secrets.token_hex(12)
        configs = []
        for n in range(2):
            cred = dict(email=f"{project}-{n}@example.com", password=secrets.token_urlsafe(22))
            account = call(
                "POST",
                "/auth/v1/admin/users",
                dict(**cred, email_confirm=True, app_metadata={"varian_beta": True}),
            )
            cleanup.callback(call, "DELETE", "/auth/v1/admin/users/" + account["id"])
            configs.append(
                dict(
                    **cred,
                    uid=account["id"],
                    publishable=status["PUBLISHABLE_KEY"],
                    project=project,
                )
            )
        if not auth:
            if (
                not serial.startswith("emulator-")
                or device("shell", "getprop", "ro.kernel.qemu").stdout.strip() != b"1"
            ):
                raise RuntimeError("Expected an isolated emulator")
            call("POST", "/rest/v1/projects", dict(id=project, owner_id=configs[0]["uid"]))
            cleanup.callback(call, "DELETE", "/rest/v1/projects?id=eq." + project)
            call(
                "POST",
                "/rest/v1/workspace_members",
                dict(project_id=project, user_id=configs[1]["uid"], role="editor"),
            )
            device("reverse", "--no-rebind", "tcp:54331", "tcp:54331", check=True)
            cleanup.callback(device, "reverse", "--remove", "tcp:54331")
            device("shell", "am", "force-stop", PACKAGE, check=True)
            cleanup.callback(device, "shell", "am", "force-stop", PACKAGE)
            device(
                "shell",
                f"run-as {PACKAGE} sh -c 'mkdir -p files && rm -f files/r1-events.txt && cat > files/r1-config.json'",
                input=json.dumps(configs[1]).encode(),
                check=True,
            )
            cleanup.callback(device, "shell", "run-as", PACKAGE, "rm", "-f", "files/r1-config.json")
            device(
                "shell",
                "am",
                "start",
                "-n",
                PACKAGE + "/com.varian.canvas.MainActivity",
                check=True,
            )
            wait_for(android_log, "READY")
            print("Android subscribed", flush=True)
        (root / "r1-config.json").write_text(json.dumps(configs if auth else configs[0]))

        def windows_log():
            path = root / "r1-events.txt"
            if path.exists():
                return path.read_text(encoding="utf-8")
            return ""

        with subprocess.Popen(
            [str(EXE), "--varian-offline-probe"],
            env={**os.environ, "VARIAN_QA_DIR": str(root)},
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
        ) as proc:
            try:
                result = wait_for(windows_log, "PASS")
                print("Windows", result)
                if auth:
                    assert result.splitlines() == [
                        "GUEST",
                        "SIGNED_IN",
                        "REFRESH_REJECTED SESSION_EXPIRED",
                        "GUEST",
                        "SIGNED_IN",
                        "GUEST",
                        "PASS",
                    ]
                else:
                    other = wait_for(android_log, "PASS")
                    print("Android", other)
                    assert result.splitlines() == other.splitlines()
                    assert "CONFLICT" in other and "REPLAY 4 FINAL x=400" in other
            finally:
                if proc.poll() is None:
                    proc.terminate()


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("--serial", default="emulator-5562")
    parser.add_argument("--auth", action="store_true")
    args = parser.parse_args()
    run(args.serial, args.auth)

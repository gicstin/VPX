import os
from pathlib import Path
import re
import signal
import subprocess
import sys
import tempfile


def dp2_placement():
    screen = None
    pos = None
    try:
        out = subprocess.check_output(["xrandr", "--listmonitors"], text=True, stderr=subprocess.DEVNULL)
        for line in out.splitlines():
            m = re.match(r"\s*(\d+):\s+\S+\s+\d+(?:/\d+)?x\d+(?:/\d+)?\+(\d+)\+(\d+)\s+(\S+)", line)
            if m and m.group(4) == "DP-2":
                screen = int(m.group(1))
                pos = (int(m.group(2)), int(m.group(3)))
                return screen, pos
    except Exception:
        pass
    try:
        out = subprocess.check_output(["kscreen-doctor", "-o"], text=True, stderr=subprocess.DEVNULL)
        idx = 0
        in_dp2 = False
        geom = None
        scale = 1.0
        for line in out.splitlines():
            m = re.search(r"Output:\s+\d+\s+(\S+)", line)
            if m:
                if in_dp2 and geom is not None:
                    return screen, (int(round(geom[0] * scale)), int(round(geom[1] * scale)))
                in_dp2 = m.group(1) == "DP-2"
                if in_dp2:
                    screen = idx
                idx += 1
            elif in_dp2:
                gm = re.search(r"Geometry:\s*(\d+),(\d+)", line)
                if gm:
                    geom = (int(gm.group(1)), int(gm.group(2)))
                sm = re.search(r"Scale:\s*([0-9.]+)", line)
                if sm:
                    scale = float(sm.group(1))
        if in_dp2 and geom is not None:
            return screen, (int(round(geom[0] * scale)), int(round(geom[1] * scale)))
    except Exception:
        pass
    return screen, pos


def isolated_environment(directory):
    environment = dict(os.environ)
    for name in ["XDG_DATA_HOME", "XDG_CONFIG_HOME", "XDG_STATE_HOME", "APPDATA", "LOCALAPPDATA"]:
        path = Path(directory) / name.lower()
        path.mkdir(parents=True, exist_ok=True)
        environment[name] = str(path)
    (Path(environment["XDG_STATE_HOME"]) / "wivrn/wivrn-dashboard").mkdir(parents=True, exist_ok=True)
    environment["VPX_CHECK_DATA_ROOT"] = str(Path(directory).resolve())
    for name in ["VPX_DECODE", "VPX_DECODE_SETTING", "VPX_MODE_SESSION", "VPX_WANT_XR", "VPX_XR_FALLBACK"]:
        environment.pop(name, None)
    return environment


def main():
    if len(sys.argv) == 1:
        sys.exit("Usage: python3 packaging/run_check.py <Godot arguments>")
    args = list(sys.argv[1:])
    if "--headless" not in args:
        screen, pos = dp2_placement()
        prefix = []
        if "--screen" not in args and screen is not None:
            prefix.extend(["--screen", str(screen)])
        if "--position" not in args and pos is not None:
            prefix.extend(["--position", f"{pos[0]},{pos[1]}"])
        if prefix:
            args = [*prefix, *args]
    with tempfile.TemporaryDirectory(prefix="vpx-check-") as directory:
        proc = subprocess.Popen([os.environ.get("GODOT", "godot"), *args], env=isolated_environment(directory))
        def _stop(signum, _frame):
            if proc.poll() is None:
                proc.terminate()
                try:
                    proc.wait(timeout=3)
                except subprocess.TimeoutExpired:
                    proc.kill()
            sys.exit(128 + signum)
        signal.signal(signal.SIGTERM, _stop)
        signal.signal(signal.SIGINT, _stop)
        return proc.wait()


if __name__ == "__main__":
    sys.exit(main())

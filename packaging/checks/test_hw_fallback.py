import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
import unittest

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from run_check import dp2_placement, isolated_environment


ROOT = Path(__file__).resolve().parents[2]


def has_encoder(ffmpeg, name):
    out = subprocess.run([ffmpeg, "-v", "error", "-encoders"], capture_output=True, text=True, timeout=10)
    return out.returncode == 0 and name in out.stdout


def build_fixture(ffmpeg, path):
    if has_encoder(ffmpeg, "libx265"):
        cmd = [
            ffmpeg, "-v", "error", "-y",
            "-f", "lavfi", "-i", "testsrc2=size=320x180:rate=30",
            "-f", "lavfi", "-i", "sine=frequency=220",
            "-t", "3",
            "-c:v", "libx265", "-pix_fmt", "yuv420p10le",
            "-preset", "ultrafast", "-crf", "28",
            "-x265-params", "bframes=0:keyint=30:min-keyint=30:scenecut=0",
            "-c:a", "pcm_s16le",
            str(path),
        ]
    else:
        cmd = [
            ffmpeg, "-v", "error", "-y",
            "-f", "lavfi", "-i", "testsrc2=size=320x180:rate=30",
            "-f", "lavfi", "-i", "sine=frequency=220",
            "-t", "3",
            "-c:v", "mpeg4", "-c:a", "pcm_s16le",
            str(path),
        ]
    subprocess.run(cmd, check=True, timeout=30)


def build_black_10bit_fixture(ffmpeg, path):
    if not has_encoder(ffmpeg, "libx265"):
        return False
    cmd = [
        ffmpeg, "-v", "error", "-y",
        "-f", "lavfi", "-i", "color=c=black:s=320x180:rate=30",
        "-t", "2",
        "-c:v", "libx265", "-pix_fmt", "yuv420p10le",
        "-preset", "ultrafast", "-crf", "28",
        str(path),
    ]
    subprocess.run(cmd, check=True, timeout=30)
    return True


class HwFallbackTests(unittest.TestCase):
    def test_hw_fallback_headless(self):
        self.run_case(True)

    def test_hw_fallback_rendered(self):
        if sys.platform.startswith("linux") and not (os.environ.get("DISPLAY") or os.environ.get("WAYLAND_DISPLAY")):
            self.skipTest("Display required")
        self.run_case(False)

    def run_case(self, headless):
        godot = shutil.which(os.environ.get("GODOT", "godot"))
        ffmpeg = shutil.which("ffmpeg")
        if not godot or not ffmpeg:
            self.skipTest("Godot and FFmpeg required")
        with tempfile.TemporaryDirectory(prefix="vpx-hw-fallback-") as directory:
            fixture = Path(directory) / "hevc10_bf0.mkv"
            build_fixture(ffmpeg, fixture)
            black_fixture = Path(directory) / "hevc10_black.mkv"
            user_args = [str(fixture)]
            if not headless and build_black_10bit_fixture(ffmpeg, black_fixture):
                user_args.append(str(black_fixture))
            command = [
                godot, "--headless", "--path", str(ROOT),
                "--xr-mode", "off", "--audio-driver", "Dummy",
                "--script", "res://packaging/checks/hw_fallback_check.gd",
                "--", *user_args,
            ]
            if not headless:
                command.remove("--headless")
                screen, pos = dp2_placement()
                prefix = []
                if screen is not None:
                    prefix.extend(["--screen", str(screen)])
                if pos is not None:
                    prefix.extend(["--position", f"{pos[0]},{pos[1]}"])
                if prefix:
                    command = [godot, *prefix, *command[1:]]
            timeout = 120 if os.environ.get("VPX_TEST_HEAVY_VIDEO") else 60
            result = subprocess.run(command, env=isolated_environment(directory), capture_output=True, text=True, timeout=timeout)
            output = result.stdout + result.stderr
            self.assertEqual(result.returncode, 0, output)
            self.assertNotIn("SCRIPT ERROR", output, output)
            self.assertNotIn("FAIL:", output, output)
            self.assertIn("RESULT: hw_fallback", output, output)
            self.assertIn("failures=0", output, output)
            print(result.stdout, end="", flush=True)


if __name__ == "__main__":
    unittest.main()

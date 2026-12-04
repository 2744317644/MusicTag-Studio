"""Launch the built Windows app, focus it, and capture a screenshot.

Usage: python scripts/screenshot_app.py <exe> <out.png> [wait-seconds]
Requires Pillow (bundled with the DSH Python runtime).
"""

from __future__ import annotations

import ctypes
import subprocess
import sys
import time
from ctypes import wintypes

from PIL import ImageGrab

user32 = ctypes.windll.user32


def find_window_for_pid(pid: int) -> int:
    found = []

    @ctypes.WINFUNCTYPE(wintypes.BOOL, wintypes.HWND, wintypes.LPARAM)
    def callback(hwnd, _lparam):
        owner = wintypes.DWORD()
        user32.GetWindowThreadProcessId(hwnd, ctypes.byref(owner))
        if owner.value == pid and user32.IsWindowVisible(hwnd):
            found.append(hwnd)
        return True

    user32.EnumWindows(callback, 0)
    return found[0] if found else 0


def main() -> int:
    exe, out = sys.argv[1], sys.argv[2]
    wait = float(sys.argv[3]) if len(sys.argv) > 3 else 8.0
    proc = subprocess.Popen([exe])
    try:
        time.sleep(wait)
        hwnd = find_window_for_pid(proc.pid)
        if hwnd:
            user32.ShowWindow(hwnd, 9)  # SW_RESTORE
            user32.SetForegroundWindow(hwnd)
            time.sleep(1.5)
        image = ImageGrab.grab()
        image.save(out)
        print(f"saved {out} ({image.width}x{image.height}), hwnd={hwnd}")
        return 0
    finally:
        proc.terminate()
        try:
            proc.wait(timeout=5)
        except subprocess.TimeoutExpired:
            proc.kill()


if __name__ == "__main__":
    raise SystemExit(main())

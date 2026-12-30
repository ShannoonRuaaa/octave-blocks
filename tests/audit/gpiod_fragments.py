"""Check newline framing with a deliberately fragmented local helper."""

from pathlib import Path
import shutil
import subprocess
import tempfile


DRIVER = Path(__file__).resolve().parents[2] / "inst" / "private"
HELPER = r'''
import sys
import time

for line in sys.stdin:
    reply = {"pins": "[17,27]", "read 17": "1", "mode 27": '"unset"'}[line.strip()]
    for part in ('{"val', 'ue":', reply, '}', '\n'):
        sys.stdout.write(part)
        sys.stdout.flush()
        time.sleep(.015)
'''

with tempfile.TemporaryDirectory() as folder:
    shutil.copyfile(DRIVER / "ob_gpiod_board.m", Path(folder, "ob_gpiod_board.m"))
    Path(folder, "ob_gpiod.py").write_text(HELPER, encoding="utf-8")
    subprocess.run(
        ["octave-cli", "-qf", "--eval", """
          board = ob_gpiod_board (struct ('backend','gpiod'));
          connect (board);
          assert (board.AvailableDigitalPins, [17 27]);
          assert (readDigitalPin (board,17), 1);
          assert (strcmp (configurePin (board,27), 'unset'));
          delete (board);
        """],
        cwd=folder, check=True, timeout=30,
    )
    print("Fragmented GPIO replies passed")

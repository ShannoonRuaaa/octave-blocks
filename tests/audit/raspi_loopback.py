"""Exercise Octave raspi with a local pigpio simulator and no board."""
import argparse
import os
from pathlib import Path
import socket
import struct
import subprocess
from tempfile import TemporaryDirectory
from threading import Thread


def serve(listener, trace, errors):
    # raspi 0.0.3 always uses port 8888. Only reply to its fixed test sequence.
    try:
        conn, _ = listener.accept()
        with conn, conn.makefile("rb") as pipe:
            conn.settimeout(30)
            samples = iter([0, 1, 1, 0, 0, -6, 1, 0, 0, 1, 1, 0, 0])
            while True:
                header = pipe.read(16)
                if not header:
                    return
                cmd, pin, value, size = struct.unpack("<4I", header)
                result = 0
                if cmd == 17:
                    result = 0xA02082
                elif cmd == 110:
                    if size != 11 or pipe.read(size) != b"raspi_init\0":
                        raise ValueError("Unexpected initialization")
                elif cmd in (0, 3, 4) and size == 0:
                    trace.append((cmd, pin, value))
                    if cmd == 3:
                        result = next(samples)
                    elif cmd == 4 and pin == 22:
                        result = -5
                else:
                    raise ValueError(f"Unexpected pigpio request {cmd}")
                conn.sendall(header[:12] + struct.pack("<i", result))
    except Exception as exc:
        errors.append(exc)


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--editor", action="store_true", help="also test Qt callbacks")
    editor = parser.parse_args().editor
    trace, errors = [], []
    with socket.socket() as listener, TemporaryDirectory() as fixture:
        # If another service owns the port, fail before starting Octave.
        listener.bind(("127.0.0.1", 8888))
        listener.listen(1)
        listener.settimeout(30)
        worker = Thread(target=serve, args=(listener, trace, errors), daemon=True)
        worker.start()
        env = dict(os.environ, OB_RASPI_LOOPBACK="1", OB_GPIO_DIALOG="")
        command = [os.getenv("OCTAVE_CLI", "octave-cli")]
        if editor:
            # Replace only the modal dialog in this isolated Octave process.
            command = [os.getenv("OCTAVE_GUI", "octave"), "--no-gui"]
            env.update(OB_GPIO_DIALOG=fixture, QT_QPA_PLATFORM="offscreen")
            Path(fixture, "questdlg.m").write_text("""
function answer = questdlg (prompt,title,accept,cancel,default)
  assert (strcmp (title,'Confirm physical GPIO') && strcmp (default,'Cancel'));
  assert (! isempty (strfind (prompt,'127.0.0.1')));
  assert (! isempty (strfind (prompt,'Read BCM 17')));
  assert (! isempty (strfind (prompt,'Write BCM 27')));
  answer = getappdata (0,'test_gpio_answer');
endfunction
""", encoding="utf-8")
        command.extend(["-qf", "--eval", "ob_setup('tests'); "
                        "addpath(fullfile(pwd,'tests','audit')); test_ob_raspi_transport();"])
        subprocess.run(command, cwd=Path(__file__).resolve().parents[2],
                       check=True, timeout=90, env=env)
        worker.join(5)
        if errors:
            raise errors[0]
        if worker.is_alive():
            raise RuntimeError("Unfinished GPIO exchange")
    read = (3, 17, 0)
    reset = (0, 17, 0)
    expected = [reset, read, (0, 27, 1), (4, 27, 0)]
    for bit in [0, 1, 1, 0]:
        expected.extend([read, (4, 27, bit)])
    expected.extend([(0, 27, 0), reset])
    panel_trace = expected.copy()
    expected.extend([reset, read, reset])  # invalid read
    expected.extend([reset, read, (0, 22, 1), (4, 22, 0), (0, 22, 0), reset])
    expected.extend([reset, read, reset])  # input only
    if editor:
        expected.extend(panel_trace)
    if trace != expected:
        raise AssertionError(f"Unexpected GPIO traffic {trace!r}")
    print("raspi loopback passed with exact GPIO command sequence")


if __name__ == "__main__":
    main()

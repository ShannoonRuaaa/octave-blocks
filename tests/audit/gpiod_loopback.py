"""Test the local libgpiod bridge without opening a real GPIO device."""
import os
from pathlib import Path
import subprocess
import tempfile

FAKE = """
from types import SimpleNamespace as NS
from enum import Enum
import os

class Value(Enum):
    INACTIVE = 0
    ACTIVE = 1

line = NS(Value=Value, direction=None, Direction=NS(INPUT='in', OUTPUT='out'))
LineSettings = NS

class Chip:
    def __init__(self, path):
        assert path == '/dev/gpiochip0'
        self.bits = iter([0, 1, 1, 0, 0])
        self.held = set()

    def __enter__(self): return self
    def __exit__(self, *args): assert not self.held
    def get_info(self): return NS(num_lines=28)
    def get_line_info(self, pin): return NS(name=f'GPIO{pin}', used=pin==22)
    def request_lines(self, consumer, config):
        pin, = config
        assert config[pin].direction == 'in' and pin not in self.held
        self.held.add(pin)
        return Request(self, pin)

class Request:
    def __init__(self, chip, pin):
        self.chip, self.pin = chip, pin
        self.mode = 'in'

    def get_value(self, pin):
        assert self.pin == pin == 17 and self.mode == 'in'
        return Value(next(self.chip.bits))

    def reconfigure_lines(self, config):
        settings = config[self.pin]
        self.mode = settings.direction
        if self.mode == 'out':
            self.set_value(self.pin, settings.output_value)

    def set_value(self, pin, value):
        assert self.pin == pin == 27 and self.mode == 'out'
        with open(os.environ['TRACE'], 'a') as trace:
            print(value.value, file=trace)

    def release(self):
        assert self.mode == 'in'
        self.chip.held.remove(self.pin)
        with open(os.environ['TRACE'], 'a') as trace:
            print('release', self.pin, file=trace)
"""

with tempfile.TemporaryDirectory() as tmp:
    Path(tmp, 'gpiod.py').write_text(FAKE)
    trace = Path(tmp, 'trace')
    subprocess.run(['octave-cli', '-qf', '--eval', """
      ob_setup('tests'); m = ob_raspi_example();
      o.board = struct('backend','gpiod');
      fail('ob_raspi_run(m,0,17,27,o)', 'allow_writes');
      o.allow_writes = true;
      fail('ob_raspi_run(m,0,17,22,o)', 'already reserved');
      r = ob_raspi_run(m,0:.25:1,17,27,o);
      assert(r.outputs,[0;0;1;1;0]);
      assert(isempty(r.release_errors));
    """], cwd=Path(__file__).resolve().parents[2], timeout=40, check=True,
        env=dict(os.environ, PYTHONPATH=tmp, TRACE=str(trace)))
    assert trace.read_text().splitlines() == ['0','0','1','1','0','release 27','release 17']
    print('GPIO line reservation, writes and cleanup passed')

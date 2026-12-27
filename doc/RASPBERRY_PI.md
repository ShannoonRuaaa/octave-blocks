# Raspberry Pi digital GPIO (experimental)

Run an Octave Blocks diagram on your computer and use a compatible
Raspberry Pi as a remote digital input/output board. Timing depends on
the host and the network. The normal package,
editor and mock runner do not require hardware or the raspi package.

## Try it offline

Open **Raspberry Pi → Button to LED example (offline)** in the editor and
click **Run**. The Scope shows the output of a one-sample delay. Or run:

```octave
m = ob_raspi_example ();
log = ob_raspi_run (m, 0:.25:1, 17, 27);
[log.t, log.inputs, log.outputs]
% button: 0 1 1 0 0; delayed LED: 0 0 1 1 0
```

Build your own with **Raspberry Pi → Add digital input / Add digital output**.
These are native numbered root Inport and Outport blocks: names are labels,
not pin configurations. The new input starts at a mock zero. Edit its
dataset with **Inputs**. Save the diagram normally, then load it with
`m = ob_load_model ("your-diagram.mat")`. Use trusted models only: custom
Octave Function blocks run normal user code, even in offline simulations.

The third and fourth arguments are BCM GPIO numbers in **model port-number
order**, not header positions or positions of blocks on the canvas. Supply
one pin for every root Inport/Outport; use `[]` if there are none on that side.
Each pin must be unique. The runner samples the inputs once per requested
time, holds each bit until the next sample and retains model state. Each
output must be exactly one scalar 0 or 1 (convert numeric signals to digital
decisions inside the diagram). Internal solver stages never perform GPIO I/O.

## Map pins in the editor

1. Open **Raspberry Pi → Button to LED example (offline)** and then
   **Raspberry Pi → Map pins and run...**. Enter `17` under **Input pins**
   and `27` under **Output pins**. Leave **Board variable** blank.
2. Choose **Preview offline**. The table shows each sample with its BCM
   number. The example produces output bits `0 0 1 1 0`.
3. For your own diagram, enter space-separated numbers in root port order,
   such as `17 22`. Leave unused directions blank. The panel reads the
   current root diagram and simulation time grid when you start each run.
   It uses the GPIO runner's default RK4 solver. Changing the diagram
   during a run only affects the next run.
4. For live I/O, follow the setup below. Enter the connected board variable
   name, for example `r`, and select **Review live run...**. Check the
   address and every port assignment. **Run live** authorizes this run
   only. Ordinary **Run** and **Preview offline** never use the board.

Choose **Stop** to finish between samples and see the completed rows.
Closing the panel or editor also requests a stop. A request waits for any
current model evaluation or board operation to finish. Pin assignments
and board permissions are never saved in the diagram. If a pin cannot be
released, the panel reports the failure. The command API also returns the
details in `log.release_errors`. Check the affected pins before another run.

## Linux GPIO with libgpiod 2.x

Run Octave on Linux or WSL. The Pi needs Python 3, the libgpiod 2.x
Python bindings (Debian package `python3-libgpiod`), and permission for
the selected GPIO chip. For remote use, verify the SSH host key and set
up key authentication first. Use a trusted SSH host or alias. No password
is stored in the model. The helper runs over a single SSH connection,
without a daemon or a separate network port.

```octave
r = struct ('backend','gpiod','host','user@raspberrypi','chip','gpiochip0');
m = ob_raspi_example ();
m.blocks(3).type = 'Scope'; m.blocks(3).value = [];
log = ob_raspi_run (m, 0:.25:3, 17, [], struct ('board',r));
disp ([log.elapsed log.inputs])
```

Use `host` set to `local` when running on the board. In the editor,
enter `r` as the board variable and review the host, chip and BCM mapping.
Check the chip with `gpiodetect` and `gpioinfo`. Only offsets 0–27 named
GPIO followed by their matching BCM number are accepted. Busy lines are
rejected. Input acquisition requests input direction. Outputs require
explicit permission as below, start with the first computed bit, and
return to input before release on normal shutdown. A lost connection
cannot guarantee a safe electrical state. SSH timing is best effort.
Use only trusted diagrams and check wiring before a live run.

Input sampling, cancellation and line reacquisition were verified over SSH
on a Raspberry Pi 4 Model B running Debian 13. Output transitions were
tested with a simulated chip. Run `python3 tests/audit/gpiod_loopback.py`
from the repository root to repeat that test without hardware.

## Connect a board deliberately

1. Use a board supported by
   [Octave raspi](https://gnu-octave.github.io/packages/raspi/), release
   0.0.3. Its README lists Pi Rev 1, 2, 3, 4, Zero and Zero 2 as expected
   targets; this adapter has not been verified on physical boards. This is
   not Pico microcontroller support and no Pi 5 compatibility is claimed.
2. Install the optional Octave `instrument-control` (at least 0.4.0) and
   `raspi` packages on the host. Follow the release's board setup for
   `pigpiod` **and its helper scripts, including raspi_init**. A stock daemon
   alone is not sufficient. Use a trusted private network; do not expose
   TCP 8888 to the Internet. Connecting runs upstream initialization, which
   can affect the board status LED triggers.
3. With power off, check your board pinout and wiring. Use only appropriate
   [GPIO voltage levels and wiring](https://www.raspberrypi.com/documentation/computers/raspberry-pi.html#gpio),
   never feed 5 V to a GPIO, and use a series resistor for an LED
   and a defined pull-up or pull-down for a button. The example does not
   configure pull resistors. Reserve the mapped header pins for this use;
   software reservation checks are local to this connection, not system-wide.
4. Load the package and explicitly open a connection in your Octave session:

```octave
pkg load raspi
m = ob_raspi_example ();
r = raspi ("raspberrypi.local");   % no connection is opened by the model
r.AvailableDigitalPins            % check your board and BCM pin numbers
% Only with wiring checked: enables physical output on BCM 27.
log = ob_raspi_run (m, 0:.25:5, 17, 27, struct ("board", r, "allow_writes", true));
```

For a diagram with **no root Outports**, input acquisition does not need
`allow_writes`: use `ob_raspi_run (m, t, input_pins, [], struct ("board", r))`.
It still configures input directions. A live run refuses any output mapping
unless writes are explicitly enabled. A connection/read/write failure
stops the run; it does not silently revert to mock data.

For programmatic cancellation, pass `options.stop_requested` as a function
handle returning one logical value. The runner polls before setup, between
samples and during long waits. When the callback returns true, `log.stopped`
is true and the log contains only completed rows.

Live runs pace acquisition on the host, with no deliberate catch-up burst.
Compare `log.elapsed` (measured acquisition-start times) with `log.t` (model
times). Network, scheduling and model evaluation add jitter. Multiple pins
are read and written sequentially. The runner validates all outputs and
configures every output pin before issuing the first write. A later
write failure can still leave a partially applied row. On exit, including ordinary
errors, the runner tries to switch acquired pins to input and release their
local reservations. A crash, disconnected board or failed cleanup can leave
pins in their last state: this is not a fail-safe or a watchdog.

Only the existing supported **model computation** can be exported to C99.
This host adapter does not generate GPIO code, flash firmware, transfer an
executable to the board, or implement PWM/I2C/SPI.

## Check the transport without a board

With Python 3, Octave, `instrument-control` and `raspi` 0.0.3 installed,
run `python3 tests/audit/raspi_loopback.py` from the repository root.
On Windows use `py -3 tests/audit/raspi_loopback.py` with `octave-cli` on
the path. The launcher reserves loopback port 8888 before starting Octave.
It fails if the port is busy. The real package connects to a local simulator
which checks the exact command sequence, including failed reads, failed
writes and release. No scripts execute on a board. This checks software
interoperability only. Board wiring and network timing still require a
physical test.

Add `--editor` to run the Qt callbacks with simulated Cancel and Run live
responses. This requires a Qt-enabled Octave executable (`OCTAVE_GUI`)
and a display or Xvfb on Linux. The **Raspberry Pi loopback** workflow
checks the upstream archive checksum and runs this version of the test.

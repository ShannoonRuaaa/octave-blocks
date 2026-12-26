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

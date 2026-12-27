"""Line-oriented libgpiod 2.x bridge. Exactly one process per simulation."""
import json
import sys


def serve(chip, gpio):
    direction = gpio.line.Direction
    value = gpio.line.Value
    pins = [i for i in range(min(chip.get_info().num_lines, 28))
            if chip.get_line_info(i).name == f"GPIO{i}"]
    held = {}
    pending = set()
    inputs = gpio.LineSettings(direction=direction.INPUT)

    def handle(command):
        action, *args = command.split()
        if action == "pins":
            return pins
        pin = int(args[0])
        if pin not in pins:
            raise ValueError("Unknown BCM pin")
        if action == "mode":
            return "busy" if chip.get_line_info(pin).used else "unset"
        if action == "unset":
            if pin in held:
                held[pin].release()
                del held[pin]
            pending.discard(pin)
            return
        if action in ("digitalinput", "digitaloutput"):
            # Reserve every line before driving any of them. Apply the
            # initial bit with the direction change to avoid a low pulse.
            if pin not in held:
                held[pin] = chip.request_lines(consumer="octave-blocks", config={pin: inputs})
            elif action == "digitalinput":
                held[pin].reconfigure_lines({pin: inputs})
            if action == "digitaloutput":
                pending.add(pin)
            return
        if action == "read":
            return held[pin].get_value(pin).value
        if action == "write":
            bit = value(int(args[1]))
            if pin in pending:
                settings = gpio.LineSettings(direction=direction.OUTPUT, output_value=bit)
                held[pin].reconfigure_lines({pin: settings})
                pending.remove(pin)
            else:
                held[pin].set_value(pin, bit)
            return
        raise ValueError("Unknown GPIO operation")

    try:
        for line in sys.stdin:
            try:
                reply = {"value": handle(line)}
            except Exception as exc:
                reply = {"error": str(exc)}
            sys.stdout.write(json.dumps(reply) + "\n")
            sys.stdout.flush()
    finally:
        for pin, request in held.items():
            try:
                request.reconfigure_lines({pin: inputs})
            except OSError:
                pass
            finally:
                request.release()


if __name__ == "__main__":
    try:
        import gpiod
        with gpiod.Chip("/dev/" + sys.argv[1]) as device:
            serve(device, gpiod)
    except Exception as error:
        sys.stdout.write(json.dumps({"error": str(error)}) + "\n")
        sys.stdout.flush()

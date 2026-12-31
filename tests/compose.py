# Types the dead acute before c and C into fcitx5, over D-Bus, and prints what it commits.
import time

from gi.repository import Gio, GLib

SERVICE = "org.fcitx.Fcitx5"
INPUT_CONTEXT = "org.fcitx.Fcitx.InputContext1"
DEAD_ACUTE = 0xFE51
PREEDIT = 1 << 1

bus = Gio.bus_get_sync(Gio.BusType.SESSION)


def call(path, interface, method, args=None):
    return bus.call_sync(SERVICE, path, interface, method, args, None, Gio.DBusCallFlags.NONE, 10000, None)


def create_input_context():
    args = GLib.Variant("(a(ss))", ([("program", "test")],))
    return call("/org/freedesktop/portal/inputmethod", "org.fcitx.Fcitx.InputMethod1", "CreateInputContext", args)


# The first call starts fcitx5, which exports the portal only after it takes the name.
for _ in range(50):
    try:
        path, _ = create_input_context().unpack()
        break
    except GLib.Error:
        time.sleep(0.1)
else:
    path, _ = create_input_context().unpack()

committed = []
bus.signal_subscribe(
    None, INPUT_CONTEXT, "CommitString", path, None, Gio.DBusSignalFlags.NONE,
    lambda *signal: committed.append(signal[5].unpack()[0]),
)

call(path, INPUT_CONTEXT, "FocusIn")
call(path, INPUT_CONTEXT, "SetCapability", GLib.Variant("(t)", (PREEDIT,)))

for key in (DEAD_ACUTE, ord("c"), DEAD_ACUTE, ord("C")):
    for release in (False, True):
        call(path, INPUT_CONTEXT, "ProcessKeyEvent", GLib.Variant("(uuubu)", (key, 0, 0, release, 0)))

deadline = time.monotonic() + 1
while time.monotonic() < deadline:
    GLib.MainContext.default().iteration(False)

print("".join(committed))

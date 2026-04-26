#!/usr/bin/env python3
"""
XGestures Daemon - Stage 3
Detects 3/4-finger swipes and triggers GNOME actions.
"""

import evdev
import subprocess
import sys
import os

# ── Device config ───────────────────────────────────────────────
# Auto-detect touchpad device (stable across reboots)
import glob

def find_touchpad():
    """Find touchpad by stable by-path or by-id, fallback to scanning all devices."""
    # Try by-path first (most stable)
    by_path = glob.glob("/dev/input/by-path/*touchpad*")
    if by_path:
        return by_path[0]

    # Try by-id
    by_id = glob.glob("/dev/input/by-id/*touchpad*")
    if by_id:
        return by_id[0]

    # Last resort: scan all event devices and find the touchpad by name
    for path in sorted(glob.glob("/dev/input/event*")):
        try:
            d = evdev.InputDevice(path)
            if "touchpad" in d.name.lower():
                return path
        except Exception:
            continue

    return None

DEVICE_PATH = find_touchpad()
#DEVICE_PATH = "/dev/input/event7"

# ── Tune these if gestures feel too sensitive or too slow ───────
SWIPE_THRESHOLD = 80   # minimum movement in raw units to count as a swipe
                       # raise this number if accidental swipes happen
                       # lower it if you have to swipe very far to trigger

# ── Gesture → action mapping ────────────────────────────────────
#
#   Each action is a shell command that gets run when the gesture fires.
#   You can change these to any command you like.
#
ACTIONS = {
    # 3-finger gestures
    "3-finger-swipe-left":  "xdotool key super+Page_Down",   # next workspace
    "3-finger-swipe-right": "xdotool key super+Page_Up",     # previous workspace
    "3-finger-swipe-up":    "xdotool key super+s",           # show overview
    "3-finger-swipe-down":  "xdotool key super+s",           # hide overview (same toggle)

    # 4-finger gestures
    "4-finger-swipe-left":  "xdotool key alt+Tab",           # next app
    "4-finger-swipe-right": "xdotool key alt+shift+Tab",     # previous app
    "4-finger-swipe-up":    "xdotool key super+d",           # show desktop
    "4-finger-swipe-down":  "xdotool key super+d",           # restore desktop
}

# ── Gesture tracker ─────────────────────────────────────────────
class GestureTracker:
    def __init__(self):
        self.reset()

    def reset(self):
        self.active = False
        self.finger_count = 0
        self.dx = 0.0
        self.dy = 0.0

    def classify(self):
        if abs(self.dx) > abs(self.dy) and abs(self.dx) > SWIPE_THRESHOLD:
            direction = "left" if self.dx < 0 else "right"
        elif abs(self.dy) > abs(self.dx) and abs(self.dy) > SWIPE_THRESHOLD:
            direction = "up" if self.dy < 0 else "down"
        else:
            return None
        return f"{self.finger_count}-finger-swipe-{direction}"


# ── Action dispatcher ───────────────────────────────────────────
def run_action(gesture_name):
    command = ACTIONS.get(gesture_name)
    if not command:
        print(f"  [no action mapped for: {gesture_name}]")
        return

    print(f"  → running: {command}")
    try:
        subprocess.Popen(
            command.split(),
            env={**os.environ, "DISPLAY": ":0"}
        )
    except Exception as e:
        print(f"  ERROR running command: {e}")


# ── Main event loop ─────────────────────────────────────────────
def main():
    print("=" * 50)
    print("  XGestures Daemon")
    print("=" * 50)
    print(f"  Device : {DEVICE_PATH}")
    print(f"  Threshold : {SWIPE_THRESHOLD}")
    print()
    print("  Gesture map:")
    for gesture, action in ACTIONS.items():
        print(f"    {gesture:<30} → {action}")
    print()
    print("  Listening... (Ctrl+C to stop)")
    print()

    try:
        device = evdev.InputDevice(DEVICE_PATH)
    except PermissionError:
        print("ERROR: Permission denied reading touchpad.")
        print("Fix: sudo usermod -aG input $USER  then log out and back in.")
        sys.exit(1)
    except FileNotFoundError:
        print(f"ERROR: Device not found: {DEVICE_PATH}")
        print("Fix: run  cat /proc/bus/input/devices | grep -i touchpad")
        sys.exit(1)

    tracker = GestureTracker()
    active_slots = set()
    prev_positions = {}
    current_slot = 0

    ABS_MT_SLOT        = evdev.ecodes.ABS_MT_SLOT
    ABS_MT_TRACKING_ID = evdev.ecodes.ABS_MT_TRACKING_ID
    ABS_MT_POSITION_X  = evdev.ecodes.ABS_MT_POSITION_X
    ABS_MT_POSITION_Y  = evdev.ecodes.ABS_MT_POSITION_Y

    for event in device.read_loop():
        if event.type != evdev.ecodes.EV_ABS:
            continue

        code = event.code

        if code == ABS_MT_SLOT:
            current_slot = event.value

        elif code == ABS_MT_TRACKING_ID:
            if event.value == -1:
                # finger lifted
                active_slots.discard(current_slot)
                prev_positions.pop(current_slot, None)

                if len(active_slots) == 0 and tracker.active:
                    gesture = tracker.classify()
                    if gesture:
                        print(f"✓ {gesture}  (dx={tracker.dx:.0f}, dy={tracker.dy:.0f})")
                        run_action(gesture)
                    else:
                        print(f"  (swipe too short, ignored)")
                    tracker.reset()
            else:
                # new finger touched down
                active_slots.add(current_slot)
                if len(active_slots) >= 3:
                    tracker.active = True
                    tracker.finger_count = len(active_slots)

        elif code == ABS_MT_POSITION_X and current_slot in active_slots:
            prev = prev_positions.get(current_slot, {})
            if 'x' in prev and tracker.active:
                tracker.dx += event.value - prev['x']
            prev_positions.setdefault(current_slot, {})['x'] = event.value

        elif code == ABS_MT_POSITION_Y and current_slot in active_slots:
            prev = prev_positions.get(current_slot, {})
            if 'y' in prev and tracker.active:
                tracker.dy += event.value - prev['y']
            prev_positions.setdefault(current_slot, {})['y'] = event.value


if __name__ == "__main__":
    main()

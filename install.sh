#!/bin/bash
# ─────────────────────────────────────────────────────────────
#  XGestures Installer
#  Wayland-like 3-finger touchpad gestures for Ubuntu on Xorg
#  https://github.com/yourname/xgestures
# ─────────────────────────────────────────────────────────────

set -e  # stop immediately if any command fails

# ── Colours for pretty output ──────────────────────────────────
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
BOLD='\033[1m'
NC='\033[0m' # No Colour

# ── Helper functions ───────────────────────────────────────────
info()    { echo -e "${BLUE}[•]${NC} $1"; }
success() { echo -e "${GREEN}[✓]${NC} $1"; }
warning() { echo -e "${YELLOW}[!]${NC} $1"; }
error()   { echo -e "${RED}[✗]${NC} $1"; exit 1; }
header()  { echo -e "\n${BOLD}$1${NC}"; echo "────────────────────────────────────────"; }

# ── Installation paths ─────────────────────────────────────────
INSTALL_DIR="$HOME/.local/share/xgestures"
SERVICE_DIR="$HOME/.config/systemd/user"
SERVICE_FILE="$SERVICE_DIR/xgestures.service"
CONFIG_DIR="$HOME/.config/xgestures"
CONFIG_FILE="$CONFIG_DIR/config.yaml"
LOG_FILE="$HOME/.local/share/xgestures/xgestures.log"

# ─────────────────────────────────────────────────────────────
echo ""
echo -e "${BOLD}  XGestures — Touchpad Gesture Daemon${NC}"
echo -e "  Wayland-like gestures for Ubuntu on Xorg"
echo -e "  ────────────────────────────────────────"
echo ""

# ── Step 1: Check OS ───────────────────────────────────────────
header "Checking your system"

if ! command -v apt &>/dev/null; then
    error "This installer requires Ubuntu/Debian (apt not found)."
fi

# Check session type
SESSION="${XDG_SESSION_TYPE:-unknown}"
if [ "$SESSION" = "wayland" ]; then
    warning "You are on a Wayland session."
    warning "XGestures is designed for Xorg. Gestures may not work."
    echo ""
    read -rp "  Continue anyway? [y/N]: " confirm
    [[ "$confirm" =~ ^[Yy]$ ]] || exit 0
else
    success "Xorg session detected"
fi

# ── Step 2: Install system dependencies ───────────────────────
header "Installing system dependencies"

info "Updating package list..."
sudo apt-get update -qq

PACKAGES="python3 python3-pip python3-venv libinput-tools xdotool"
info "Installing: $PACKAGES"
sudo apt-get install -y -qq $PACKAGES
success "System packages installed"

# ── Step 3: Add user to input group ───────────────────────────
header "Configuring permissions"

if groups "$USER" | grep -qw "input"; then
    success "User '$USER' is already in the 'input' group"
    NEEDS_RELOGIN=false
else
    info "Adding '$USER' to the 'input' group..."
    sudo usermod -aG input "$USER"
    success "Added to input group"
    NEEDS_RELOGIN=true
fi

# ── Step 4: Create install directory ──────────────────────────
header "Installing XGestures"

info "Creating directories..."
mkdir -p "$INSTALL_DIR"
mkdir -p "$CONFIG_DIR"
mkdir -p "$SERVICE_DIR"
success "Directories created"

# ── Step 5: Write the daemon script ───────────────────────────
info "Writing daemon..."

cat > "$INSTALL_DIR/listener.py" << 'PYEOF'
#!/usr/bin/env python3
"""
XGestures Daemon
Detects 3/4-finger touchpad swipes and triggers GNOME actions.
Config: ~/.config/xgestures/config.yaml
Log:    ~/.local/share/xgestures/xgestures.log
"""

import evdev
import subprocess
import sys
import os
import glob
import yaml
from pathlib import Path

CONFIG_PATH = Path.home() / ".config/xgestures/config.yaml"

DEFAULT_CONFIG = {
    "threshold": 80,
    "gestures": {
        "3-finger-swipe-left":  "xdotool key super+Page_Down",
        "3-finger-swipe-right": "xdotool key super+Page_Up",
        "3-finger-swipe-up":    "xdotool key super+s",
        "3-finger-swipe-down":  "xdotool key super+s",
        "4-finger-swipe-left":  "xdotool key alt+Tab",
        "4-finger-swipe-right": "xdotool key alt+shift+Tab",
        "4-finger-swipe-up":    "xdotool key super+d",
        "4-finger-swipe-down":  "xdotool key super+d",
    }
}

def load_config():
    if CONFIG_PATH.exists():
        with open(CONFIG_PATH) as f:
            user_cfg = yaml.safe_load(f) or {}
        cfg = DEFAULT_CONFIG.copy()
        cfg["threshold"] = user_cfg.get("threshold", DEFAULT_CONFIG["threshold"])
        cfg["gestures"].update(user_cfg.get("gestures", {}))
        return cfg
    return DEFAULT_CONFIG

def find_touchpad():
    for pattern in ["/dev/input/by-path/*touchpad*", "/dev/input/by-id/*touchpad*"]:
        matches = glob.glob(pattern)
        if matches:
            return matches[0]
    for path in sorted(glob.glob("/dev/input/event*")):
        try:
            d = evdev.InputDevice(path)
            if "touchpad" in d.name.lower():
                return path
        except Exception:
            continue
    return None

class GestureTracker:
    def __init__(self):
        self.reset()

    def reset(self):
        self.active = False
        self.finger_count = 0
        self.dx = 0.0
        self.dy = 0.0

    def classify(self, threshold):
        if abs(self.dx) > abs(self.dy) and abs(self.dx) > threshold:
            direction = "left" if self.dx < 0 else "right"
        elif abs(self.dy) > abs(self.dx) and abs(self.dy) > threshold:
            direction = "up" if self.dy < 0 else "down"
        else:
            return None
        return f"{self.finger_count}-finger-swipe-{direction}"

def run_action(command):
    try:
        subprocess.Popen(
            command.split(),
            env={**os.environ, "DISPLAY": ":0"}
        )
    except Exception as e:
        print(f"  ERROR: {e}", flush=True)

def main():
    config = load_config()
    threshold = config["threshold"]
    actions = config["gestures"]

    device_path = find_touchpad()
    if not device_path:
        print("ERROR: No touchpad found.", flush=True)
        sys.exit(1)

    print(f"[xgestures] device   : {device_path}", flush=True)
    print(f"[xgestures] threshold: {threshold}", flush=True)
    print(f"[xgestures] ready", flush=True)

    try:
        device = evdev.InputDevice(device_path)
    except PermissionError:
        print("ERROR: Permission denied. Run: sudo usermod -aG input $USER", flush=True)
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
                active_slots.discard(current_slot)
                prev_positions.pop(current_slot, None)
                if len(active_slots) == 0 and tracker.active:
                    gesture = tracker.classify(threshold)
                    if gesture:
                        cmd = actions.get(gesture, "")
                        print(f"[xgestures] {gesture} → {cmd}", flush=True)
                        if cmd:
                            run_action(cmd)
                    tracker.reset()
            else:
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
PYEOF

success "Daemon written"

# ── Step 6: Write default config ──────────────────────────────
if [ ! -f "$CONFIG_FILE" ]; then
    info "Writing default config..."
    cat > "$CONFIG_FILE" << 'CFGEOF'
# XGestures Configuration
# Edit this file to customise your gestures.
# Changes take effect after restarting the service:
#   systemctl --user restart xgestures

# How far fingers must move to count as a swipe.
# Increase if accidental swipes happen. Decrease if too hard to trigger.
threshold: 80

gestures:
  # 3-finger gestures
  3-finger-swipe-left:  "xdotool key super+Page_Down"   # next workspace
  3-finger-swipe-right: "xdotool key super+Page_Up"     # previous workspace
  3-finger-swipe-up:    "xdotool key super+s"           # show overview
  3-finger-swipe-down:  "xdotool key super+s"           # hide overview

  # 4-finger gestures
  4-finger-swipe-left:  "xdotool key alt+Tab"           # next app
  4-finger-swipe-right: "xdotool key alt+shift+Tab"     # previous app
  4-finger-swipe-up:    "xdotool key super+d"           # show/hide desktop
  4-finger-swipe-down:  "xdotool key super+d"
CFGEOF
    success "Config written to $CONFIG_FILE"
else
    success "Config already exists — keeping your settings"
fi

# ── Step 7: Set up Python venv ────────────────────────────────
info "Setting up Python environment..."
python3 -m venv "$INSTALL_DIR/venv"
"$INSTALL_DIR/venv/bin/pip" install -q evdev pyyaml
success "Python environment ready"

# ── Step 8: Write launcher script ────────────────────────────
cat > "$INSTALL_DIR/start.sh" << SHEOF
#!/bin/bash
sleep 3
source "$INSTALL_DIR/venv/bin/activate"
python3 "$INSTALL_DIR/listener.py" >> "$LOG_FILE" 2>&1
SHEOF
chmod +x "$INSTALL_DIR/start.sh"
success "Launcher written"

# ── Step 9: Install systemd service ──────────────────────────
info "Installing systemd service..."

cat > "$SERVICE_FILE" << SVCEOF
[Unit]
Description=XGestures - 3-finger touchpad gestures for Xorg
After=graphical-session.target
PartOf=graphical-session.target

[Service]
Type=simple
ExecStart=$INSTALL_DIR/start.sh
Restart=on-failure
RestartSec=5s
Environment=DISPLAY=:0
Environment=DBUS_SESSION_BUS_ADDRESS=unix:path=/run/user/%U/bus

[Install]
WantedBy=graphical-session.target
SVCEOF

systemctl --user daemon-reload
systemctl --user enable xgestures.service
systemctl --user restart xgestures.service
success "Service installed and started"

# ── Done ───────────────────────────────────────────────────────
echo ""
echo -e "${GREEN}${BOLD}  ✓ XGestures installed successfully!${NC}"
echo ""
echo -e "  ${BOLD}Gesture summary:${NC}"
echo -e "  3-finger swipe left/right  →  switch workspace"
echo -e "  3-finger swipe up          →  show overview"
echo -e "  4-finger swipe left/right  →  switch app"
echo ""
echo -e "  ${BOLD}Useful commands:${NC}"
echo -e "  Status : ${BLUE}systemctl --user status xgestures${NC}"
echo -e "  Logs   : ${BLUE}tail -f $LOG_FILE${NC}"
echo -e "  Config : ${BLUE}nano $CONFIG_FILE${NC}"
echo -e "  Restart: ${BLUE}systemctl --user restart xgestures${NC}"
echo -e "  Remove : ${BLUE}~/.local/share/xgestures/uninstall.sh${NC}"
echo ""

if [ "$NEEDS_RELOGIN" = true ]; then
    echo -e "${YELLOW}${BOLD}  ⚠ Important: You must log out and log back in${NC}"
    echo -e "${YELLOW}  for touchpad permissions to take effect.${NC}"
    echo ""
fi

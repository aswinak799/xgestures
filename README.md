# XGestures

Wayland-like 3-finger touchpad gestures for Ubuntu running on Xorg.

Built for Ubuntu users who need Xorg (e.g. for DeskTime, RDP, or older
hardware) but miss the smooth gestures from Wayland.

## What it does

| Gesture | Action |
|---|---|
| 3-finger swipe left | Next workspace |
| 3-finger swipe right | Previous workspace |
| 3-finger swipe up | Show overview (Activities) |
| 3-finger swipe down | Hide overview |
| 4-finger swipe left | Next app (Alt+Tab) |
| 4-finger swipe right | Previous app |
| 4-finger swipe up/down | Show/hide desktop |

## Requirements

- Ubuntu 22.04 or 24.04
- Xorg session (not Wayland)
- GNOME desktop

## Install

```bash
curl -fsSL https://raw.githubusercontent.com/aswinak799/xgestures/main/install.sh | bash
```

Then **log out and log back in** once (for touchpad permissions).

## Customise

Edit `~/.config/xgestures/config.yaml` — change any gesture to any
keyboard shortcut or shell command.

Then restart the service:
```bash
systemctl --user restart xgestures
```

## Useful commands

```bash
# Check if running
systemctl --user status xgestures

# Watch live gesture log
tail -f ~/.local/share/xgestures/xgestures.log

# Restart after config change
systemctl --user restart xgestures

# Remove completely
~/.local/share/xgestures/uninstall.sh
```

## Uninstall

```bash
~/.local/share/xgestures/uninstall.sh
```

## License

MIT

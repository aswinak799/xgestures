#!/bin/bash
# XGestures Uninstaller

GREEN='\033[0;32m'
BLUE='\033[0;34m'
NC='\033[0m'

echo ""
echo "  Removing XGestures..."
echo "  ──────────────────────"

systemctl --user stop xgestures.service    2>/dev/null || true
systemctl --user disable xgestures.service 2>/dev/null || true

rm -f  "$HOME/.config/systemd/user/xgestures.service"
rm -rf "$HOME/.local/share/xgestures"

systemctl --user daemon-reload

echo -e "${GREEN}  ✓ XGestures removed.${NC}"
echo ""
echo -e "  Your config is kept at: ${BLUE}~/.config/xgestures/config.yaml${NC}"
echo -e "  Delete it manually if you want a clean removal:"
echo -e "  ${BLUE}rm -rf ~/.config/xgestures${NC}"
echo ""

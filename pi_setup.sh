#!/bin/bash
set -euo pipefail

# Target: Raspberry Pi Zero 2 W Rev 1.0 - Raspbian GNU/Linux 12 (bookworm) armv7l - Kernel 6.12.x
# User: willy

echo "[1/5] Installing required packages (no podman/docker to save RAM on 425 MiB)..."
sudo apt update
sudo apt install -y git libusb-1.0-0-dev libudev-dev build-essential python3 curl

echo "[2/5] Configuring /boot/firmware/config.txt for dwc2 peripheral mode..."
CONFIG_FILE="/boot/firmware/config.txt"
[ -f "$CONFIG_FILE" ] || CONFIG_FILE="/boot/config.txt"

if ! grep -q "^dtoverlay=dwc2" "$CONFIG_FILE"; then
    echo "dtoverlay=dwc2,dr_mode=peripheral" | sudo tee -a "$CONFIG_FILE" >/dev/null
fi

for mod in dwc2 libcomposite; do
    if ! grep -q "^${mod}$" /etc/modules; then
        echo "$mod" | sudo tee -a /etc/modules >/dev/null
    fi
done

echo "[3/5] Installing udev rule (99-dimensions.rules)..."
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
if [ -f "$SCRIPT_DIR/99-dimensions.rules" ]; then
    sudo cp "$SCRIPT_DIR/99-dimensions.rules" /etc/udev/rules.d/99-dimensions.rules
    sudo udevadm control --reload-rules
    sudo udevadm trigger || true
fi

echo "[4/5] Installing idempotent USB gadget setup script..."
sudo cp "$SCRIPT_DIR/usb_setup_script.sh" /usr/local/bin/toypad_usb_setup.sh
sudo chmod +x /usr/local/bin/toypad_usb_setup.sh

echo "[5/5] Installing systemd service for USB gadget (instead of crontab)..."
sudo tee /etc/systemd/system/toypad-usb.service >/dev/null <<'EOF'
[Unit]
Description=LEGO Dimensions Toy Pad USB Gadget Setup
After=local-fs.target sys-kernel-config.mount
Wants=sys-kernel-config.mount

[Service]
Type=oneshot
ExecStart=/usr/local/bin/toypad_usb_setup.sh
RemainAfterExit=yes

[Install]
WantedBy=multi-user.target
EOF

sudo systemctl daemon-reload
sudo systemctl enable toypad-usb.service

echo ""
echo "Done! Next steps:"
echo "1. Reboot your Raspberry Pi: sudo reboot"
echo "2. After reboot, verify /dev/hidg0 exists: ls -l /dev/hidg0"
echo "3. Install Node.js 22 (armv7l) and run: npm install && npm start (or enable ld-toypad.service)"

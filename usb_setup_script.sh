#!/bin/bash
set -euo pipefail

# Ensure kernel modules for USB Gadget ConfigFS are loaded
modprobe dwc2 || true
modprobe libcomposite || true

# Ensure configfs is mounted
if ! mountpoint -q /sys/kernel/config; then
    mount -t configfs none /sys/kernel/config
fi

GADGET_DIR="/sys/kernel/config/usb_gadget/g1"

# Make script idempotent: if already configured and bound, just fix permissions
if [ -d "$GADGET_DIR" ]; then
    UDC_CURRENT=$(cat "$GADGET_DIR/UDC" 2>/dev/null || true)
    if [ -n "$UDC_CURRENT" ]; then
        [ -e /dev/hidg0 ] && chmod a+rw /dev/hidg0
        exit 0
    fi
else
    mkdir -p "$GADGET_DIR"
fi

cd "$GADGET_DIR"

echo "0x0E6F" > idVendor
echo "0x0241" > idProduct
echo "0x0100" > bcdDevice
echo "0x0200" > bcdUSB

mkdir -p strings/0x409
echo "P.D.P.000000" > strings/0x409/serialnumber
echo "PDP LIMITED. " > strings/0x409/manufacturer
echo "LEGO READER V2.10" > strings/0x409/product

mkdir -p functions/hid.g0
echo 0 > functions/hid.g0/protocol
echo 0 > functions/hid.g0/subclass
echo 32 > functions/hid.g0/report_length
echo -ne "\x06\x00\xFF\x09\x01\xA1\x01\x19\x01\x29\x20\x15\x00\x26\xFF\x00\x75\x08\x95\x20\x81\x00\x19\x01\x29\x20\x91\x00\xC0" > functions/hid.g0/report_desc

mkdir -p configs/c.1/strings/0x409
echo "LEGO READER V2.10" > configs/c.1/strings/0x409/configuration
echo 120 > configs/c.1/MaxPower

if [ ! -e configs/c.1/hid.g0 ]; then
    ln -s functions/hid.g0/ configs/c.1/
fi

# Wait up to 10s for UDC to appear on Kernel 6.12.x
for i in $(seq 1 10); do
    UDC=$(ls /sys/class/udc 2>/dev/null | head -n 1 || true)
    if [ -n "$UDC" ]; then
        break
    fi
    sleep 1
done

if [ -z "${UDC:-}" ]; then
    echo "ERROR: No UDC found in /sys/class/udc. Check dtoverlay=dwc2 in /boot/firmware/config.txt" >&2
    exit 1
fi

echo "$UDC" > UDC

# Wait up to 5s for /dev/hidg0 to be created and set permissions
for i in $(seq 1 5); do
    if [ -e /dev/hidg0 ]; then
        chmod a+rw /dev/hidg0
        break
    fi
    sleep 1
done

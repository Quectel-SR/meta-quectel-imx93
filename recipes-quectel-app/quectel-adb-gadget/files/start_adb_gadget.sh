#!/bin/sh

G=/sys/kernel/config/usb_gadget/g1

echo "[ADB] init..."
echo device > /sys/class/usb_role/ci_hdrc.0-role-switch/role

sleep 1
killall adbd 2>/dev/null

if [ -d $G ]; then
    echo "" > $G/UDC 2>/dev/null
    sleep 1
    rm -rf $G
fi

mkdir -p $G

echo 0x18d1 > $G/idVendor
echo 0x4ee7 > $G/idProduct

mkdir -p $G/strings/0x409
echo "SRG09X_001" > $G/strings/0x409/serialnumber
echo "Quectel" > $G/strings/0x409/manufacturer
echo "iMX93-ADB" > $G/strings/0x409/product

mkdir -p $G/configs/c.1/strings/0x409
echo "adb" > $G/configs/c.1/strings/0x409/configuration

mkdir -p $G/functions/ffs.adb
ln -s $G/functions/ffs.adb $G/configs/c.1/

mkdir -p /dev/usb-ffs/adb
mount -t functionfs adb /dev/usb-ffs/adb

sleep 1
adbd &
sleep 1

echo ci_hdrc.0 > $G/UDC

echo "[ADB] ready"

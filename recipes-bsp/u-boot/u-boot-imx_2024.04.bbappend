FILESEXTRAPATHS:prepend := "${THISDIR}/${BPN}:"

SRC_URI += " \
        file://0001-Add-Quectel-SRG091X-SRG091XW-Basic-Boards-Support.patch \
		file://0002-Modify-Thermal-Temperature-Thresholds-In-Uboot-85C-To-102C.patch \
		file://0003-Using-EEPROM-to-support-multiple-DDR.patch \
		file://0005-Support-2GB-LPDDR4X-memory.patch \
"

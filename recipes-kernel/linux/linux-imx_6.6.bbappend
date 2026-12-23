FILESEXTRAPATHS:prepend := "${THISDIR}/${BPN}:"

SRC_URI += " \
        file://0001-Add-Quectel-SRG093X-SRG093XW-Basic-Boards-Support.patch \
		file://0003-Add-MIPI-LVDS-RGB-Panels.patch \
		file://0004-Turning_LVDS_panel_and_optimize_all_panels_code.patch \
		file://0005-Add-Support-For-Can1-Interface.patch \
		file://0006-Modify-PTN5150-Driver-To-Support-shared-Interrupts.patch \
		file://0007-Modify-the-thermal-temperature-thresholds-85C-To-102C.patch \
		file://0008-Setting_mipi_panel_as_default_panel_and_optimize_the_name_of_panels.patch\
		file://0010-Update-FEC-Rest-Pin-Change-USB-CC-I2C.patch \
		file://0011-Adapt-mipi-rgb-panels-to-EVB-1-2.patch \
		file://0012-Adapt-lvds-panel-to-FCT_EVB1V2.patch \
		file://0013-Add-Support-For-AP1302-RST-Pin.patch \
		file://0014-Compile-Ptn5150-Driver-Into-Kernel-Add-Pwr-En-Node.patch \
		file://0015-remove_lvds_regulator_control_to_avoid_confilicting.patch \
		file://0016-Add-suport-for-PDM-Microphone.patch \
		file://0017-Enable-bt-sco-sound-card.patch \
		file://0019-Making-sure-the-clock-as-a-descending-order.patch \
		file://0022-Add-Support-For-PL2303-driver.patch \
        file://0024-add-touch-gt9xx-driver-and-config.patch \
		file://0025-PM-Fix-Suspend-High-Consumption-Issue.patch \
        file://0026-imx93-add-adb-config.patch \
        file://0027-set-rtc-rx8130.patch \
		file://0028-Add-Ble-Signalling-Test-Config.patch \
        file://0029-add-hx8399-mipi-panel.patch \
		file://0030-add-touch-gt1x-driver-and-config.patch \
		file://0031-Set-HX8399-as-default-MIPI-panel.patch \
"

do_patch:append() {
    LVDS_DTS=${S}/arch/arm64/boot/dts/freescale/imx93-quectel-lvds-panel.dts
    MIPI_DTS=${S}/arch/arm64/boot/dts/freescale/imx93-quectel-mipi-hx8399.dts

    bbnote "MACHINE=${MACHINE}"
    bbnote "LVDS_DTS=${LVDS_DTS}"
    bbnote "MIPI_DTS=${MIPI_DTS}"

    if [ "${MACHINE}" = "imx93-srg093xw" ]; then
        for DTS in ${LVDS_DTS} ${MIPI_DTS}; do
            sed -i \
                's#imx93-quectel-srg093x-common.dts#imx93-quectel-srg093xw.dts#g' \
                ${DTS}
        done

    elif [ "${MACHINE}" = "imx93-srg093x" ]; then
        for DTS in ${LVDS_DTS} ${MIPI_DTS}; do
            sed -i \
                's#imx93-quectel-srg093x-common.dts#imx93-quectel-srg093x.dts#g' \
                ${DTS}
        done
    fi

    bbnote "===== LVDS include ====="
    grep "^#include" ${LVDS_DTS} || true

    bbnote "===== MIPI include ====="
    grep "^#include" ${MIPI_DTS} || true
}
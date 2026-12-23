DESCRIPTION = "USB ADB Gadget Service"
LICENSE = "CLOSED"

inherit systemd

SRC_URI = "file://start_adb_gadget.sh \
           file://adb-gadget.service"

do_install() {
    install -d ${D}/usr/bin
    install -m 0755 ${WORKDIR}/start_adb_gadget.sh ${D}/usr/bin/

    install -d ${D}${systemd_system_unitdir}
    install -m 0644 ${WORKDIR}/adb-gadget.service \
        ${D}${systemd_system_unitdir}
}

SYSTEMD_SERVICE:${PN} = "adb-gadget.service"
SYSTEMD_AUTO_ENABLE = "enable"

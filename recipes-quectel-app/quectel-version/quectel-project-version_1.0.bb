SUMMARY = "Quectel Project Version"
LICENSE = "CLOSED"

BB_STRICT_CHECKSUM = "0"

SRC_URI =  "file://quectel_project_version;subdir=1.0"

SRCREV = "${ATUOREV}"

S = "${WORKDIR}/1.0"

do_install () {
	install -d ${D}/etc

    #install firmware
    install -m 644 ${S}/quectel_project_version ${D}/etc/
}

FILES:${PN} = "/etc"

COMPATIBLE_MACHINE = "(imx-nxp-bsp)"

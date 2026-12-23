SUMMARY = "ISP Firmware for AP1302"
LICENSE = "CLOSED"
LICENSE_FLAGS = "ap1302"
LICENSE_FLAGS_DETAILS[ap1302] = "Read and accept https://github.com/ONSemiconductor/ap1302_binaries/raw/main/AP1302%20Software%20License%20Agreement.pdf."

SRC_URI = "https://raw.githubusercontent.com/ONSemiconductor/ap1302_binaries/55b4bc53a7fa9459f47321ab641a3eeb20136fd6/NXP_i.MX93/ap1302_60fps_ar0144_27M_2Lane_awb_tuning.bin;downloadfilename=ap1302_60fps_ar0144_27M_2Lane_awb_tuning.bin"
SRC_URI[sha256sum] = "de79aad9efda52afacaa02f06f8b6c1416b4dad5977cf7806b0878ee643e8eca"

S = "${WORKDIR}"

do_install () {
	install -d ${D}${nonarch_base_libdir}/firmware/imx/camera

	install -m 644 ${S}/ap1302_60fps_ar0144_27M_2Lane_awb_tuning.bin ${D}${nonarch_base_libdir}/firmware/imx/camera/ap1302.fw
}

FILES:${PN} = "${nonarch_base_libdir}/firmware/imx/camera"

COMPATIBLE_MACHINE = "(imx-nxp-bsp)"
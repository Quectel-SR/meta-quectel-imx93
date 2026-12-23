# Copyright Quectel

DESCRIPTION = "NXP Image to validate i.MX machines. \
This image contains everything used to test i.MX machines including GUI, \
demos and lots of applications. This creates a very large image, not \
suitable for production."
LICENSE = "MIT"

inherit core-image

## Select Image Features
IMAGE_FEATURES += " \
    debug-tweaks \
    splash \
    nfs-client \
    ssh-server-openssh \
    hwcodecs \
    ${@bb.utils.contains('DISTRO_FEATURES', 'wayland', 'weston', \
       bb.utils.contains('DISTRO_FEATURES',     'x11', 'x11-base x11-sato', \
                                                       '', d), d)} \
"

V2X_PKGS = ""
V2X_PKGS:mx8dxl-nxp-bsp = "packagegroup-imx-v2x"

DOCKER ?= ""
DOCKER:mx8-nxp-bsp = "docker"

G2D_SAMPLES              = ""
G2D_SAMPLES:imxgpu2d     = "imx-g2d-samples"
G2D_SAMPLES:mx93-nxp-bsp = "imx-g2d-samples"

CORE_IMAGE_EXTRA_INSTALL += " \
    packagegroup-core-full-cmdline \
    packagegroup-tools-bluetooth \
    packagegroup-fsl-tools-audio \
    packagegroup-fsl-tools-testapps \
    packagegroup-imx-isp \
    packagegroup-fsl-gstreamer1.0 \
    packagegroup-fsl-gstreamer1.0-full \
    gstreamer1.0-libav \
    firmwared \
    ${@bb.utils.contains('DISTRO_FEATURES', 'x11 wayland', 'weston-xwayland xterm', '', d)} \
    ${V2X_PKGS} \
    ${DOCKER} \
    ${G2D_SAMPLES} \
    stress-ng \
    libgpiod-tools \
    iperf3 \
    pipewire \
    wireplumber \
    pipewire-tools \
    socat \
    iperf2 \
"

IMAGE_INSTALL += " \
	quectel-project-version \
	ap1302-firmware \
	lmbench \
	fio \
	perf \
	stressapptest \
	libgomp \
	lua \
	swupdate \
	swupdate-www \
	swupdate-progress \
	swupdate-client \
	swupdate-tools-ipc \
	u-boot-imx \
	u-boot-fw-utils \
	systemd-swusys \
	json-c \
	openssl \
	openssl-conf \
"

TOOLCHAIN_TARGET_TASK += "libgomp-dev"

# Enable adb
#IMAGE_INSTALL:append = " quectel-adb-gadget android-tools-adbd "
IMAGE_FSTYPES:append = " ext4"

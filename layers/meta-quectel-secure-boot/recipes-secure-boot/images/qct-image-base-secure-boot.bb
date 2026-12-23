DESCRIPTION = "Secure Boot image: qct-image-base"
LICENSE = "MIT"

require recipes-core/images/qct-image-base.bb

inherit secure-boot-image

export IMAGE_BASENAME = "qct-image-base-secure-boot"

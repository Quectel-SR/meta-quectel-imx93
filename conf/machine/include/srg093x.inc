#@TYPE: Machine
#@NAME: Quectel i.MX 93 SRG093X core module
#@SOC: i.MX93
#@DESCRIPTION: Core-module settings shared by the SRG093X and SRG093XW carriers
#@MAINTAINER: Quectel

require conf/machine/include/imx93-evk.inc

DDR_FIRMWARE_NAME = " \
    lpddr4_dmem_1d_v202201.bin \
    lpddr4_dmem_2d_v202201.bin \
    lpddr4_imem_1d_v202201.bin \
    lpddr4_imem_2d_v202201.bin \
"

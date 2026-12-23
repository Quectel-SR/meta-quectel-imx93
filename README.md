# meta-quectel (i.MX 93)

Quectel platform layer for the SRG093X and SRG093XW core modules,
based on NXP Linux 6.6.52-2.2.1 (scarthgap).

## Contents

| Path | Purpose |
|---|---|
| `conf/machine/include/srg093x.inc` | Shared SoC and DDR settings |
| `conf/machine/imx93-srg093x.conf` | SRG093X carrier configuration |
| `conf/machine/imx93-srg093xw.conf` | SRG093XW carrier configuration |
| `recipes-bsp/` | U-Boot and imx-mkimage board patches |
| `recipes-kernel/` | Kernel board, peripheral and driver patches |
| `recipes-core/images/` | `qct-image-base` product image |
| `recipes-secure-boot/` | AHAB secure-boot patches |
| `recipes-quectel-app/` | ADB gadget and version |
| `recipes-isp-firmware/` | AP1302 ISP firmware recipe |
| `layers/` | SWUpdate dependencies and the optional Quectel secure-boot image |
| `scripts/` | Setup, build and packaging |

The product layer is flattened from the legacy `meta-imx-bsp` directory.
Legacy modifications to NXP layers are carried here as bbappends instead
of editing the upstream checkout. Existing board DTB and U-Boot defconfig
names are preserved.

The default MIPI panel is HX8399 with GT1X touch. RGB and LVDS remain
available through their respective DTBs.
The LVDS GT9xx touchscreen disables stylus button reporting so it is
identified as a touchscreen rather than a graphics tablet.

## Build

```bash
repo init -u https://github.com/Quectel-SR/quectel-manifest \
     -b imx-linux-scarthgap -m qct-imx93-6.6.52-2.2.1.xml
repo sync -j4
sources/meta-quectel-imx93/scripts/build.sh srg093x -j 8
./build.sh srg093xw -j 8
```

Manual image build:

```bash
MACHINE=imx93-srg093x DISTRO=fsl-imx-xwayland \
    source sources/meta-quectel-imx93/scripts/qct-setup-release.sh -b build_srg093x
bitbake qct-image-base swupdate-image
```

Setup requests license acceptance before fetching external components.
`build.sh` downloads UUU and, for secure builds, the NXP security layer.
Previously configured build directories referring to the removed bundled NXP
security layer must use a new directory or remove the old layer entry.

For secure boot, use `./build.sh srg093x -m secure`. Keep signing keys outside
the source tree and use `CST_KEYS_DIR` to select a complete PKI when needed.
Otherwise, the build uses an existing local PKI or generates a new one; an
incomplete existing PKI causes an error. Devices with a programmed trust root
require the matching signing PKI; generating a new PKI does not replace the
trust root already programmed on those devices.
For CST documentation, search the [NXP website](https://www.nxp.com/) for
the Code Signing Tool User Guide (UG10106) and HAB API Reference (RM00298).

## License

This repository contains components subject to different licenses; there is
no single license grant for the entire repository. `COPYING.MIT` applies to
Quectel additions except where a file states otherwise. The setup script is
GPL-2.0-or-later; `COPYING.GPL-2.0` contains the GPL version 2 text.
`LICENSE.txt` contains the NXP software agreement. Imported recipes, patches,
drivers, firmware and tools retain their own licenses and redistribution
conditions. The NXP security-reference-design layer is fetched from its
pinned upstream source for secure builds and remains subject to its license.
See the root `LICENSE` file for a summary of license scope.
The GPLv3 text for applicable SWUpdate layer files is provided in
`layers/meta-swupdate/COPYING.GPL-3.0`.

## Disclaimer

The software, source code, and SDK packages in this repository are provided by
Quectel on an "AS IS" basis, without warranties of any kind, express or
implied, including but not limited to implied warranties of merchantability,
fitness for a particular purpose, and non-infringement, unless otherwise
expressly agreed in a separate written agreement with Quectel. NXP and i.MX
are trademarks of NXP B.V. This repository has no affiliation with NXP; these
marks are referenced for identification purposes only. Users are responsible
for evaluating the content's suitability and for ensuring that any use,
modification, or redistribution of the content, including combination with
third-party components, complies with all applicable licenses and laws. To the
fullest extent permitted by law, Quectel disclaims all liability for any loss
or damage arising from the use of this repository.

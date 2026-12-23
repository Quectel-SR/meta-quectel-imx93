# Notices for UUU 1.5.233

The reviewed `uuu.exe` is the NXP `uuu_1.5.233` release asset:

- SHA-256: `a3c7241650c05dd6373a6aef086b34322c013103da729c1b446ec86694309939`
- Release: https://github.com/nxp-imx/mfgtools/releases/tag/uuu_1.5.233
- Source: https://github.com/nxp-imx/mfgtools/tree/uuu_1.5.233

`LICENSE` and `SCR-mfgtools.txt` are from that upstream tag. The other license
files are from the upstream submodule commits listed below, except
`Apache-2.0.txt`, which is the Apache Software Foundation's license text.

| File | Upstream source |
|---|---|
| `libusb-COPYING` | https://github.com/libusb/libusb/tree/15a7ebb4d426c5ce196684347d2b7cafad862626 |
| `zlib-README` | https://github.com/madler/zlib/tree/cacf7f1d4e3d44d871b605da3b647f07d718623f |
| `zstd-LICENSE` | https://github.com/facebook/zstd/tree/b944db0c451ba1bc6bbd8e201d5f88f9041bf1f9 |
| `bzip2-LICENSE` | https://github.com/libarchive/bzip2/tree/6a8690fc8d26c815e798c588f796eabe9d684cf0 |
| `tinyxml2-LICENSE.txt` | https://github.com/leethomason/tinyxml2/tree/e05956094c27117f989d22f25b75633123d72a83 |
| `Apache-2.0.txt` | https://www.apache.org/licenses/LICENSE-2.0 |

The upstream `libuuu/sparse_format.h` states Copyright (C) 2010 The Android
Open Source Project and is licensed under Apache-2.0.

The `SBOM.spdx.json` included in the upstream 1.5.233 tag identifies older
1.5.222 and 1.5.219 versions. It is included verbatim as upstream evidence,
not as a verified or complete SBOM for this binary. The exact linked components,
their corresponding sources and any LGPL relinking obligations still require
review before distribution.

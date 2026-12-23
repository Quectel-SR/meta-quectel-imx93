# matter.bb sets SRCREV = "${AUTOREV}", which makes bitbake run
# `git ls-remote https://github.com/NXP/matter.git` while *parsing*. An offline
# build host then sits there until the connection times out and the whole
# parse fails with "Expanding variable fetcher_hashes_dummyfunc", which takes
# the swupdate-image build down with it.
#
# Pin the revision instead. The SHA is the tip of v1.3-branch-nxp_imx_2024_q3
# as mirrored in the download cache, so bitbake resolves it locally and never
# touches the network. Bump this when the branch is intentionally moved.
SRCREV = "07a412dd320af0c5e2026000a13b55dd8aa05d7d"

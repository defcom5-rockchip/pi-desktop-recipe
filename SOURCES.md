# Sources and licences

Where every component that Plaid Pi Plus 7.5 rebuilds or ships as a pre-built binary comes from, and
under which licence. Versions are the `Version` fields of the packages (`dpkg-deb -f <deb> Version`) and
match `manifest/packages-7.5-kde.tsv`, the package list of the 7.5 release image (Orange Pi 5 Plus, KDE
edition, read from the image file); `manifest/packages-6.0.tsv` is the 6.0 (Orange Pi 5B, GNOME) list.

Three kinds of components appear in the image:

1. **This repository** — the recipe, scripts and units: GPL-3.0-or-later (`LICENSE`); artwork CC BY-SA 4.0
   (`ARTWORK.md`). Plaid Pi's patches to other projects carry the licence of the files they change (kernel:
   GPL-2.0-only, GPL-2.0-or-later, or a choice between GPL and MIT, depending on the file; mpv:
   LGPL-2.1-or-later), `libpidesktop-ffmali` is LGPL-2.1-or-later and Pure Audio is MIT. Other people's files kept
   here are listed under "Third-party files in this repository".
2. **Pre-built inputs** — the 67 files in `userpatches/INPUTS.sha256`, attached to the `inputs-7.5`
   release. Each is listed below with its origin and licence.
3. **Archive packages** — everything else is installed at build time from Ubuntu's archive
   (`ports.ubuntu.com`, resolute + updates + security), two Launchpad PPAs (`xtradeb/apps` for Chromium,
   `mozillateam/ppa` for Firefox) and Armbian's own BSP/kernel/U-Boot packages built by the framework.
   `manifest/packages-7.5-kde.tsv` has every package and version; `manifest/apt-sources-7.5-kde.txt` has the
   archives and pins the image updates from. Their sources are the respective archives' source packages.

## Third-party files in this repository

Some files kept in git are other people's work, or are based on it. They keep their own licences; the
GPL-3.0-or-later and CC BY-SA 4.0 statements above do not cover them. Paths are under `userpatches/`. The GPL-2.0
and LGPL-2.1 texts are in `LICENSES/`.

| Files | Whose, and from where | Licence |
| --- | --- | --- |
| `overlay/pidesktop/usr/share/gnome-shell/extensions/dhruva@narkagni/` | Dhruva 3.1 by NarkAgni, <https://github.com/narkagni/dhruva> at commit 95462d4, with one Plaid Pi change (`src/core/autohide/EdgeDetection.js`, 2026-10-13) | GPL-3.0-or-later (its `LICENSE` is in the folder) |
| `overlay/pidesktop/usr/share/icons/Plaid/` | The Adwaita icon theme's folder icons (GNOME Project), recoloured | CC BY-SA 3.0 US or LGPL-3.0-only, at your option (its `COPYING`) |
| `overlay/pidesktop/kde/look-and-feel/org.plaidpi.desktop/` | Based on KDE's Breeze Dark (KDE Visual Design Group) | GPL-2.0-or-later |
| `overlay/pidesktop/branding/pi-desktop.plymouth` | Plymouth's `spinner.plymouth` as shipped by Ubuntu, with the firmware-logo lines of Plymouth's `bgrt.plymouth`, edited: name and description, fonts, the Plaid colours, the image folder and the watermark position | GPL-2.0-or-later |
| `kernel/rk35xx-vendor-6.1/0012`–`0014` | Armbian's rtw88 patches (Patrick Yavitz, SuperKali, and the authors named inside 0012): 0012 refreshed for 6.1.189, 0013 and 0014 unchanged | GPL-2.0 OR BSD-3-Clause, as the rtw88 driver's files say (`Kconfig` and `sdio_ids.h`: GPL-2.0) |
| `kernel/rk35xx-vendor-6.1/0022`–`0025`, `0030`–`0036`, `0041` | Fixes from upstream Linux, backported (0041 from the devfreq maintainer's tree, not yet in a released kernel); each file names its author and the upstream commit | GPL-2.0 |
| `gst-plugins-good/patches/flacparse-fix-resync-after-seek.patch` | GStreamer commit ef0f99387318 by Sebastian Dröge | LGPL-2.0-or-later (the patched file's own header; the packages are LGPL-2.1-or-later) |
| `backports-2026-11/sources/` | Debian and Ubuntu source packaging of each package, with Plaid Pi's changes (listed in `backports-2026-11/README.md`) | Per package (`debian/copyright` inside each) |
| `customize-image.sh.armbian-example`, `config-example.conf` | The Armbian build framework's own templates, unchanged and not used by the build | GPL-2.0 |
| `linux-rk35xx-vendor.config`, `bootenv/rk35xx.txt` | Armbian's files with Plaid Pi's changes (`RT_GROUP_SCHED` off, the lockup and hung-task detectors on; one boot argument line). The three `kernel-config/config-*` files at the top level are that kernel config as each build wrote it out | GPL-2.0 |
| `rkbin/LICENSE` | Rockchip's licence for the two Orange Pi 5 Plus boot blobs (the blobs themselves are pre-built inputs, below) | Rockchip's own terms (the file itself) |

## Pre-built inputs

Paths are under `userpatches/overlay/pidesktop/`.

### Packages and libraries we built from source

| Input | Version | Built from | Licence |
| --- | --- | --- | --- |
| `debs/gcc/gnome-control-center_*_arm64.deb`, `gnome-control-center-data_*_all.deb`, `gnome-control-center-faces_*_all.deb` | `1:50.3-0ubuntu0.2+pd3.4` | Ubuntu resolute source package `gnome-control-center 1:50.3-0ubuntu0.2` plus the one patch `userpatches/gcc/pidesktop-power-screensaver.patch` (Power panel: a Screensaver group replaces Automatic Screen Blank), built in a resolute chroot by `userpatches/gcc/rebuild-settings.sh`. | GPL-2.0-or-later (parts Expat, CC0-1.0, per Debian copyright) |
| `debs/rhythmbox/rhythmbox_3.5.1-1~pd3_arm64.deb` | `3.5.1-1~pd3` | GNOME release tarball `rhythmbox-3.5.1.tar.xz` from download.gnome.org (SHA-256 checked by the script) plus `userpatches/rhythmbox/patches/0001-prefer-dark-theme.patch`, every optional feature enabled, packaged as one .deb by `userpatches/rhythmbox/build-rhythmbox-deb.sh`. `userpatches/rhythmbox/SHA256SUMS` records the hashes of script, patch and resulting .deb. | GPL-2.0-or-later with the GStreamer plugin exception (upstream `COPYING`) |
| `debs/pipewire/pipewire_*`, `pipewire-bin`, `pipewire-pulse`, `pipewire-alsa`, `pipewire-jack`, `pipewire-audio`, `pipewire-audio-client-libraries`, `libpipewire-0.3-0t64`, `libpipewire-0.3-common`, `libpipewire-0.3-modules`, `libpipewire-0.3-modules-x11`, `libspa-0.2-modules`, `libspa-0.2-bluetooth`, `libspa-0.2-jack`, `libspa-0.2-libcamera`, `gstreamer1.0-pipewire` | `1.6.12-1~pd66` | Upstream PipeWire 1.6.12 (<https://gitlab.freedesktop.org/pipewire/pipewire>, tag `1.6.12`) with Debian's `pipewire 1.6.9-2` packaging (Utopia Maintenance Team), including its CVE-2026-14330 patch; rebuilt for Ubuntu resolute arm64 with a `~pd66` changelog entry, the same build options and binary packages as 6.5's `~pd55` (1.6.10). The complete source package is published with the Plaid Pi Plus 7.0 and 7.5 releases (`~pd55`: with 5.5) at <https://github.com/defcom5-rockchip/pi-desktop>; Debian's packaging: <https://salsa.debian.org/utopia-team/pipewire>. | MIT (Expat); some modules LGPL-2.1+/BSD per Debian copyright |
| `debs/pipewire/wireplumber_*`, `libwireplumber-0.5-0_*` | `0.5.18-1~pd55` | Debian unstable source package `wireplumber 0.5.18-1`, rebuilt for resolute arm64 against PipeWire 1.6.10 `~pd55` (`~pd55` changelog entry only); it runs unchanged with 1.6.12. Source: `https://deb.debian.org/debian/pool/main/w/wireplumber/wireplumber_0.5.18-1.dsc` / <https://salsa.debian.org/utopia-team/wireplumber>; also published with the Plaid Pi 5.5 release. | MIT (Expat) |
| `debs/media/librockchip-mpp1_*`, `librockchip-mpp-dev_*`, `librockchip-vpu1_*` | `1.5.0+git20260805.a8b19653+ds-0ubuntu1~rk1+pd35` | Rockchip Media Process Platform, upstream <https://github.com/rockchip-linux/mpp>, git `a8b19653` (2026-08-05) via the `~rk1` Ubuntu packaging maintained by Yi Ding (changelog entries from the ysp fork: VP9 show-existing fixes, vepu580 HEVC register fix), built by defcom5-rockchip for resolute with **nine patches** (eight are Plaid Pi's) as quilt patches on top of that packaging (no longer a plain rebuild): eight for AV1 — a padding-OBU tile-offset fix and the deferred reference refresh for stateless (VA-API) front ends that rockchip-vaapi uses since 3.5.0, with two new exported functions (`mpp_av1d_rkva_deferred_refresh()`, `mpp_av1d_rkva_enable()`; additive, soname unchanged), plus hardware film-grain synthesis switched on (not Plaid Pi's: the one-line fix that lukaszsobala posted in <https://github.com/rockchip-linux/mpp/issues/974>, merged upstream as `9b56348c` with nyanmisaka as its author) — and one for VP9 (the frame label wraps within 1..0xffff on every SoC, so RK3588 decodes VP9 on both cores with MPP's default number of frames in flight: the form Rockchip's reviewer asked for in <https://github.com/rockchip-linux/mpp/pull/976>, accepted by that reviewer). The complete source package (`.dsc`, `.orig` tarball, `.debian.tar.xz` with the patches and the `~rk1` `debian/` directory) is published with the Plaid Pi 6.0 release at <https://github.com/defcom5-rockchip/pi-desktop>. | Apache-2.0 |
| `debs/media/rockchip-vaapi_4.5.0-1_arm64.deb` | `4.5.0-1` | VA-API driver on top of MPP: <https://github.com/defcom5-rockchip/rockchip-vaapi> release 4.5.0 (<https://github.com/defcom5-rockchip/rockchip-vaapi/releases/tag/v4.5.0>; the .deb there has SHA-256 `c38258026413fc98aae4eeee538ba7c2492841b9fc8494f104b7a57a4ec6250e`, the same file as this input). A fork of Eduardo García-Mádico Portabella's `rockchip-vaapi` (copyright both), built for resolute against the MPP package above. | LGPL-2.1-or-later; carries GStreamer's AV1 bit writer (Intel, LGPL-2.0-or-later) in `src/av1/`. |
| `debs/media/mpv_0.42.0-1~pd4_arm64.deb`, `libmpv2_0.42.0-1~pd4_arm64.deb` | `0.42.0-1~pd4` | Upstream mpv 0.42.0 on Ubuntu resolute's `mpv 0.41.0-2ubuntu4` packaging, with the two patches in `userpatches/mpv/patches/` (zero-copy 8- and 10-bit video on the Mali driver) refreshed, DVD-Audio enabled, the native PipeWire audio output built in and Plaid Pi's `mpv.conf` as the packaged conffile; built by `userpatches/backports-2026-11/run-backports.sh` from `backports-2026-11/sources/mpv/`. Complete source: that `.dsc` + `.debian.tar.xz` with the upstream `mpv-0.42.0` tarball, published with the 6.5 release. | GPL-2.0-or-later as built (GPL-3.0-or-later as linked with libcdio, like Ubuntu's build); the patches LGPL-2.1-or-later |
| `debs/media/libplacebo387_7.387.0-1~pd2_arm64.deb` | `7.387.0-1~pd2` | libplacebo 7.387.0 (the version mpv 0.42 wants) on Debian experimental's `7.387.0-1` packaging, debhelper compat lowered to 13 and libdovi left out (26.04's `libdovi-dev` is unusable on arm64, and 26.04's own libplacebo has no libdovi either); built by the same script from `backports-2026-11/sources/libplacebo/`. | LGPL-2.1-or-later |
| `debs/media/libdvdread8t64_7.1.1-1~pd1_arm64.deb` | `7.1.1-1~pd1` | libdvdread 7.1.1 (DVD-Audio reading for mpv's `dvda://`) on Debian sid's `7.1.1-1` packaging, rebuilt for resolute; `backports-2026-11/sources/libdvdread/`. | GPL-2.0-or-later |
| `debs/gstreamer/*` (27 packages: `libgstreamer1.0-0`, `gstreamer1.0-plugins-base`/`-good`/`-bad`/`-ugly`, `gstreamer1.0-libav`, `gstreamer1.0-gl`, `-x`, `-alsa`, `-gtk3`, `-pulseaudio`, `-qt5`, `-qt6`, `-tools`, `-opencv`, `-plugins-extra`, the `libgstreamer-*1.0-0` libraries and the four `gir1.2-*` bindings) | `1.28.9-0ubuntu0~pd1` | Upstream GStreamer 1.28.9 (core, base, good, bad, ugly, libav) on Ubuntu resolute's `1.28.2` packaging: Ubuntu's 1.28.2 CVE patches dropped (all included upstream), one new symbol recorded, the `libgsthip-1.0` rename in bad's rules; built by `userpatches/backports-2026-11/run-backports.sh` from `backports-2026-11/sources/gst*/`. Replaces 6.0's `gst-plugins-good +pd1` (its FLAC seek fix is upstream since 1.28.8). Complete source: the six `.dsc` + `.debian.tar.xz` with the upstream tarballs, published with the 6.5 release. | LGPL-2.1-or-later (some plugins in ugly/bad GPL) |
| `debs/pro-updates/pro-updates_1.5.0_all.deb` | `1.5.0` | Pro Updates, the update window (`pro-updates`, `pro-updates-gui` and its root helper), by the Plaid Pi maintainer: <https://github.com/defcom5-rockchip/pro-updates>, tag `v1.5.0`. An architecture-independent Python/GTK package. | GPL-3.0-or-later |
| `firefox/ffmali/libpidesktop-ffmali.so.1` | 1.1 (sha256 `8c06cd25…`) | `libpidesktop-ffmali`, the library the Firefox launcher loads so the unmodified Firefox can use the hardware decoder's frames on the Mali driver (a refused `GR88`/`RG88` import is retried as `R16`; a plane imported as an integer texture is copied into a normalised one). Complete source next to it: `firefox/ffmali/libpidesktop-ffmali.c`, built by `firefox/ffmali/build.sh`; `firefox/ffmali/README` explains it. The image installs the source in `/usr/share/pi-desktop/firefox/`. Links dynamically against `libmali-hook` and libmali, which it neither contains nor modifies. Not part of Firefox; not made or endorsed by Mozilla. | LGPL-2.1-or-later |

### Pre-built, not rebuilt here

| Input | Version | Origin | Licence |
| --- | --- | --- | --- |
| `debs/media/librga2_*_arm64.deb` | `2.2.0+git20260725.26a50ef-0ubuntu1~rk1` | Rockchip RGA 2D engine library, upstream <https://github.com/rockchip-linux/linux-rga> (`librga-fork` git `26a50ef`), the `~rk1` Ubuntu packaging maintained by Yi Ding. Used as built by that packaging; no Plaid Pi change (no `pd` suffix). Unchanged since 4.0. | Apache-2.0 (bundled libdrm headers Expat; `debian/*` GPL-3+) |
| `debs/libmali-valhall-g610-g24p0-wayland-gbm_1.9-1_arm64.deb` | `1.9-1` | ARM Mali G610 (Valhall) userspace driver, release g24p0, Wayland + GBM variant, as packaged by Rockchip (`libmali` Debian packaging by Jeffy Chen, package maintainer Rockchip; `Homepage: https://github.com/rockchip-linux/libmali`, mirrored as the `libmali` branch of <https://github.com/JeffyCN/mirrors>). Contains the proprietary driver libraries (`libmali.so`, EGL/GLES/OpenCL/Vulkan/GBM front-ends), the Mali CSF firmware `mali_csffw.bin`, and the GPL `libmali-hook`. The recipe pins the package with `apt-mark hold`. Unchanged since 4.0. | Driver and firmware: **ARM End User Licence Agreement** (proprietary; the EULA text is in the package's `copyright` file, `LES-PRE-20769`). `hook/`, `meson`, scripts: GPL-2.0-or-later. |
| `gpu/libmali-hook.so.1.9.0` | sha256 `6ae43aa0…` | The `libmali-hook` shared library from the libmali source tree above (GPL-2.0-or-later; the notice in `hook.c` names Rockchip Electronics Co., Ltd, the package's copyright file Jeffy Chen), rebuilt with `userpatches/overlay/pidesktop/gpu/0001-libmali-hook-EGL_EXT_device_query-shim-for-Firefox-gfxtest.patch` (a minimal `EGL_EXT_device_query` shim so Firefox's graphics probe accepts the blob). `customize-image.sh` diverts the package's copy and installs this one in its place. The patch is the complete Plaid Pi change; the hook's own source is `hook/` in the libmali repository. Unchanged since 4.0. | GPL-2.0-or-later |
| `usr/share/pi-desktop/screensaver/plaid-penguin-drop.mp4` | 60 s, 3840×2160, H.264 30 fps | Plaid Pi screensaver video (penguins under plaid parachutes), original artwork by defcom5-rockchip; see `ARTWORK.md`. Unchanged since 4.0. | CC BY-SA 4.0 |

## Other components: boot blobs, firmware, browsers and the base system

| Component | Where it comes from | Licence |
| --- | --- | --- |
| Rockchip boot blobs (DDR init, BL31/`rkbin`) | Orange Pi 5 Plus: `rk3588_ddr_lp4_2112MHz_lp5_2400MHz_v1.24.bin` and `rk3588_bl31_v1.56.elf` from <https://github.com/rockchip-linux/rkbin> (commit in `userpatches/rkbin/SOURCE.txt`), pre-built inputs here, with that repository's licence file from the same commit in `userpatches/rkbin/LICENSE` (the `inputs-7.0` and `inputs-7.5` releases carry the same file next to the two blobs, as `rkbin-LICENSE`; until 2026-12-08 they carried the older text from Armbian's rkbin in its place, as `rkbin-LICENSE.TXT`). Orange Pi 5B and 5: Armbian's pair, pulled by the Armbian framework from <https://github.com/armbian/rkbin>. BL31 is Rockchip's build of Arm Trusted Firmware-A (the v1.56 file's version string is `v2.3-975-g6c06d3bad`); TF-A itself is BSD-3-Clause. | 5 Plus pair: the licence of rockchip-linux/rkbin (`userpatches/rkbin/LICENSE`: use, copying and distribution allowed; no reverse engineering; notices stay). 5B and 5 pair: the "Binary Software License Agreement" that Armbian's rkbin carries as `LICENSE.TXT` (<https://github.com/armbian/rkbin/blob/master/LICENSE.TXT>: binary form only; not "on a standalone basis" but "in conjunction with platforms incorporating Rockchip integrated circuits"; no modification or reverse engineering; notices stay; a copy of the agreement with each distribution). These are summaries: read the two files. |
| Pure Audio (`overlay/pidesktop/pure-audio/`) | The app's repository at the commit in `SOURCE-COMMIT`, copied into the overlay; its guide `Pure-Audio-Guide.pdf` is a pre-built input (made from the guide's HTML with Chrome's print-to-PDF). | MIT (`overlay/pidesktop/pure-audio/LICENSE`) |
| `Playing-DVDs-and-Blu-rays.pdf` | Printed from `userpatches/docs/playing-discs.html` (in this repository) with Chrome's print-to-PDF; a pre-built input. | GPL-3.0-or-later, like the recipe |
| AP6275P WiFi/Bluetooth firmware and NVRAM | `armbian-firmware` (Armbian's firmware package). `customize-image.sh` diverts `nvram_AP6275P.txt` and appends three `btc_params` coexistence lines. | Proprietary vendor firmware, as Armbian's `armbian-firmware` package distributes it |
| Chromium (`xtradeb/apps` PPA) | Installed from the PPA at build time, pinned above Ubuntu's; `etc/chromium.d/pidesktop-vaapi` adds the VA-API flags. | BSD-3-Clause |
| Firefox (`mozillateam/ppa` PPA) | **Not in the image** (Mozilla's distribution policy covers unaltered copies only). The "Firefox" launcher runs `pidesktop-get firefox`, which installs the Mozilla Team build from the PPA on the user's machine, unmodified, and then applies the pieces staged from `overlay/pidesktop/firefox/` (a launcher that loads `libpidesktop-ffmali`, VA-API prefs, neutral policy). | MPL-2.0 |
| Google Chrome | **Not in the image.** The "Google Chrome" launcher runs `pidesktop-chrome`, which offers to download Chrome from Google's signed repository on the user's own machine (Google's terms forbid redistribution). | Google Chrome Terms of Service (user-accepted at download) |
| Ubuntu base, GNOME, Armbian BSP | Ubuntu archive / built by the framework. Plaid Pi renames the product in `/etc/os-release`, the MOTD and `/etc/issue`, removes Armbian's `armbian-config`, `armbian-zsh` and Plymouth theme, and keeps the Armbian BSP (boot scripts, first-login). | Per package; Ubuntu and Armbian trademark policies apply to the names and logos |

## Gaps the maintainer should close before publishing

- **MPP source package**: closed since 5.0. The `+pd35` packages are no longer a plain rebuild (nine patches, see
  the table), and the complete source package — `.dsc`, `.orig` tarball and the `.debian.tar.xz` that holds the
  `~rk1` packaging and the nine patches — is published with the Plaid Pi 6.0, 6.5 and Plaid Pi Plus 7.0 and 7.5 releases at
  <https://github.com/defcom5-rockchip/pi-desktop>. The patches and `debian/` directory are not duplicated in this
  repository; the source package is the record.
- **librga2**: the `~rk1` binary was taken as built; record the PPA/build it was downloaded from.
- **libmali hook**: the libmali git commit the hook was built from is not recorded; the patch applies to the
  `hook/` sources of the 1.9 packaging. Record the commit (or attach the exact `hook.c` used) so the GPL
  "complete corresponding source" for `libmali-hook.so.1.9.0` is unambiguous.
- **libmali redistribution**: ARM's EULA governs the driver libraries and firmware. Rockchip and several
  distributions ship this package, but confirm that the EULA's redistribution terms are acceptable for a public
  image before the release goes out, or move the libmali .deb to a download-on-first-boot step.
- **Screensaver video generator**: the script that renders `plaid-penguin-drop.mp4` is not in this
  repository; CC BY-SA asks only for attribution and share-alike of the work itself, but publishing the
  generator would make the artwork reproducible.

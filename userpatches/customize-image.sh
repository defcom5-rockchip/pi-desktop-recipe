#!/bin/bash
# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright (C) 2026 defcom5-rockchip (Pi-Desktop). See LICENSE in the recipe repository.
# Plaid Pi 9.0 layer — runs as root inside the arm64 rootfs chroot at the end of Armbian's customize step.
# Args: RELEASE LINUXFAMILY BOARD BUILD_DESKTOP. Overlay (userpatches/overlay) is bind-mounted read-only at /tmp/overlay.
RELEASE=$1; LINUXFAMILY=$2; BOARD=$3; BUILD_DESKTOP=$4
OV=/tmp/overlay/pidesktop
PDV="${PIDESKTOP_VERSION:-$(cat /etc/pi-desktop-release 2>/dev/null)}"; PDV="${PDV:-9.0}"   # set by the config hook pre_customize_image__pidesktop_version
# The product name the image shows: "Plaid Pi" and, for the Orange Pi 5 Plus edition, "Plaid Pi Plus" (6.5). /etc/pi-desktop-name
# carries it for the os-release keeper, which re-applies the name after every package run.
PDNAME="Plaid Pi"; [[ ${BOARD:-} == orangepi5-plus ]] && PDNAME="Plaid Pi Plus"
PDDE=$(cat /etc/pi-desktop-desktop 2>/dev/null); PDDE=${PDDE:-gnome}   # gnome or kde, written by the same hook (PIDESKTOP_DESKTOP)
GPU=$(cat /etc/pi-desktop-gpu 2>/dev/null); GPU=${GPU:-${PIDESKTOP_GPU_STACK:-mali}}   # mali | panthor | mesa, written by the same hook (PIDESKTOP_GPU_STACK)
export DEBIAN_FRONTEND=noninteractive APT_LISTCHANGES_FRONTEND=none
# dpkg must never stop at a conffile prompt in here (no stdin): keep the installed version of a changed conffile.
# Lesson of the 2026-10-18 bake: xtradeb's Chromium 155 shipped a new /etc/chromium/master_preferences, Armbian's
# branding had replaced the installed one, dpkg asked Y/I/N/O/D/Z, got EOF, left chromium unconfigured, and every
# apt step after it failed ("Errors were encountered while processing: chromium").
printf 'Dpkg::Options { "--force-confdef"; "--force-confold"; };\n' > /etc/apt/apt.conf.d/99-pidesktop-build
trap 'rm -f /etc/apt/apt.conf.d/99-pidesktop-build' EXIT
log() { echo "I: [pi-desktop] $*"; }
warn() { echo "W: [pi-desktop] $*" >&2; }
# safe_purge PKG... — purge only if apt would remove exactly the named packages and nothing else. Lesson of the first
# 4.0 bake (2026-10-03): `apt-get purge -y ubuntu-wallpapers` silently took gnome-shell, gdm3 and the session with it
# (Ubuntu's gnome-shell Depends on ubuntu-wallpapers) and the image booted to a root console. Never purge blind again.
safe_purge() {
	local want=() extra sim p
	for p in "$@"; do dpkg -s "$p" >/dev/null 2>&1 && want+=("$p"); done
	[[ ${#want[@]} -gt 0 ]] || { log "purge: none of [$*] installed"; return 0; }
	sim=$(apt-get -s purge "${want[@]}" 2>&1 | awk '/^(Remv|Purg) /{print $2}' | sed 's/:.*//' | sort -u)   # purge prints Purg, remove prints Remv
	extra=$(comm -23 <(printf '%s\n' "$sim") <(printf '%s\n' "${want[@]}" | sort -u))
	missing=$(comm -13 <(printf '%s\n' "$sim") <(printf '%s\n' "${want[@]}" | sort -u))
	if [[ -n $extra || -n $missing ]]; then
		warn "purge of [${want[*]}] REFUSED — simulation listed [$(echo $sim)]; extra: [$(echo $extra)] not listed: [$(echo $missing)]"
		return 1
	fi
	apt-get purge -y -qq "${want[@]}" >/dev/null 2>&1 && log "purged: ${want[*]}" || { warn "purge of [${want[*]}] failed"; return 1; }
}

# KDE edition look (2026-10-28): our own Plasma look-and-feel package on Breeze Dark (overlay kde/), a "Plaid Pi Dark"
# colour scheme = Breeze Dark with the Plaid orange (232,80,32) in place of Breeze blue (61,174,233), the Plaid wallpaper
# as a wallpaper package, Plaid Pi's launchers in the panel, and the same wallpaper on the lock and SDDM screens.
# Read against Armbian's 26.04 5 Plus KDE image (Plasma 6.6.6): Breeze Dark ships contents/{defaults,layouts,previews},
# no /etc/xdg KDE files exist, BreezeDark.colors carries the blue 24 times, the SDDM Breeze theme reads theme.conf.user.
pidesktop_kde_look() {
	local BD=/usr/share/plasma/look-and-feel/org.kde.breezedark.desktop
	local PP=/usr/share/plasma/look-and-feel/org.plaidpi.desktop CS=/usr/share/color-schemes KO="$OV"/kde
	[[ -d $BD ]] || { warn "KDE look: Breeze Dark look-and-feel missing — Plaid look NOT applied (nor the 18 px pointer or SDDM theme)"; return 0; }
	rm -rf "$PP"; install -d "$PP/contents/layouts"
	install -m0644 "$KO"/look-and-feel/org.plaidpi.desktop/metadata.json "$PP/metadata.json"
	install -m0644 "$KO"/look-and-feel/org.plaidpi.desktop/contents/defaults "$PP/contents/defaults"
	install -m0644 "$KO"/look-and-feel/org.plaidpi.desktop/contents/layouts/org.kde.plasma.desktop-layout.js "$PP/contents/layouts/"
	[[ -d $BD/contents/previews ]] && cp -r "$BD/contents/previews" "$PP/contents/"
	if [[ -f $CS/BreezeDark.colors ]]; then
		sed -e 's/61,174,233/232,80,32/g' -e 's/29,153,243/240,120,70/g' -e 's/30,87,116/116,40,16/g' \
			-e 's/^Name=.*/Name=Plaid Pi Dark/' -e '/^Name\[/d' -e 's/^ColorScheme=BreezeDark$/ColorScheme=PlaidPiDark/' "$CS/BreezeDark.colors" > "$CS/PlaidPiDark.colors"
		chmod 0644 "$CS/PlaidPiDark.colors"
	else
		warn "KDE look: BreezeDark.colors missing — the accent stays Breeze blue"
	fi
	install -d /usr/share/wallpapers/PlaidPi/contents/images
	install -m0644 "$KO"/wallpapers/PlaidPi/metadata.json /usr/share/wallpapers/PlaidPi/metadata.json
	ln -sfn /usr/share/backgrounds/pi-desktop/penguin-drop-plaid-v2-3840x2160.png /usr/share/wallpapers/PlaidPi/contents/images/3840x2160.png
	install -Dm0644 "$KO"/xdg/kdeglobals /etc/xdg/kdeglobals
	install -Dm0644 "$KO"/xdg/kscreenlockerrc /etc/xdg/kscreenlockerrc
	# Pointer 18 px (Breeze's 24 is too big at 4K, 2026-11-01): system default for every account + the same on the SDDM login screen.
	install -Dm0644 "$KO"/xdg/kcminputrc /etc/xdg/kcminputrc
	install -Dm0644 "$KO"/sddm/10-plaid-pointer.conf /etc/sddm.conf.d/10-plaid-pointer.conf
	[[ -d /usr/share/sddm/themes/breeze ]] && install -m0644 "$KO"/sddm/theme.conf.user /usr/share/sddm/themes/breeze/theme.conf.user
	# Armbian's skel ships a Plasma layout; Plasma keeps a skel layout whose activity it can match and only falls back
	# to the look-and-feel layout (ours) when it cannot. Remove it so every new user gets ours.
	rm -f /etc/skel/.config/plasma-org.kde.plasma.desktop-appletsrc
	chown -R root:root "$PP" /usr/share/wallpapers/PlaidPi
	log "KDE look: org.plaidpi.desktop (Breeze Dark + Plaid orange $(grep -c '232,80,32' "$CS/PlaidPiDark.colors" 2>/dev/null) times + wallpaper + panel launchers), lock + SDDM wallpaper"
}

[[ "$RELEASE" == "resolute" ]] || { warn "customize-image: RELEASE=$RELEASE, this layer is written for resolute — skipping"; exit 0; }

# ---------------------------------------------------------------- apt: ports over https, universe on
for f in /etc/apt/sources.list /etc/apt/sources.list.d/*.sources /etc/apt/sources.list.d/*.list; do
	[[ -f $f ]] && sed -i 's|http://ports.ubuntu.com|https://ports.ubuntu.com|g' "$f"
done
apt-get update -qq || warn "apt update failed (https ports?)"

# ---------------------------------------------------------------- security: the day's Ubuntu updates, not the cache's
# Armbian upgrades the base packages only when it CREATES a rootfs cache (rootfs-create.sh: one `apt-get upgrade`);
# every build in the following weeks reuses that cache as it was. Measured 2026-11-06: the 2026-11-04 image, built from a
# 2026-11-01 cache, shipped 12 packages behind resolute-security (apt, pcre2, ca-certificates, net-snmp, tornado).
# Only Ubuntu's own sources are consulted here (the PPAs are added later in this script; Armbian's repo is explicitly
# left out), so the kernel, u-boot, firmware and BSP packages cannot be touched by this step.
before=$(dpkg-query -W -f='${Package} ${Version}\n' | sort)
if apt-get -y -qq -o Dir::Etc::SourceList=/etc/apt/sources.list.d/ubuntu.sources -o Dir::Etc::SourceParts=/dev/null \
	dist-upgrade >/dev/null 2>&1; then
	after=$(dpkg-query -W -f='${Package} ${Version}\n' | sort)
	log "ubuntu updates at build time: $(comm -13 <(echo "$before") <(echo "$after") | wc -l) package(s) changed: $(comm -13 <(echo "$before") <(echo "$after") | awk '{print $1}' | tr '\n' ' ')"
else
	warn "ubuntu dist-upgrade at build time failed; the image carries the rootfs cache's package versions"
fi

# ---------------------------------------------------------------- audio: ONE server (pipewire), not two (ary11 deadlock)
# configng gnome.yaml keeps pulseaudio in the resolute block (only trixie/forky/sid swap to pipewire).
# The purge takes pulseaudio-utils (pactl) with it; it is reinstalled below — pactl is a client only (no daemon) and
# pidesktop-headphone-follow needs it (test2 first boot: jack following silently dead without it). rtkit = RT for PipeWire.
apt-get purge -y -qq pulseaudio pulseaudio-module-bluetooth pulseaudio-utils 2>/dev/null || true
apt-get install -y -qq --no-install-recommends pipewire pipewire-pulse pipewire-audio pipewire-jack pipewire-alsa \
	wireplumber libspa-0.2-bluetooth libspa-0.2-jack alsa-ucm-conf alsa-utils gstreamer1.0-pipewire \
	pulseaudio-utils rtkit >/dev/null \
	|| warn "pipewire stack install had errors"
# Real-time for the WHOLE GNOME session (measured and verified on the development board, 2026-10-07): pam_limits only reaches the PAM
# login leader; gnome-shell, PipeWire and every dock-launched app hang off `systemd --user`, whose RLIMIT_RTPRIO was 0/0.
# So Chrome's AudioOutputDevice ran SCHED_OTHER (chirps under load) and PipeWire fell back to rtkit's RR 20 instead of its
# configured FIFO 88 (module-rt needs BOTH rt.prio and nice.level permitted). The @pipewire group/limits.d route does
# nothing here. This drop-in is inherited by the entire session. Watch item: the Mali blob's event thread takes RR 95.
mkdir -p /etc/systemd/system/user@.service.d
cat > /etc/systemd/system/user@.service.d/pidesktop-realtime.conf <<-'U'
	[Service]
	LimitRTPRIO=95
	LimitMEMLOCK=infinity
	LimitNICE=-15
U
log "realtime: user@.service drop-in (RTPRIO 95, NICE -15, MEMLOCK inf)"
# Browser profiles in RAM (profile-sync-daemon) lost on reboot (measured on the development board, 2026-10-24): two causes.
# 1) Ubuntu's systemd caps user-session shutdown at 5 s (/usr/lib/systemd/system/user@.service.d/timeout.conf); psd's
#    copy-back of a few hundred MB took 7 s and was SIGKILLed half-written. 60 s = half systemd's own 120 s for user@.
# 2) psd-resync.service owns the fuse-overlayfs processes and is stopped BEFORE psd.service (After=psd.service), so its
#    default KillMode=control-group killed the overlays and psd's copy-back aborted at the first missing profile.
cat > /etc/systemd/system/user@.service.d/zz-pidesktop-psd-timeout.conf <<-'U'
	[Service]
	TimeoutStopSec=60
U
mkdir -p /etc/systemd/user/psd-resync.service.d
cat > /etc/systemd/user/psd-resync.service.d/10-pidesktop-keep-overlays.conf <<-'U'
	[Service]
	KillMode=process
U
log "psd: user@ stop timeout 60 s + psd-resync KillMode=process (RAM profiles survive reboot)"
if ls "$OV"/debs/pipewire/*.deb >/dev/null 2>&1; then
	# PipeWire 1.6.12 + WirePlumber 0.5.18 (upstream 1.6.12 on Debian's 1.6.9-2 packaging as ~pd66 + Debian's 0.5.18-1 as ~pd55,
	# rebuilt for resolute arm64; 6.5 shipped 1.6.10 ~pd55, 5.0 shipped 1.6.9/0.5.17 ~pd31) — ABI-compatible bugfix bump over Ubuntu's 1.6.2/0.5.13
	apt-get install -y -qq --allow-downgrades "$OV"/debs/pipewire/*.deb >/dev/null \
		&& log "pipewire/wireplumber from overlay: $(dpkg-query -W -f='${Version}' pipewire) / $(dpkg-query -W -f='${Version}' wireplumber)" \
		|| warn "overlay pipewire debs failed to install — image stays on stock $(dpkg-query -W -f='${Version}' pipewire)"
	for p in pipewire pipewire-bin libpipewire-0.3-0t64 libpipewire-0.3-modules libspa-0.2-modules libspa-0.2-bluetooth pipewire-pulse pipewire-audio pipewire-jack pipewire-alsa wireplumber libwireplumber-0.5-0; do
		dpkg -s "$p" >/dev/null 2>&1 && apt-mark hold "$p" >/dev/null 2>&1
	done
else
	log "no overlay pipewire debs — stock $(dpkg-query -W -f='${Version}' pipewire 2>/dev/null)"
fi
# GStreamer 1.28.9 (6.5; was 1.28.2 with our +pd1 FLAC fix): upstream's latest stable on Ubuntu 26.04's 1.28.2 packaging,
# rebuilt as 1.28.9-0ubuntu0~pd1 (core, base, good, bad, ugly, libav). Carries the FLAC seek fix (ef0f9938, 1.28.8) that
# +pd1 backported, the decodebin3 crash fix and two security advisories (SA-2026-0049/0074). Tested on both boards
# (the 5B test board 2026-11-08: 273 plugins, FLAC seek 2/2; the 5 Plus 2026-11-13: 273 plugins). Only packages already installed are
# replaced, all in one transaction so versions never mix. NOT held: ~pd1 sorts below a future Ubuntu 1.28.9 SRU.
# A function, run here and again after the last package install (Rhythmbox pulls gstreamer1.0-libav, Brasero and others
# can pull more GStreamer packages from Ubuntu at 1.28.2): the second pass lifts anything added in between.
install_gst_overlay() {
if ls "$OV"/debs/gstreamer/*.deb >/dev/null 2>&1; then
	gstdebs=()
	for d in "$OV"/debs/gstreamer/*.deb; do
		dpkg -s "$(dpkg-deb -f "$d" Package)" >/dev/null 2>&1 && gstdebs+=("$d")
	done
	if [[ ${#gstdebs[@]} -gt 0 ]]; then
		apt-get install -y -qq --no-install-recommends "${gstdebs[@]}" </dev/null >/dev/null \
			&& log "GStreamer from overlay: $(dpkg-query -W -f='${Version}' libgstreamer1.0-0) (${#gstdebs[@]} packages)" \
			|| warn "overlay GStreamer 1.28.9 debs failed to install — stock $(dpkg-query -W -f='${Version}' libgstreamer1.0-0)"
	fi
fi
}
install_gst_overlay
install -d /etc/pipewire/pipewire.conf.d /etc/wireplumber/wireplumber.conf.d
# install -o root, never cp -a: the overlay is owned by the build user (uid 1000), which is the desktop user on the
# image — cp -a left six /etc files user-writable on test3 (incl. modprobe.d = root code exec on module load).
install -m0644 -o root -g root "$OV"/etc/pipewire/pipewire.conf.d/*.conf -t /etc/pipewire/pipewire.conf.d/ 2>/dev/null
install -m0644 -o root -g root "$OV"/etc/wireplumber/wireplumber.conf.d/*.conf -t /etc/wireplumber/wireplumber.conf.d/ 2>/dev/null
# rtkit for the audio group whatever the login timing (GDM starts PipeWire ~9 s before the seat session → polkit said no)
install -Dm0644 -o root -g root "$OV"/etc/polkit-1/rules.d/60-pidesktop-rtkit-audio.rules /etc/polkit-1/rules.d/60-pidesktop-rtkit-audio.rules \
	&& log "polkit: rtkit allowed for group audio (PipeWire RT independent of login timing)" || warn "rtkit polkit rule missing"
# GUI password prompts (found on the test7 eMMC, 2026-09-27): polkit >= 126 runs its agent helper through
# polkit-agent-helper.socket, and that helper needs SO_PEERPIDFD (Linux 6.5+). The 6.1 vendor kernel lacks it, so every
# helper exits 1 ("Pidfd not supported on this platform"); GNOME Shell retries without end and never draws the password
# box. Every pkexec / Settings / Software prompt hangs, and ~45 min of retries (systemd at 59 % CPU) locked up the desktop.
# Mask the socket so libpolkit-agent falls back to the classic helper, and make that helper setuid via dpkg-statoverride
# (survives polkitd upgrades). Proven live on the development board. UNDO both on a >= 6.5 kernel, where the socket route is the safer one.
PAH=/usr/lib/polkit-1/polkit-agent-helper-1
if [[ -x $PAH && -e /usr/lib/systemd/system/polkit-agent-helper.socket ]]; then
	systemctl mask polkit-agent-helper.socket >/dev/null 2>&1 || true
	dpkg-statoverride --list "$PAH" >/dev/null 2>&1 || dpkg-statoverride --update --add root root 4755 "$PAH"
	[[ -u $PAH && $(readlink /etc/systemd/system/polkit-agent-helper.socket) == /dev/null ]] \
		&& log "polkit: setuid agent helper, socket masked (6.1 kernel has no SO_PEERPIDFD)" \
		|| warn "polkit: agent-helper fix incomplete — GUI password prompts will hang"
fi
systemctl --global enable pipewire pipewire-pulse wireplumber >/dev/null 2>&1 || true
systemctl --global mask pulseaudio.service pulseaudio.socket >/dev/null 2>&1 || true
dpkg -l | grep -q '^ii  pulseaudio ' && warn "pulseaudio STILL installed" || log "audio: pipewire $(dpkg-query -W -f='${Version}' pipewire) + wireplumber $(dpkg-query -W -f='${Version}' wireplumber), pulseaudio gone"

# ---------------------------------------------------------------- GPU userspace (THE test): libmali G610 g24p0 on kbase g29p1
if [[ "$GPU" == "mali" ]]; then
	MALI=$(ls "$OV"/debs/libmali-valhall-g610-g24p0-wayland-gbm_*_arm64.deb 2>/dev/null | sort -V | tail -1)   # wayland-gbm: the x11 variant segfaults in eglGetDisplay(wl_display*) (Firefox probe)
	if [[ -n $MALI ]]; then
		apt-get install -y -qq "$MALI" >/dev/null && log "libmali: $(dpkg-query -W -f='${Package} ${Version}' 'libmali-valhall-g610-*')" || warn "libmali install FAILED"
		ldconfig
		# Firefox's graphics probe hard-requires EGL_EXT_device_query, which no Mali blob has: JeffyCN libmali-hook + a
		# device-query shim (v1, sha 6ae43aa0…, patch in overlay/gpu). NEVER ship an instrumented hook — it crashed the gdm greeter.
		HOOK=/usr/lib/aarch64-linux-gnu/libmali-hook.so.1.9.0
		if [[ -f "$OV"/gpu/libmali-hook.so.1.9.0 && -f $HOOK ]]; then
			# Park the stock hook OUTSIDE the library directory. 4.0 parked it beside the shim as "$HOOK.libmali": same soname,
			# same dir, and ldconfig resolved libmali-hook.so.1 to the stock file — the shim shipped but never loaded, so
			# Firefox decoded everything in software (found 2026-10-05). ldconfig does not scan subdirectories.
			mkdir -p /usr/lib/pidesktop/diverted
			dpkg-divert --quiet --add --rename --divert /usr/lib/pidesktop/diverted/libmali-hook.so.1.9.0.libmali "$HOOK" \
				&& install -m0644 "$OV"/gpu/libmali-hook.so.1.9.0 "$HOOK" && ldconfig
			[[ "$(readlink -f /usr/lib/aarch64-linux-gnu/libmali-hook.so.1)" == "$HOOK" ]] \
				|| warn "libmali-hook: soname does not resolve to the shim ($(readlink -f /usr/lib/aarch64-linux-gnu/libmali-hook.so.1))"
			log "libmali-hook: device-query shim installed ($(sha256sum "$HOOK" | cut -c1-12))"
			apt-mark hold "$(dpkg-query -W -f='${Package}' 'libmali-valhall-g610-*-wayland-gbm' 2>/dev/null)" >/dev/null 2>&1   # a repo libmali must not replace the tested blob
		else
			warn "libmali-hook shim NOT installed — Firefox will run in software"
		fi
		# glvnd may still pick Mesa's EGL for some clients; publish the Mali ICD alongside so EGL_PLATFORM lookups find it
		install -d /usr/share/glvnd/egl_vendor.d
		[[ -f /usr/share/glvnd/egl_vendor.d/00_mali.json ]] || cat > /usr/share/glvnd/egl_vendor.d/00_mali.json <<-'J'
			{ "file_format_version" : "1.0.0", "ICD" : { "library_path" : "/usr/lib/aarch64-linux-gnu/mali/libEGL.so.1" } }
		J
	else
		warn "PIDESKTOP_GPU_STACK=mali but no libmali deb in overlay — image will fall to llvmpipe"
	fi
elif [[ "$GPU" == "panthor" ]]; then
	# Panthor + Mesa (the KDE edition, see config-pidesktop3.conf): the vendor kernel carries the mainline Panthor driver as a
	# module and a device-tree overlay that moves the GPU node from kbase to it; Ubuntu's Mesa 26 has panthor (GL) and panvk
	# (Vulkan 1.4); the firmware comes with armbian-firmware. No libmali, no shim, no ld.so/glvnd overrides: stock Mesa is the
	# whole GPU user space. Proven by hand on the 5B KDE test card 2026-10-29 (KWin composites on the GPU, Qt/Chrome/Firefox on
	# the GPU, Firefox 4K60 AV1 1.6 % dropped and Chrome 1.25 %, both on the VPU). The 10-16 GNOME trial dropped 83 % in Firefox
	# and is unexplained; the GNOME edition stays on mali.
	safe_purge 'libmali-valhall-g610-*' 2>/dev/null || true
	apt-get install -y -qq --no-install-recommends libgl1-mesa-dri libegl-mesa0 mesa-vulkan-drivers >/dev/null || warn "panthor: Mesa packages failed to install"
	[[ -f /usr/lib/aarch64-linux-gnu/dri/panthor_dri.so ]] && log "panthor: Mesa $(dpkg-query -W -f='${Version}' libgl1-mesa-dri) with panthor_dri" || warn "panthor: Mesa has no panthor_dri.so — the desktop will run on llvmpipe"
	[[ -f /usr/share/vulkan/icd.d/panfrost_icd.json ]] || warn "panthor: no panvk Vulkan ICD (mesa-vulkan-drivers)"
	[[ -f /lib/firmware/arm/mali/arch10.8/mali_csffw.bin ]] && log "panthor: GPU firmware present (armbian-firmware)" || warn "panthor: /lib/firmware/arm/mali/arch10.8/mali_csffw.bin MISSING — the GPU will not start"
	ls /lib/modules/*/kernel/drivers/gpu/drm/panthor/panthor.ko* >/dev/null 2>&1 && log "panthor: kernel module present" || warn "panthor: no panthor.ko in the kernel — check the kernel config"
	ls /boot/dtb/rockchip/overlay/rockchip-rk3588-panthor-gpu.dtbo >/dev/null 2>&1 || warn "panthor: overlay rockchip-rk3588-panthor-gpu.dtbo not found under /boot/dtb — the GPU node would stay on kbase"
	for f in /boot/armbianEnv.txt /usr/share/armbian/armbianEnv.txt; do
		[[ -f $f ]] || continue
		if grep -q '^overlays=' "$f"; then sed -i '/^overlays=/ {/panthor-gpu/! s/$/ panthor-gpu/}' "$f"; else echo 'overlays=panthor-gpu' >> "$f"; fi
		log "$f: $(grep ^overlays= "$f")"
	done
	# vgem at every boot (8.0): rockchip-vaapi 5.0.0 puts a vgem write fence on the AV1 buffers Chrome/Chromium import, so the
	# browser composites only finished pictures (KI-16); it has to be loaded before the browser starts. Panthor edition only:
	# the fence was measured on Mesa Panthor, not on Arm's Mali driver. The module is in the kernel package (CONFIG_DRM_VGEM=m).
	mkdir -p /etc/modules-load.d && printf 'vgem\n' > /etc/modules-load.d/vgem.conf && chmod 0644 /etc/modules-load.d/vgem.conf
	ls /lib/modules/*/kernel/drivers/gpu/drm/vgem/vgem.ko* >/dev/null 2>&1 && log "panthor: vgem module present, loaded at boot (modules-load.d/vgem.conf)" || warn "panthor: no vgem.ko in the kernel (CONFIG_DRM_VGEM) — the AV1 write fence will be off"
else
	log "GPU stack = $GPU (stock Mesa left alone; expect llvmpipe on the vendor kernel — control build)"
fi
# All GPU stacks: the VA-API driver allocates from dma_heap, and the greeters need the render node.
# Ubuntu's gdm greeter runs as dynamic users; uaccess ACLs are the only thing that reaches them (seeed's finding:
# otherwise mutter dies "Failed to create gbm device" -> "No GPUs found").
cat > /etc/udev/rules.d/50-mali-dma-heap.rules <<-'R'
	SUBSYSTEM=="dma_heap", GROUP="render", MODE="0660", TAG+="uaccess"
	SUBSYSTEM=="drm", KERNEL=="renderD*", TAG+="uaccess"
	KERNEL=="mali0", GROUP="render", MODE="0660", TAG+="uaccess"
R
for u in gdm Debian-gdm sddm; do id "$u" >/dev/null 2>&1 && usermod -aG render,video "$u"; done   # sddm: the KDE greeter
# X11 fallback sessions: modesetting on rockchip DRM
install -d /etc/X11/xorg.conf.d
cat > /etc/X11/xorg.conf.d/10-rockchip-kms.conf <<-'X'
	Section "OutputClass"
	    Identifier "RockchipDRM"
	    MatchDriver "rockchip"
	    Driver "modesetting"
	    Option "PrimaryGPU" "yes"
	EndSection
X

# ---------------------------------------------------------------- decode: patched MPP (+ matching -dev), rockchip-vaapi 7.5.0, Pi-Desktop's mpv + our conf
apt-get install -y -qq --no-install-recommends libva2 libva-drm2 libva-wayland2 libva-x11-2 vainfo libdrm2 mpv ffmpeg v4l-utils >/dev/null || warn "media base install had errors"
if ls "$OV"/debs/media/*.deb >/dev/null 2>&1; then
	# The decode stack (MPP, librga, rockchip-vaapi) in one transaction; Pi-Desktop's mpv in its own, so a problem with
	# it can never take the driver down with it.
	# mpv 0.42 (6.5): mpv, libmpv2 and its two new libraries (libplacebo387, libdvdread 7.1.1 for DVD-Audio) go in together,
	# after the decode stack: libmpv2 alone would make apt remove Ubuntu's mpv 0.41 in between.
	media_debs=$(ls "$OV"/debs/media/*.deb | grep -v -E '/(mpv|libmpv2|libplacebo[0-9]*|libdvdread[0-9a-z]*)_')
	mpv_deb=$(ls "$OV"/debs/media/mpv_*.deb 2>/dev/null | sort -V | tail -1)
	mpv_libs=$(ls "$OV"/debs/media/libmpv2_*.deb "$OV"/debs/media/libplacebo[0-9]*_*.deb "$OV"/debs/media/libdvdread[0-9a-z]*_*.deb 2>/dev/null)
	# One file per package, or the bake stops: with two versions side by side (an rc next to its final) `ls` order
	# decided which one apt installed, and the rc won (review 2026-10-19). Retire old debs to debs/superseded/.
	_dups=$(for f in $media_debs $mpv_libs; do dpkg-deb -f "$f" Package; done | sort | uniq -d)
	[[ -z $_dups ]] || { echo "E: [pi-desktop] two debs for the same package in overlay/debs/media: $_dups — move the old one to debs/superseded/" >&2; exit 1; }
	apt-get install -y -qq --allow-downgrades $media_debs >/dev/null && log "media debs: $(echo "$media_debs" | xargs -n1 basename | sed 's/_arm64.deb//' | tr '\n' ' ')" || warn "media overlay debs failed"
	if [[ -n "$mpv_deb" ]]; then
		# Ubuntu's mpv (installed above) has its pristine conffile at this point, so dpkg replaces it without a prompt;
		# the overlay copy is installed afterwards, so dpkg's conffile choice here does not matter.
		apt-get install -y -qq --allow-downgrades -o Dpkg::Options::=--force-confnew "$mpv_deb" $mpv_libs >/dev/null \
			&& log "mpv: $(basename "$mpv_deb" _arm64.deb) with $(echo "$mpv_libs" | xargs -rn1 basename | sed 's/_arm64.deb//' | tr '\n' ' ')" \
			|| warn "Pi-Desktop mpv debs failed; Ubuntu's mpv stays (copy-back)"
	fi
	for p in librockchip-mpp1 librockchip-mpp-dev librockchip-vpu1 rockchip-vaapi rockchip-vaapi-driver librga2 libv4l-rkmpp; do dpkg -s "$p" >/dev/null 2>&1 && apt-mark hold "$p" >/dev/null; done
	# Hold mpv (and libmpv2) only when it is Pi-Desktop's build (0.42.0 on Ubuntu's packaging + Plaid Pi's patches, ~pdN): with
	# zero-copy on and the 10-bit profile removed (below), Ubuntu's mpv draws 10-bit near-black (KNOWN-ISSUES VID-7). Ubuntu
	# updates of 0.41 sort below 0.42, so the hold is a guard against a future archive 0.42+. The price: Ubuntu's mpv
	# fixes arrive only with a Pi-Desktop rebuild. Never hold Ubuntu's own mpv (that would freeze it off security updates).
	grep -qa 'driver imports it as an integer texture' /usr/bin/mpv 2>/dev/null && apt-mark hold mpv libmpv2 >/dev/null
else
	warn "no media debs in overlay (patched MPP / rockchip-vaapi not baked) — decode tests will be stock-only"
fi
install -d /etc/mpv
install -m0644 -o root -g root "$OV"/etc/mpv/mpv.conf /etc/mpv/mpv.conf 2>/dev/null && log "mpv $(dpkg-query -W -f='${Version}' mpv) + /etc/mpv/mpv.conf (audio sync, bilinear chroma; hwdec decided below)"
# Started from the menu or a drop, mpv runs in pseudo-gui mode, whose idle=once (before mpv 0.42) quits the moment a load fails —
# a dropped file that can't be opened closes the window with no explanation (KDE 5B card 2026-11-01, smb:// drops). idle=yes
# (pseudo-gui's own default from 0.42) keeps the window;
# the OSD text comes from /etc/mpv/scripts/pidesktop-netpath.lua. A runtime set from a script is not honoured, so it goes on the
# command line: a copy of the package's desktop entry under /usr/local/share/applications overrides the package's one.
if [[ -f /usr/share/applications/mpv.desktop ]]; then
	sed 's/^Exec=mpv --player-operation-mode=pseudo-gui /&--idle=yes /' /usr/share/applications/mpv.desktop > /tmp/mpv.desktop.pd
	install -Dm0644 -o root -g root /tmp/mpv.desktop.pd /usr/local/share/applications/mpv.desktop; rm -f /tmp/mpv.desktop.pd
	grep -q -- '--idle=yes' /usr/local/share/applications/mpv.desktop && log "mpv: desktop entry keeps the window after a failed load (--idle=yes)" || warn "mpv desktop entry override failed"
fi
# The script that turns smb:// (and other file-manager-only) drops into a playable path and writes the OSD text, plus its
# helper. The overlay is not copied wholesale: every shipped file is installed here (review 2026-11-01 caught these two missing).
install -Dm0644 -o root -g root "$OV"/etc/mpv/scripts/pidesktop-netpath.lua /etc/mpv/scripts/pidesktop-netpath.lua
install -Dm0755 -o root -g root "$OV"/usr/local/bin/pidesktop-local-path /usr/local/bin/pidesktop-local-path
[[ -f /etc/mpv/scripts/pidesktop-netpath.lua && -x /usr/local/bin/pidesktop-local-path ]] && log "mpv: network-drop script + path helper installed" || warn "mpv: network-drop script/helper missing"
# 4K and HDR video above 30 fps through the zero-copy output (9.0, KDE only). On Mesa's Panthor driver mpv's default
# renderer (gpu-next) cannot draw HDR in time (its HDR pass takes 20-23 ms a frame, the budget at 60 fps is 16.7 ms);
# vo=dmabuf-wayland with the decoder queue drops under 1 %. It needs rockchip-vaapi 7.5.0 or later: before it, 10-bit
# pictures through that output showed two frames at once (KI-34). The script decides per file and checks for KDE on
# Wayland itself; how to turn it off is in its header.
if [[ $PDDE == kde ]]; then
	if dpkg --compare-versions "$(dpkg-query -W -f='${Version}' rockchip-vaapi 2>/dev/null)" ge 7.5.0-1; then
		install -Dm0644 -o root -g root "$OV"/etc/mpv/scripts/pidesktop-fastvo.lua /etc/mpv/scripts/pidesktop-fastvo.lua
		[[ -f /etc/mpv/scripts/pidesktop-fastvo.lua ]] && log "mpv: 4K and HDR above 30 fps through dmabuf-wayland (pidesktop-fastvo.lua)" || warn "mpv: pidesktop-fastvo.lua missing"
	else
		warn "mpv: pidesktop-fastvo.lua NOT installed: rockchip-vaapi is older than 7.5.0 (KI-34)"
	fi
fi
# Cinemosk (2026-11-13): the app (Python + GTK4/libadwaita) lets the viewer choose how mpv scales films that don't match the
# screen (4K on a 1080p screen, 720p on a 4K screen) with the measured dropped frames and GPU use beside each choice, and
# writes ~/.config/mpv/script-opts/cinemosk.conf; the mpv script applies it per film (Alt+c per-folder override, Alt+m meter).
# cinemosk-play (2026-11-13) plays a DVD or Blu-ray folder copy full screen; mpv starts the longest title. KDE: right-click a
# folder > "Play DVD or Blu-ray" (the film folder at any level, FullDisc/<TITLE> layouts included). Both desktops: double-click
# VIDEO_TS.IFO (new file type application/x-dvd-video-ifo, handled by the hidden cinemosk-play.desktop).
apt-get install -y -qq --no-install-recommends python3-gi gir1.2-gtk-4.0 gir1.2-adw-1 >/dev/null || warn "Cinemosk: GTK4/libadwaita Python bindings failed to install"
install -Dm0644 -o root -g root "$OV"/etc/mpv/scripts/pidesktop-cinema.lua /etc/mpv/scripts/pidesktop-cinema.lua
install -Dm0755 -o root -g root "$OV"/usr/local/bin/cinemosk /usr/local/bin/cinemosk
install -Dm0644 -o root -g root "$OV"/usr/share/applications/cinemosk.desktop /usr/share/applications/cinemosk.desktop
install -Dm0644 -o root -g root "$OV"/usr/share/icons/hicolor/scalable/apps/cinemosk.svg /usr/share/icons/hicolor/scalable/apps/cinemosk.svg
install -Dm0755 -o root -g root "$OV"/usr/local/bin/cinemosk-play /usr/local/bin/cinemosk-play
install -Dm0644 -o root -g root "$OV"/usr/share/applications/cinemosk-play.desktop /usr/share/applications/cinemosk-play.desktop
install -Dm0644 -o root -g root "$OV"/usr/share/mime/packages/cinemosk-disc.xml /usr/share/mime/packages/cinemosk-disc.xml
[[ $PDDE == kde ]] && install -Dm0644 -o root -g root "$OV"/usr/share/kio/servicemenus/cinemosk-play-disc.desktop /usr/share/kio/servicemenus/cinemosk-play-disc.desktop
# The disc guide (2 pages; source: the recipe's userpatches/docs/playing-discs.html), in each new account's Documents folder
# like the Pure Audio guide. No decryption steps.
install -Dm0644 -o root -g root "$OV"/usr/share/doc/pi-desktop/Playing-DVDs-and-Blu-rays.pdf /usr/share/doc/pi-desktop/Playing-DVDs-and-Blu-rays.pdf \
	&& install -d -m0755 /etc/skel/Documents && ln -sfn /usr/share/doc/pi-desktop/Playing-DVDs-and-Blu-rays.pdf "/etc/skel/Documents/Playing DVDs and Blu-rays.pdf" \
	&& log "Cinemosk: disc guide in ~/Documents" || warn "Cinemosk: disc guide missing from the overlay"
update-mime-database /usr/share/mime 2>/dev/null || warn "Cinemosk: update-mime-database failed (VIDEO_TS.IFO double-click)"
update-desktop-database -q /usr/share/applications 2>/dev/null || true
gtk-update-icon-cache -q -f /usr/share/icons/hicolor 2>/dev/null || true
[[ -f /etc/mpv/scripts/pidesktop-cinema.lua && -x /usr/local/bin/cinemosk && -f /usr/share/applications/cinemosk.desktop && -x /usr/local/bin/cinemosk-play \
	&& -f /usr/share/applications/cinemosk-play.desktop && -f /usr/share/icons/hicolor/scalable/apps/cinemosk.svg ]] \
	&& { [[ $PDDE != kde ]] || [[ -f /usr/share/kio/servicemenus/cinemosk-play-disc.desktop ]]; } \
	&& grep -q 'x-dvd-video-ifo' /usr/share/mime/globs2 \
	&& python3 -c 'import gi; gi.require_version("Gtk", "4.0"); gi.require_version("Adw", "1")' 2>/dev/null \
	&& log "Cinemosk: app, desktop entry, icon, mpv script and disc launcher installed" || warn "Cinemosk: app, mpv script or disc launcher missing"
# Zero-copy first only when it pays off. It needs (1) rockchip-vaapi 2.5.0 or later (drain fix: no leak on an abandoned
# zero-copy attempt; slot and buffer locks) and (2) an mpv that handles the Mali driver's integer-texture and refused planes
# (Pi-Desktop's mpv build, patch 0001; detected by its log string, not by version). Then 8-bit and 10-bit both draw
# zero-copy (8-bit identical to copy-back, 10-bit within one 8-bit step; numbers in KNOWN-ISSUES VID-6), and the 10-bit
# copy-back profile is deleted. With any other mpv: copy-back, and the profile stays (KNOWN-ISSUES VID-7). Only the
# top-level hwdec line is rewritten. The result must equal the mpv package's conffile byte for byte (userpatches/mpv/
# mpv.conf is the same file), or every later upgrade of that package raises a conffile prompt: checked right here at
# bake time, and again by the first-boot check.
vaapi_v=$(dpkg-query -W -f='${Version}' rockchip-vaapi 2>/dev/null); mpv_v=$(dpkg-query -W -f='${Version}' mpv 2>/dev/null)
if [[ -n "$vaapi_v" ]] && dpkg --compare-versions "$vaapi_v" ge 2.5.0~ && grep -qa 'driver imports it as an integer texture' /usr/bin/mpv 2>/dev/null; then
	sed -i '1,/^\[/ s/^hwdec=vaapi-copy$/hwdec=vaapi,vaapi-copy/' /etc/mpv/mpv.conf
	sed -i '/^# >>> pidesktop-10bit-copyback/,/^# <<< pidesktop-10bit-copyback/d' /etc/mpv/mpv.conf
	log "mpv: hwdec=vaapi,vaapi-copy, 10-bit profile removed (rockchip-vaapi $vaapi_v, mpv $mpv_v handles integer-texture planes)"
	conf_rec=$(dpkg-query -W -f='${Conffiles}' mpv 2>/dev/null | awk '$1=="/etc/mpv/mpv.conf"{print $2}')
	conf_now=$(md5sum < /etc/mpv/mpv.conf | cut -d' ' -f1)
	[[ "$conf_now" == "$conf_rec" ]] && log "mpv.conf = the package's conffile ($conf_now)" \
		|| warn "mpv.conf ($conf_now) differs from the mpv package's conffile (${conf_rec:-none}): rebuild the deb with userpatches/mpv/mpv.conf = this file, or upgrades will prompt"
else
	log "mpv: hwdec=vaapi-copy + 10-bit copy-back profile (rockchip-vaapi ${vaapi_v:-absent}, mpv ${mpv_v:-absent}: zero-copy needs rockchip-vaapi >= 2.5.0 and Pi-Desktop's mpv)"
fi
[[ -f /etc/environment ]] && grep -q LIBVA_DRIVER_NAME /etc/environment || echo 'LIBVA_DRIVER_NAME=rockchip' >> /etc/environment

# ---------------------------------------------------------------- browsers: Chromium (xtradeb) + Chrome (Google arm64), and Firefox on first click (with libpidesktop-ffmali): all three decode video on the VPU
apt-get install -y -qq --no-install-recommends software-properties-common >/dev/null
add-apt-repository -y ppa:xtradeb/apps >/dev/null 2>&1 && log "ppa: xtradeb/apps" || warn "xtradeb PPA add failed"
add-apt-repository -y ppa:mozillateam/ppa >/dev/null 2>&1 && log "ppa: mozillateam/ppa" || warn "mozillateam PPA add failed"
# Browsers come from their vendors ONLY, never from apt.armbian.com. Armbian's desktop module writes
# /etc/apt/preferences.d/armbian-desktops pinning ITS redistributed copies (firefox, chromium, chrome,
# thunderbird, code, edge) at 1001; with equal priorities apt takes the first file alphabetically, so that
# file beat ours and both test boards silently drifted onto Armbian's 9:156 Firefox (epoch 9 outranks the
# Mozilla Team 157) — found 2026-10-06. This file sorts first (00-) AND blocks o=Armbian outright for them.
rm -f /etc/apt/preferences.d/armbian-desktops /etc/apt/preferences.d/pidesktop-browsers
# Also take Armbian's 'resolute-desktop' component out of the sources: it carries ONLY their mirror/rebrand copies of
# firefox/chromium/chrome/thunderbird/code/codium (+ locales, armbian-imager, hello). A negative pin alone is not enough —
# where Armbian mirrors the vendor's exact version string, apt treats it as one version and a -1 on either source
# poisons both (chromium/thunderbird/codium showed 'Candidate: (none)' on 2026-10-06). So: component gone + Armbian
# pinned at 1 (never preferred, never poisons) + vendors at 1001.
# The component removal itself happens in the build config (custom_apt_repo__pidesktop_apt_policy): the framework
# rewrites the sources after this script runs, and while it runs the file is armbian.sources.disabled anyway.
# One file for the image and for Pro Updates' "Repair sources" (which copies it back unchanged): shipped in
# /usr/share/pi-desktop/apt, installed here. Its header explains the record order.
install -Dm0644 -o root -g root "$OV"/usr/share/pi-desktop/apt/00-pidesktop-browsers /usr/share/pi-desktop/apt/00-pidesktop-browsers
install -m0644 -o root -g root /usr/share/pi-desktop/apt/00-pidesktop-browsers /etc/apt/preferences.d/00-pidesktop-browsers
# Armbian's "agentic desktop" (Hyprland shell + AI-agent panel, armbian/external #29) and the coding-agent CLIs it publishes for
# every release (claude-code, codex, grok-cli; #30) never come from apt.armbian.com (the maintainer, 2026-11-28: "make sure we
# dont get that in our image"). The file's header says why there is no vendor record for claude-code.
install -Dm0644 -o root -g root "$OV"/usr/share/pi-desktop/apt/01-pidesktop-no-agentic-desktop /usr/share/pi-desktop/apt/01-pidesktop-no-agentic-desktop
install -m0644 -o root -g root /usr/share/pi-desktop/apt/01-pidesktop-no-agentic-desktop /etc/apt/preferences.d/01-pidesktop-no-agentic-desktop
apt-get update -qq
_ag=$(apt-cache policy claude-code codex grok-cli armbian-hyprland-shell 2>/dev/null | awk '/^[a-z]/{p=$1} /Candidate:/ && $2 != "(none)" {print p $2}')
# Armbian's repository is switched off while this script runs, so "no candidates" here proves little: the pin is tested where
# it counts, on the board (first-boot check "no agentic desktop from Armbian"). A candidate here would be from another source.
[[ -z $_ag ]] && log "apt: the pin against Armbian's agentic desktop and agent CLIs is installed (checked on the board at first boot)" || warn "apt: agent packages have candidates during the build: $_ag"
if [[ $PDDE == kde ]]; then
	# KDE edition (the maintainer, 2026-10-29: "browsers can be user install launchers"): Chromium installs on first click like
	# Firefox (pidesktop-get chromium: about 130 MB download, 380 MB installed). The KDE desktop list brings Armbian's
	# copy, so it goes again. The purge also deletes Armbian's neutral master_preferences (written over the package's
	# conffile by the branding); stage it for the installer, so Chromium starts as on the GNOME image.
	if grep -q skip_first_run_ui /etc/chromium/master_preferences 2>/dev/null; then
		install -Dm0644 /etc/chromium/master_preferences /usr/share/pi-desktop/chromium/master_preferences
	else
		warn "chromium: Armbian's master_preferences not found; a first-click Chromium keeps the package's"
	fi
	safe_purge chromium chromium-common chromium-sandbox && log "browsers: Chromium removed (first-click installer on KDE)" || warn "chromium purge refused"
else
apt-get install -y -qq --no-install-recommends chromium chromium-sandbox >/dev/null && log "browsers: chromium $(dpkg-query -W -f='${Version}' chromium)" || warn "chromium install had errors"
fi
# Firefox is NOT in the image (4.0, 2026-10-03): Mozilla's distribution policy allows unaltered copies only, and ours carries a
# launcher, prefs and a policy file. It is a first-click installer instead (pidesktop-get firefox): the Mozilla Team build
# from the PPA pinned above, with the Mali/VA-API pieces below applied on the user's own machine. Purge any copy a tier left.
dpkg -s firefox >/dev/null 2>&1 && { apt-get purge -y -qq firefox >/dev/null 2>&1 && log "firefox: removed from the image (first-click installer instead)" || warn "firefox purge failed"; }
install -d /etc/chromium.d
install -m0644 -o root -g root "$OV"/etc/chromium.d/pidesktop-vaapi "$OV"/etc/chromium.d/pidesktop-widevine -t /etc/chromium.d/ 2>/dev/null   # by name: the launcher sources every file there; pidesktop-widevine = DRM via Chrome's Widevine (6.0)
# Firefox on the blob. Plaid Pi ships no Firefox (Mozilla trademark: stock builds only, installed on first click); what
# ships is our own library that the launcher loads into Firefox only: libpidesktop-ffmali (overlay firefox/ffmali/README).
# Firefox loads EGL and GL by the names libEGL.so(.1) / libGL.so(.1); in this private directory they are that library,
# which depends on libmali-hook + libmali like the libEGL stub in Rockchip's libmali package, and works around the two
# Mali import problems between Firefox and the driver: 8-bit NV12 chroma (GR88 refused -> retried as R16, copied into
# RG8) and 10-bit luma (R16 imported as an integer texture -> copied into R16). Measured 2026-10-12, Firefox 157.0:
# 1080p24 H.264 8-bit and VP9/AV1 8- and 10-bit decode on the VPU; HEVC, 4K and a reference picture comparison not yet
# measured. The launcher, prefs and policy are staged under /usr/share/pi-desktop/firefox and applied by
# pidesktop-install-app after the user installs Firefox.
install -d /usr/local/lib/pidesktop-firefox-mali
if [[ "$GPU" == "mali" ]] && install -m0644 -o root -g root "$OV"/firefox/ffmali/libpidesktop-ffmali.so.1 /usr/local/lib/pidesktop-firefox-mali/; then
	# Firefox tries libEGL.so / libGL.so first; the .so.1 names (what other programs load) stay the system's, plus the
	# plain Mali GLES as libGL.so.1 for Firefox's GPU probe as before 5.0 — programs Firefox starts never get this library.
	ln -sfn libpidesktop-ffmali.so.1 /usr/local/lib/pidesktop-firefox-mali/libEGL.so
	ln -sfn libpidesktop-ffmali.so.1 /usr/local/lib/pidesktop-firefox-mali/libGL.so
	ln -sfn /usr/lib/aarch64-linux-gnu/mali/libGLESv2.so.2 /usr/local/lib/pidesktop-firefox-mali/libGL.so.1
elif [[ "$GPU" == "panthor" ]]; then   # Mesa imports Firefox's NV12/P010 planes itself; the launcher skips the private directory when there is no /dev/mali0
	log "firefox: no libpidesktop-ffmali on Panthor — stock Mesa EGL/GL (5B KDE Panthor image 2026-11-01: 4K60 AV1 on the VPU 1.3 % dropped, HEVC Main 10 4K on the VPU with a correct picture by eye)"
else   # Mesa build (no libmali for it to load) or the .so is missing: the launcher then keeps 10-bit in software
	warn "libpidesktop-ffmali not installed (GPU=$GPU) — Firefox gets plain EGL/GL; 8-bit software, 10-bit hidden"
fi
install -d /usr/share/pi-desktop/firefox
install -m0755 -o root -g root "$OV"/firefox/firefox /usr/share/pi-desktop/firefox/firefox
install -m0644 -o root -g root "$OV"/firefox/vaapi.js "$OV"/firefox/policies.json -t /usr/share/pi-desktop/firefox/
install -m0644 -o root -g root "$OV"/firefox/ffmali/libpidesktop-ffmali.c "$OV"/firefox/ffmali/README -t /usr/share/pi-desktop/firefox/   # complete source (LGPL)
install -m0755 -o root -g root "$OV"/firefox/ffmali/build.sh /usr/share/pi-desktop/firefox/
log "firefox: $( [[ -f /usr/local/lib/pidesktop-firefox-mali/libpidesktop-ffmali.so.1 ]] && echo "libpidesktop-ffmali in the private EGL/GL dir" || echo "NO libpidesktop-ffmali" ); launcher/prefs/policy staged for the first-click installer"
# Google Chrome is NOT in the image: Google's terms make its licence personal and forbid redistribution (licensing review
# 2026-09-26). A "Google Chrome" launcher (same desktop id, shadows the package's) runs pidesktop-chrome: if Chrome is
# missing it offers to download it from Google's signed apt repo (key pinned: EB4C1BFD…D38B4796) via pkexec, then opens
# Chrome with the VA-API flags (8-bit HW video, GPU compositing, flicker-free on the blob). Chrome reads no flags dir,
# so the flags live in the wrapper, where Chrome updates can't strip them.
install -Dm0755 -o root -g root "$OV"/usr/local/bin/pidesktop-chrome /usr/local/bin/pidesktop-chrome
install -Dm0755 -o root -g root "$OV"/usr/local/sbin/pidesktop-install-chrome /usr/local/sbin/pidesktop-install-chrome
install -Dm0644 -o root -g root "$OV"/usr/local/share/applications/google-chrome.desktop /usr/local/share/applications/google-chrome.desktop
# KDE's Breeze theme has no "web-browser" icon (the launcher would show a blank one); pidesktop-install-chrome swaps either
# for Chrome's own icon after the install
[[ $PDDE == kde ]] && sed -i 's/^Icon=web-browser$/Icon=applications-internet/' /usr/local/share/applications/google-chrome.desktop
install -Dm0644 -o root -g root "$OV"/usr/share/polkit-1/actions/org.pidesktop.install-chrome.policy /usr/share/polkit-1/actions/org.pidesktop.install-chrome.policy
dpkg -s google-chrome-stable >/dev/null 2>&1 && warn "google-chrome-stable is installed in the image — it must not be shipped" || log "chrome: not shipped; first-run installer launcher in place"
# Play with mpv (2026-12-20): "Play link with mpv" and "Play page with mpv" in Chrome's and Chromium's right-click menu. Our
# extension and its native-messaging host (overlay play-with-mpv/README); the CRX is a build input. Neither browser is in
# the KDE image: on Linux both install an extension named in their external-extensions folder the next time they start,
# without asking, so the files wait for the first-click installers. Only that extension may start the host
# (allowed_origins). Chromium's folder is /usr/lib/chromium/extensions, never /usr/share/chromium/extensions: the package's
# /etc/chromium.d/extensions loads everything there as an unpacked extension ("Error Loading Extension", 2026-12-20).
# Firefox: the How-To recommends ff2mpv, which the user installs (not shipped: its licence adds a ban on military and
# law-enforcement use, so it is not an open-source licence).
pwm_id=cihmpeffgnpamhpalnjcbphmejfmgcgb; pwm_host=io.github.defcom5_rockchip.play_with_mpv
install -Dm0755 -o root -g root "$OV"/play-with-mpv/play-with-mpv-host /usr/libexec/pi-desktop/play-with-mpv-host \
	&& install -Dm0644 -o root -g root "$OV"/play-with-mpv/play-with-mpv.crx /usr/share/pi-desktop/chrome/play-with-mpv.crx \
	&& install -Dm0644 -o root -g root "$OV"/play-with-mpv/$pwm_host.json /etc/opt/chrome/native-messaging-hosts/$pwm_host.json \
	&& install -Dm0644 -o root -g root "$OV"/play-with-mpv/$pwm_host.json /etc/chromium/native-messaging-hosts/$pwm_host.json \
	&& install -Dm0644 -o root -g root "$OV"/play-with-mpv/$pwm_id.json /usr/share/google-chrome/extensions/$pwm_id.json \
	&& install -Dm0644 -o root -g root "$OV"/play-with-mpv/$pwm_id.json /usr/lib/chromium/extensions/$pwm_id.json \
	&& log "Play with mpv: extension $pwm_id and its host, for Chrome and Chromium" || warn "Play with mpv: a file is missing"

# ---------------------------------------------------------------- apps that install on first click (test9, 2026-10-02)
# The image left Armbian's "full" desktop tier (DESKTOP_TIER=mid) to get under GitHub's 2 GiB release-file limit: test8 was
# 2.26 GB compressed, of which Microsoft's VS Code build alone was 243 MB, LibreOffice 133 MB plus a 58 MB Java runtime it
# dragged in, Thunderbird 74 MB. LibreOffice, GIMP, Inkscape, Thunderbird and VSCodium keep their place in the app grid as
# placeholders that download the real app from its own repository on the first click (the Chrome pattern: pkexec, and a
# pinned signing key for the one third-party repo, VSCodium's). The installer removes the placeholder once the real menu
# entry exists. VSCodium replaces VS Code on purpose: Microsoft's build ships with telemetry enabled (product.json
# enableTelemetry=true) under Microsoft's licence, which the README's "No telemetry" promise can't carry.
install -Dm0755 -o root -g root "$OV"/usr/local/bin/pidesktop-get /usr/local/bin/pidesktop-get
install -Dm0755 -o root -g root "$OV"/usr/local/sbin/pidesktop-install-app /usr/local/sbin/pidesktop-install-app
install -Dm0644 -o root -g root "$OV"/usr/share/polkit-1/actions/org.pidesktop.install-app.policy /usr/share/polkit-1/actions/org.pidesktop.install-app.policy
for d in libreoffice-startcenter gimp org.inkscape.Inkscape thunderbird com.visualstudio.CodeOSS firefox; do   # same names as the real menu entries (VSCodium 1.143: com.visualstudio.CodeOSS; Audacity 4 is org.audacityteam.Audacity)
	install -Dm0644 -o root -g root "$OV"/usr/local/share/applications/$d.desktop /usr/local/share/applications/$d.desktop
done
# KDE: Chromium's placeholder (same desktop id, so the panel launcher and the default-browser entry keep working after the
# install removes it). Breeze's generic browser icon until then: the image carries no browser artwork.
[[ $PDDE == kde ]] && install -Dm0644 -o root -g root "$OV"/kde/chromium.desktop /usr/local/share/applications/chromium.desktop
install -d /usr/share/icons/hicolor/scalable/apps
install -m0644 -o root -g root "$OV"/usr/share/icons/hicolor/scalable/apps/pidesktop-get-*.svg -t /usr/share/icons/hicolor/scalable/apps/
gtk-update-icon-cache -q -f /usr/share/icons/hicolor 2>/dev/null || true
# nothing from the full tier may ride along (a stale staging dir or a yaml change would bring it back silently)
FULLP=$(dpkg-query -W -f='${db:Status-Abbrev} ${Package}\n' libreoffice-core libreoffice-common gimp inkscape thunderbird code 2>/dev/null | awk '$1 ~ /^[ih]i/ {print $2}')
if [[ -n $FULLP ]]; then warn "full-tier apps present in a mid-tier image: $FULLP"; else log "apps: mid tier; LibreOffice, GIMP, Inkscape, Thunderbird, VSCodium, Firefox$([[ $PDDE == kde ]] && echo ', Chromium') install on first click"; fi
# Audacity stays in the image: small, and this is an audio box. The mid tier doesn't carry it.
apt-get install -y -qq audacity >/dev/null 2>&1 && log "audacity: $(dpkg-query -W -f='${Version}' audacity)" || warn "audacity install failed"
dpkg -s snapd >/dev/null 2>&1 && warn "snapd present (installed: $(dpkg-query -W -f='${Version}' snapd))"   # snap list needs a running snapd, none runs in the chroot

# ---------------------------------------------------------------- default browser = Chromium (Chrome is not shipped; the Chrome
# launcher offers "make default" after the user installs it). The Google Chrome branch below only applies to a local image
# where Chrome was installed by hand.
# Chrome/Chromium are flicker-free on the blob; Firefox installs on first click (hardware video through libpidesktop-ffmali).
# KDE: chromium.desktop is the first-click placeholder; Chromium's postinst registers the alternatives when it installs.
if [[ -x /usr/bin/google-chrome-stable ]]; then BR=google-chrome.desktop; BRBIN=/usr/bin/google-chrome-stable; else BR=chromium.desktop; BRBIN=/usr/bin/chromium; fi
install -d /etc/xdg
cat > /etc/xdg/mimeapps.list <<-M
	[Default Applications]
	x-scheme-handler/http=$BR
	x-scheme-handler/https=$BR
	text/html=$BR
	application/xhtml+xml=$BR
	x-scheme-handler/about=$BR
	x-scheme-handler/unknown=$BR
M
# video = mpv for every video type it declares: without an explicit default the mimeinfo order decides (on test3,
# 2026-09-24, a VLC launcher override won it; VLC is gone since 2026-09-26, but any other video app could do the same).
if [[ -f /usr/share/applications/mpv.desktop ]]; then
	grep -oP '^MimeType=\K.*' /usr/share/applications/mpv.desktop | tr ';' '\n' | grep '^video/' | sed 's/$/=mpv.desktop/' >> /etc/xdg/mimeapps.list
	log "video default: mpv for $(grep -c '=mpv.desktop' /etc/xdg/mimeapps.list) video types"
fi
for a in x-www-browser gnome-www-browser; do update-alternatives --set $a "$BRBIN" >/dev/null 2>&1 || true; done
if [[ $PDDE == gnome ]]; then
# dock + desktop icons (the 2.0.x-look layout, Chrome first); later dconf files override Armbian's 00-bg
install -Dm0644 "$OV"/etc/dconf/db/local.d/10-pidesktop-shell /etc/dconf/db/local.d/10-pidesktop-shell
# 4.5 "Plaid look" (the maintainer's decision, 2026-10-10: the look of the maintainer's own Plaid): the dhruva dock (NarkAgni, GPL-3.0+, upstream
# commit 95462d4, with one Plaid Pi change in EdgeDetection.js, see the copyright file) and Plaid Pi's plaid top bar replace Ubuntu's dock (which stays installed, off); dark
# GNOME with the orange accent; the Plaid folder icons (Adwaita recoloured). Provenance: /usr/share/pi-desktop/look/README.
install -d /usr/share/gnome-shell/extensions
for x in dhruva@narkagni plaid-panel@pidesktop; do
	rm -rf "/usr/share/gnome-shell/extensions/$x"
	cp -r "$OV/usr/share/gnome-shell/extensions/$x" /usr/share/gnome-shell/extensions/
	chown -R root:root "/usr/share/gnome-shell/extensions/$x"
	find "/usr/share/gnome-shell/extensions/$x" -type d -exec chmod 0755 {} + -o -type f -exec chmod 0644 {} +
done
glib-compile-schemas /usr/share/gnome-shell/extensions/dhruva@narkagni/schemas || warn "dhruva schema compile failed"
# the Extensions app: the dock's own preferences, and the way back to Ubuntu's dock (README)
apt-get install -y -qq --no-install-recommends gnome-shell-extension-prefs >/dev/null || warn "Extensions app install failed"
rm -rf /usr/share/icons/Plaid && cp -r "$OV"/usr/share/icons/Plaid /usr/share/icons/ && chown -R root:root /usr/share/icons/Plaid \
	&& find /usr/share/icons/Plaid -type d -exec chmod 0755 {} + -o -type f -exec chmod 0644 {} +
gtk-update-icon-cache -q -f /usr/share/icons/Plaid || warn "Plaid icon cache failed"
install -Dm0644 -o root -g root "$OV"/usr/share/pi-desktop/look/README /usr/share/pi-desktop/look/README
install -Dm0755 -o root -g root "$OV"/usr/share/pi-desktop/look/make-plaid-icons.sh /usr/share/pi-desktop/look/make-plaid-icons.sh
install -Dm0644 -o root -g root "$OV"/etc/dconf/db/local.d/20-pidesktop-plaid-look /etc/dconf/db/local.d/20-pidesktop-plaid-look
log "look: dhruva $(python3 -c 'import json;print(json.load(open("/usr/share/gnome-shell/extensions/dhruva@narkagni/metadata.json"))["version-name"])') + plaid-panel, Plaid icons ($(find /usr/share/icons/Plaid -name '*.svg' | wc -l) folders)"
install -Dm0644 "$OV"/backgrounds/pi-desktop-wallpapers.xml /usr/share/gnome-background-properties/pi-desktop-wallpapers.xml
fi
# default wallpaper (GNOME: set in 10-pidesktop-shell + listed in Settings > Appearance; KDE: the Plasma look below)
install -Dm0644 "$OV"/backgrounds/penguin-drop-plaid-v2-3840x2160.png /usr/share/backgrounds/pi-desktop/penguin-drop-plaid-v2-3840x2160.png
[[ $PDDE == kde ]] && pidesktop_kde_look
# Files: "Open in Terminator" on the right-click menu (Files 50 has no Open in Terminal; Terminator ships no Files
# integration; Ubuntu has no open-any-terminal package). Small nautilus-python add-on, tested against Files 50 (2026-09-26).
if [[ $PDDE == kde ]]; then
	install -Dm0644 -o root -g root "$OV"/usr/share/kio/servicemenus/pidesktop-netdrive.desktop /usr/share/kio/servicemenus/pidesktop-netdrive.desktop \
		&& log "Dolphin: Add as Network Drive on smb:// folders (service menu)" || warn "Dolphin Network Drive service menu missing"
	# Dolphin opens only the folder it is asked for (7.5, 2026-12-01): with KDE's default it also restored the last session's
	# tabs, and a restored smb:// tab asked for a password when Network Drive's folder button opened a drive that needs none.
	install -Dm0644 -o root -g root "$OV"/kde/xdg/dolphinrc /etc/xdg/dolphinrc \
		&& log "Dolphin: opens only the folder asked for (no restored tabs)" || warn "Dolphin default /etc/xdg/dolphinrc missing"
elif apt-get install -y -qq --no-install-recommends python3-nautilus >/dev/null 2>&1; then
	install -Dm0644 -o root -g root "$OV"/usr/share/nautilus-python/extensions/pidesktop-open-terminator.py \
		/usr/share/nautilus-python/extensions/pidesktop-open-terminator.py && log "Files: Open in Terminator add-on"
	install -Dm0644 -o root -g root "$OV"/usr/share/nautilus-python/extensions/pidesktop-netdrive.py \
		/usr/share/nautilus-python/extensions/pidesktop-netdrive.py && log "Files: Add as Network Drive add-on"
	# "Play DVD or Blu-ray" on folders, as Dolphin's service menu on KDE (9.0, the two editions alike): hands the folders to
	# cinemosk-play, which finds the disc copy inside.
	install -Dm0644 -o root -g root "$OV"/usr/share/nautilus-python/extensions/pidesktop-play-disc.py \
		/usr/share/nautilus-python/extensions/pidesktop-play-disc.py && log "Files: Play DVD or Blu-ray add-on"
else
	warn "python3-nautilus install failed — no Open in Terminator, Add as Network Drive or Play DVD or Blu-ray in Files"
fi
# Terminator look (approved live 2026-09-26): navy/cream/orange Plaid palette, Ubuntu Sans Mono 13, window 1480x1040 =
# 147 cols, room for the fastfetch greeting (97 columns wide; its info column starts at column 42). Replaces the
# transparent-black skel config Armbian's desktop base lays down. Skel, not /etc/xdg: a user config always wins over the
# system one (no merge), and Terminator only reads the first existing $XDG_CONFIG_DIRS entry. Reaches new accounts only.
[[ $PDDE == gnome ]] && { install -Dm0644 -o root -g root "$OV"/etc/skel/.config/terminator/config /etc/skel/.config/terminator/config && log "terminator: Plaid config in /etc/skel"; }
# Session killed by systemd-oomd during a big copy (2026-09-26): Nautilus is D-Bus activated without a systemd unit,
# so it ran inside the session bus's cgroup (dbus.service); the copy's page cache was charged there and oomd killed
# dbus.service -> whole GNOME session gone (systemd#35270, LP#2075104; systemd leaves the grouping to the distro).
# Fix: Files in its own user unit (via a /usr/local D-Bus override, searched before /usr/share) + a cap on unwritten
# data so NAS -> SD-card copies can't pile up gigabytes of dirty pages. oomd's own policy (50%/20 s) stays as shipped.
if [[ $PDDE == gnome ]]; then
install -Dm0644 -o root -g root "$OV"/etc/systemd/user/org.gnome.Nautilus.service /etc/systemd/user/org.gnome.Nautilus.service
install -Dm0644 -o root -g root "$OV"/usr/local/share/dbus-1/services/org.gnome.Nautilus.service /usr/local/share/dbus-1/services/org.gnome.Nautilus.service
fi
install -Dm0644 -o root -g root "$OV"/etc/sysctl.d/60-pidesktop-writeback.conf /etc/sysctl.d/60-pidesktop-writeback.conf
log "session safety: Nautilus in its own user unit (oomd can't hit the session bus) + writeback cap (dirty 256M/64M)"
# Quick how-to on every new desktop (user, 2026-09-26): getting Chrome (first-run installer) + display scaling at 4K@120.
if [[ $PDDE == kde ]]; then HOWTO="$OV/kde/Plaid Pi How-To.txt"; else HOWTO="$OV/etc/skel/Desktop/Plaid Pi How-To.txt"; fi
install -Dm0644 -o root -g root "$HOWTO" "/etc/skel/Desktop/Plaid Pi How-To.txt" && log "desktop: Plaid Pi How-To.txt ($PDDE) in /etc/skel/Desktop"
if [[ $PDNAME != "Plaid Pi" ]]; then   # the title names the edition; its underline keeps the title's length
	_h="/etc/skel/Desktop/Plaid Pi How-To.txt"
	sed -i "1s/^Plaid Pi /${PDNAME} /" "$_h" && sed -i "2s/.*/$(sed -n '1{s/./=/g;p}' "$_h")/" "$_h"
	[[ $(sed -n 1p "$_h") == "${PDNAME} ${PDV} - "* ]] && log "How-To title: $(sed -n 1p "$_h")" || warn "How-To title is not '${PDNAME} ${PDV} - …': $(sed -n 1p "$_h")"
fi
# suspend: masked + GNOME auto-suspend off (2.0.x hook 60 rule; carry-forward miss found on test2 first boot 2026-09-24).
# Resume on the vendor kernel is not validated on Plaid (the stmmac fix is in, the sleep DT config is not). Blanking stays.
for t in sleep suspend hibernate hybrid-sleep; do systemctl mask "$t.target" >/dev/null 2>&1; done
[[ $PDDE == gnome ]] && install -Dm0644 "$OV"/etc/dconf/db/local.d/05-pidesktop-power /etc/dconf/db/local.d/05-pidesktop-power
# login screen at every boot after first-run setup (Armbian's own autologin off-switch never fires)
if [[ $PDDE == gnome ]]; then
install -Dm0644 "$OV"/etc/systemd/system/pidesktop-login-screen.service /etc/systemd/system/pidesktop-login-screen.service
systemctl enable pidesktop-login-screen.service >/dev/null 2>&1 && log "login screen: autologin removed after first-run setup" || warn "login-screen service enable failed"
fi
if [[ $PDDE == kde ]]; then   # the same for SDDM: armbian-firstlogin writes /etc/sddm.conf.d/autologin.conf
	install -Dm0644 "$OV"/etc/systemd/system/pidesktop-login-screen-sddm.service /etc/systemd/system/pidesktop-login-screen-sddm.service
	systemctl enable pidesktop-login-screen-sddm.service >/dev/null 2>&1 && log "login screen (SDDM): autologin removed after first-run setup" || warn "login-screen-sddm enable failed"
fi
# ---------------------------------------------------------------- screensaver instead of screen blank
if [[ $PDDE == kde ]]; then
	# GNOME's screen blank was locked off for the 120 Hz re-light hang (GNOME's blank path); the screensaver service drives
	# Mutter's D-Bus API. Plasma keeps its own power management and blanking: the 5 Plus image runs at 60 Hz (no FRL),
	# and a 5B KDE test image at 120 Hz is where blank/unblank on KWin gets tested (kernel 0010/0011 guard that path).
	log "screen blank: Plasma power management (no Plaid screensaver service, no patched gnome-control-center on KDE)"
else
# The display does not come back after a blank at 4K@120 Hz (board hard-hangs on the monitor's standby hotplug,
# 2026-09-24). GNOME's screen blank is locked off; a per-user service shows a screensaver (picture/slideshow/video
# from ~/Pictures/screensaver via mpv) after its own delay and holds an idle inhibitor while it shows and while the
# session is locked (GNOME would still blank a locked screen). Settings > Power shows a "Screensaver" group in place
# of "Automatic Screen Blank" — a patched gnome-control-center (debs/gcc, built from the patch in userpatches/gcc/).
install -Dm0644 -o root -g root "$OV"/etc/dconf/db/local.d/locks/pidesktop-power /etc/dconf/db/local.d/locks/pidesktop-power
# the GDM greeter has its own session (stock: blank 5 min, suspend 20 min); gdm's generate-config compiles /usr/share/gdm/dconf/* at every start
install -Dm0644 -o root -g root "$OV"/usr/share/gdm/dconf/50-pidesktop-no-blank /usr/share/gdm/dconf/50-pidesktop-no-blank
install -m0755 -o root -g root "$OV"/usr/local/bin/pidesktop-screensaverd -t /usr/local/bin/
install -Dm0644 -o root -g root "$OV"/usr/share/glib-2.0/schemas/org.pidesktop.screensaver.gschema.xml /usr/share/glib-2.0/schemas/org.pidesktop.screensaver.gschema.xml
glib-compile-schemas /usr/share/glib-2.0/schemas/ 2>/dev/null || warn "glib-compile-schemas failed (screensaver settings)"
install -Dm0644 -o root -g root "$OV"/etc/systemd/user/pidesktop-screensaver.service /etc/systemd/user/pidesktop-screensaver.service
install -d -o root -g root /usr/share/pi-desktop/screensaver
install -m0644 -o root -g root "$OV"/usr/share/pi-desktop/screensaver/*.mp4 -t /usr/share/pi-desktop/screensaver/ 2>/dev/null || warn "screensaver video missing from overlay"
install -d /etc/skel/Pictures/screensaver
ln -sfn /usr/share/pi-desktop/screensaver/plaid-penguin-drop.mp4 /etc/skel/Pictures/screensaver/plaid-penguin-drop.mp4
ln -sfn /usr/share/backgrounds/pi-desktop/penguin-drop-plaid-v2-3840x2160.png /etc/skel/Pictures/screensaver/plaid-penguins.png
systemctl --global enable pidesktop-screensaver.service >/dev/null 2>&1 && log "screensaver: service enabled, GNOME blank locked off" || warn "screensaver service enable failed"
if ls "$OV"/debs/gcc/gnome-control-center_*_arm64.deb >/dev/null 2>&1; then
	apt-get install -y -qq --allow-downgrades "$OV"/debs/gcc/gnome-control-center_*.deb "$OV"/debs/gcc/gnome-control-center-data_*.deb "$OV"/debs/gcc/gnome-control-center-faces_*.deb >/dev/null \
		&& log "settings: gnome-control-center $(dpkg-query -W -f='${Version}' gnome-control-center) (Power > Screensaver group)" || warn "patched gnome-control-center failed to install"
	for p in gnome-control-center gnome-control-center-data gnome-control-center-faces; do dpkg -s "$p" >/dev/null 2>&1 && apt-mark hold "$p" >/dev/null 2>&1; done
else
	warn "no patched gnome-control-center in overlay/debs/gcc — Power panel will show the stock Screen Blank rows (locked)"
fi
# the Google Chrome dock icon stays: its launcher is the first-run installer (pidesktop-chrome)
dconf update 2>/dev/null || true
fi
log "default browser: $BR (xdg + alternatives); $([[ $PDDE == gnome ]] && echo 'dock layout 10-pidesktop-shell' || echo 'Plasma panel launchers')"

# ---------------------------------------------------------------- music: Rhythmbox 3.5.1 (Pi-Desktop's build, approved 2026-09-26)
# Newest upstream (Ubuntu has 3.4.9), all 13 meson features on, dark by default (one patch: prefer-dark-theme in
# impl_startup). One package that Conflicts/Replaces/Provides Ubuntu's split rhythmbox-* packages; held so an archive
# rhythmbox can't swap it for a build without those changes. Source record: userpatches/rhythmbox/ (build script +
# patch; the script fetches and sha256-checks the GNOME tarball). Codecs installed explicitly (the deb only Recommends
# them): libav = ALAC/AAC/APE/DSD/WMA, good = FLAC/WAV, bad = AIFF, ugly = MP3 extras.
# VLC is no longer in the image (user, 2026-09-26): Rhythmbox plays music, mpv stays the video player.
if ls "$OV"/debs/rhythmbox/rhythmbox_*.deb >/dev/null 2>&1; then
	apt-get install -y -qq --no-install-recommends "$OV"/debs/rhythmbox/rhythmbox_*.deb gstreamer1.0-libav \
		gstreamer1.0-plugins-good gstreamer1.0-plugins-bad gstreamer1.0-plugins-ugly gvfs-backends >/dev/null \
		&& apt-mark hold rhythmbox >/dev/null && log "rhythmbox: $(dpkg-query -W -f='${Version}' rhythmbox) (held) + gstreamer codecs" \
		|| warn "rhythmbox install failed"
else
	warn "no rhythmbox deb in overlay/debs/rhythmbox — no music player in the image"
fi
# Armbian's desktop "mid" tier (armbian-configng desktops/yaml/common.yaml) installs vlc for every desktop. Pi-Desktop
# drops it (2026-09-26): Ubuntu's VLC 3.0.23 freezes the picture on Plaid with its default hardware decoding, and the
# old backport + software-decode override is gone. Purge exactly the installed vlc/libvlc packages (no autoremove).
if [[ $PDDE == kde ]]; then
	# KDE: Phonon's VLC backend (Okular, notifications) needs libvlc5, libvlccore9, vlc-data, vlc-plugin-base and
	# vlc-plugin-video-output; purge only the VLC player, through safe_purge (refuses if anything else would go).
	safe_purge vlc vlc-bin vlc-l10n vlc-plugin-qt vlc-plugin-skins2 vlc-plugin-notify vlc-plugin-samba vlc-plugin-access-extra \
		vlc-plugin-video-splitter vlc-plugin-visualization libvlc-bin || warn "vlc player purge refused on KDE"
	VLCP=""
else
VLCP=$(dpkg-query -W -f='${db:Status-Abbrev} ${Package}\n' 'vlc*' 'libvlc*' 2>/dev/null | awk '$1 ~ /^[ih]i/ {print $2}')
fi
if [[ -n $VLCP ]]; then
	apt-mark unhold $VLCP >/dev/null 2>&1
	apt-get purge -y -qq $VLCP >/dev/null && log "vlc: purged $(echo $VLCP | wc -w) packages that Armbian's desktop list installed" || warn "vlc purge failed"
fi
dpkg -s vlc >/dev/null 2>&1 && warn "vlc STILL installed after the purge"
# Disc burning: Brasero (GNOME's burner; pairs with Rhythmbox 3.5.1's brasero burn plugin) + cdrkit backends + cdrdao.
# Installed cleanly on the daily driver 2026-09-26 (8 pkgs incl. wodim/growisofs/genisoimage/libao). DVD playback is mpv
# (dvdnav/libbluray already in); libdvdcss is NOT shipped (DMCA) - users can build it with libdvd-pkg themselves.
apt-get install -y -qq --no-install-recommends brasero brasero-cdrkit cdrdao >/dev/null \
	&& log "burning: brasero $(dpkg-query -W -f='${Version}' brasero) + cdrkit + cdrdao" || warn "brasero install failed"

# ---------------------------------------------------------------- desktop extras
# no zram-tools: Armbian zram-config already sets up /dev/zram0 swap; both at once = zramswap.service fails every boot
if [[ $PDDE == kde ]]; then
	# zenity: every first-click installer opens with a zenity dialog (GNOME's desktop list brings it, configng's KDE list does
	# not); the GTK 4 + libadwaita typelibs for the Network Drive and Killswitch windows; flatpak for Pro Updates' per-user
	# Flathub offer (GNOME gets it through GNOME Software's plugin, kept below).
	apt-get install -y -qq --no-install-recommends plasma-systemmonitor iw fastfetch zenity gir1.2-gtk-4.0 gir1.2-adw-1 flatpak >/dev/null 2>&1 || warn "desktop extras install had errors"
	for p in zenity gir1.2-gtk-4.0 gir1.2-adw-1 flatpak; do dpkg -s "$p" >/dev/null 2>&1 || warn "KDE extras: $p NOT installed"; done
	# Spectacle: KDE's screenshot tool, on PrtScn and Meta+Shift+S by its own default shortcut (2026-12-24; GNOME has its
	# own). It brings OpenCV (core, imgproc), TBB, hwloc and the reference BLAS/LAPACK, about 23 MiB installed; without
	# Recommends there is no tesseract, so its text recognition has no engine.
	apt-get install -y -qq --no-install-recommends kde-spectacle >/dev/null \
		&& log "screenshots: spectacle $(dpkg-query -W -f='${Version}' kde-spectacle)" || warn "spectacle install failed"
else
	apt-get install -y -qq --no-install-recommends gnome-system-monitor iw fastfetch dconf-cli gnome-tweaks >/dev/null 2>&1 || warn "desktop extras install had errors"
fi
# Killswitch (Pi-Desktop's, GPL-3.0-or-later; shipped from 4.5, 2026-10-10): lists mounts, flags the stale (hung)
# network ones and detaches exactly that mount (one umount -f -l via pkexec, so an automount trigger underneath stays;
# GVfs mounts via gio). Never offers the system's own filesystems or the user's home. GTK4 + libadwaita (both in the
# image); in the app grid's Utilities folder (10-pidesktop-shell).
dpkg -s pkexec >/dev/null 2>&1 || apt-get install -y -qq --no-install-recommends pkexec >/dev/null || warn "pkexec install failed (Killswitch needs it)"
install -Dm0755 -o root -g root "$OV"/usr/local/bin/killswitch /usr/local/bin/killswitch
install -Dm0644 -o root -g root "$OV"/usr/local/share/applications/org.pidesktop.Killswitch.desktop /usr/local/share/applications/org.pidesktop.Killswitch.desktop
# Network Drive (Plaid Pi's, GPL-3.0-or-later; from 5.5): adds a NAS share as a kernel CIFS mount under /mnt/NAME
# (one /etc/fstab line between "# pidesktop-netdrive NAME" markers, systemd automount, unmounted after 15 idle
# minutes, never blocks boot). Films opened through GVfs (smb://) are read without read-ahead and skip when the NAS
# pauses; the kernel mount reads ahead 32 MiB for every program. The dialog collects the details; the root helper
# (pkexec) takes the password on stdin and keeps it in /etc/pidesktop/netdrive/NAME.cred (0600). cifs-utils comes
# with the *.local block below.
install -Dm0755 -o root -g root "$OV"/usr/local/sbin/pidesktop-netdrive /usr/local/sbin/pidesktop-netdrive
install -Dm0755 -o root -g root "$OV"/usr/local/bin/pidesktop-netdrive-dialog /usr/local/bin/pidesktop-netdrive-dialog
install -Dm0644 -o root -g root "$OV"/usr/share/polkit-1/actions/org.pidesktop.netdrive.policy /usr/share/polkit-1/actions/org.pidesktop.netdrive.policy
install -Dm0644 -o root -g root "$OV"/usr/local/share/applications/org.pidesktop.NetworkDrive.desktop /usr/local/share/applications/org.pidesktop.NetworkDrive.desktop
log "network drive: helper, dialog, polkit action, launcher"
# Pro Updates 2.0.0 (github.com/defcom5-rockchip/pro-updates, GPL-3.0-or-later): the update window. A .deb, so dpkg
# tracks it and `apt remove pro-updates` works. It adds NO Flatpak remote (Flathub only per user, after asking), runs
# nothing in the background, and does root work through one pkexec helper. Its Ubuntu Pro section says "not checked"
# here (Armbian replaces the Pro client). /etc/pro-updates/pinned keeps it from offering Flathub swaps for our builds.
install -Dm0644 -o root -g root "$OV"/etc/pro-updates/pinned /etc/pro-updates/pinned
PUDEB=$(ls "$OV"/debs/pro-updates/pro-updates_*_all.deb 2>/dev/null | tail -1)
if [[ -n $PUDEB ]]; then
	if apt-get install -y -qq --no-install-recommends "$PUDEB" >/tmp/pro-updates-install.log 2>&1; then
		log "pro-updates $(dpkg-query -W -f='${Version}' pro-updates) installed"
	else
		warn "pro-updates install failed: $(tail -3 /tmp/pro-updates-install.log | tr '\n' ' ')"
	fi
	rm -f /tmp/pro-updates-install.log
else
	warn "pro-updates .deb missing from the overlay"
fi
# yt-dlp, the nightly build (mpv plays YouTube URLs through it), in /usr/local/bin, recorded as Pro Updates' own so its
# window keeps it current. Checked with Pro Updates' own code and pins: the checksum list must carry a good signature from
# the pinned yt-dlp key, the file must match it, and the version inside the file must be at least tools.json's min_tag.
# The bytes checked are the bytes written. yt-dlp itself is not started here; the first-boot check runs it. Deno is NOT
# preinstalled (its licence notices would have to ship with it): Pro Updates offers it the first time its window opens.
# Anything missing or failing refuses the image.
if TOOLS_OUT=$(umask 022; python3 -I -B - "$OV"/tools 2>&1 <<'PY'
import hashlib, importlib.machinery, importlib.util, io, os, re, sys, zipfile
tl = sys.argv[1]
ld = importlib.machinery.SourceFileLoader("puh", "/usr/libexec/pro-updates/pro-updates-helper")
H = importlib.util.module_from_spec(importlib.util.spec_from_loader("puh", ld)); ld.exec_module(H)
y = H.load_tools()["yt-dlp"]
def read(n):
    with open(os.path.join(tl, n), "rb") as fh: return fh.read()
sums, data = read("yt-dlp.SHA2-256SUMS"), read("yt-dlp")
if not H.sig_ok(sums, read("yt-dlp.SHA2-256SUMS.sig"), y["keyring"], y["fingerprint"]):
    sys.exit("the checksum list has no good signature from the pinned yt-dlp key")
sha = hashlib.sha256(data).hexdigest()
if sha != H.sums_entry(sums, y["asset"]): sys.exit("the file does not match its signed checksum")
with zipfile.ZipFile(io.BytesIO(data)) as z:
    m = re.search(r"^__version__ = '([^']+)'$", z.read("yt_dlp/version.py").decode(), re.M)
tag = m.group(1) if m else ""
if not H.TAG_RE.fullmatch(tag) or H.tag_key(tag) < H.tag_key(y["min_tag"]):
    sys.exit(f"the file's version {tag!r} is not a nightly of at least {y['min_tag']}")
dest, new = y["dest"], y["dest"] + ".new"
os.makedirs(os.path.dirname(dest), exist_ok=True)
with open(new, "wb") as fh: fh.write(data)
os.chmod(new, 0o755); os.replace(new, dest)
H.write_state("yt-dlp", sha, tag)
print(f"yt-dlp nightly {tag} (signature good)")
PY
); then
	log "tools: $TOOLS_OUT"
else
	warn "CRITICAL: yt-dlp: $TOOLS_OUT — refusing to finish this image"; exit 1
fi

# ---------------------------------------------------------------- identity: Pi-Desktop, engine stays Ubuntu; Armbian cosmetics off, boot glue kept
# Armbian's base-files puts its own PRETTY_NAME in /etc/os-release (a regular file, not a symlink) -> the name keeper sets
# both files now and a DPkg::Post-Invoke hook re-applies it after any base-files upgrade from apt.armbian.com.
echo "${PDV}" > /etc/pi-desktop-release
install -m0755 "$OV"/usr/local/sbin/pidesktop-os-release /usr/local/sbin/pidesktop-os-release
install -Dm0644 "$OV"/etc/apt/apt.conf.d/99pidesktop-os-release /etc/apt/apt.conf.d/99pidesktop-os-release
install -Dm0644 "$OV"/etc/apt/apt.conf.d/52pidesktop-unattended /etc/apt/apt.conf.d/52pidesktop-unattended && log "apt: daily job on (Armbian ships it off), unattended = Ubuntu security + browser vendors"
# The daily job must not fire the moment the system boots: Ubuntu's Persistent=true timers run a missed day at boot, and on a
# first boot that upgrade ran during the first-login wizard, which waits for the boot to settle (2026-11-01). 15/25 min after boot instead.
install -Dm0644 -o root -g root "$OV"/etc/systemd/system/apt-daily.timer.d/10-pidesktop-boot.conf /etc/systemd/system/apt-daily.timer.d/10-pidesktop-boot.conf
install -Dm0644 -o root -g root "$OV"/etc/systemd/system/apt-daily-upgrade.timer.d/10-pidesktop-boot.conf /etc/systemd/system/apt-daily-upgrade.timer.d/10-pidesktop-boot.conf
log "apt: daily timers run 15/25 min after boot, never as a catch-up at boot"
# NetworkManager's connectivity check off: the file of the same name in /etc replaces Ubuntu's (which fetches
# connectivity-check.ubuntu.com over plain HTTP every few minutes). Its header says what is lost and how to undo it.
install -Dm0644 -o root -g root "$OV"/etc/NetworkManager/conf.d/20-connectivity-ubuntu.conf /etc/NetworkManager/conf.d/20-connectivity-ubuntu.conf \
	&& log "network: connectivity check off (no connectivity-check.ubuntu.com)" || warn "network: could not switch the connectivity check off"
install -Dm0644 "$OV"/etc/systemd/system.conf.d/60-pidesktop-watchdog.conf /etc/systemd/system.conf.d/60-pidesktop-watchdog.conf && log "watchdog: RuntimeWatchdogSec=30s (dw_wdt resets a hung board)"
# rpcbind (port 111) listened from the first boot, pulled in by Armbian's NFS client packages. Disabled, not masked: an
# NFSv3 mount still starts it on demand.
systemctl disable rpcbind.socket rpcbind.service >/dev/null 2>&1 && log "rpcbind: off by default (starts on demand for NFSv3)" || true
printf '%s\n' "$PDNAME" > /etc/pi-desktop-name
# KDE's About this System (and kinfo) compose "NAME VERSION_ID" ("Plaid Pi 26.04") unless a distro file names the product
[[ $PDDE == kde ]] && printf '[General]\nName=%s\nVersion=%s\n' "$PDNAME" "$PDV" > /etc/xdg/kcm-about-distrorc && log "KDE About: $PDNAME $PDV"
/usr/local/sbin/pidesktop-os-release
grep -q "${PDNAME} ${PDV}" /etc/os-release && log "os-release: $(grep PRETTY_NAME /etc/os-release)" || warn "PRETTY_NAME not applied to /etc/os-release"
echo plaidpi > /etc/hostname; sed -i "s/127.0.1.1.*/127.0.1.1\tplaidpi/" /etc/hosts
# "pidesktop" is only the pre-setup name: Armbian's first login never asks for a computer name, and two Pi-Desktops on one
# network would clash (mDNS, Samba). Ask right after the account is created, suggesting <username>-plaidpi (2026-09-26).
install -Dm0755 -o root -g root "$OV"/usr/local/sbin/pidesktop-set-hostname /usr/local/sbin/pidesktop-set-hostname
_fl=/usr/lib/armbian/armbian-firstlogin
# Armbian's first-login script is GPL-2.0 and this build changes it (here and further down): say so in its header, with
# the date, as that licence asks of a changed file.
if [[ -f $_fl ]] && ! grep -q 'Changed for Plaid Pi' "$_fl"; then
	sed -i '0,/^# warranty of any kind, whether express or implied\.$/s//&\n#\n# Changed for Plaid Pi when the image was built ('"$(date -u +%F)"'): most changed lines are marked "Plaid Pi", "Pi-Desktop" or "pidesktop".\n# All the edits are in customize-image.sh of https:\/\/github.com\/defcom5-rockchip\/pi-desktop-recipe/' "$_fl"
	grep -q 'Changed for Plaid Pi' "$_fl" && bash -n "$_fl" && log "first login: change notice added to Armbian's script" || warn "first login: change notice NOT added (the script's header changed?)"
fi
if [[ -f $_fl ]] && ! grep -q pidesktop-set-hostname "$_fl"; then
	sed -i '/^\t# ask user to select automated locales or not$/i\
\t# Pi-Desktop: ask for the computer name (the image ships as "plaidpi"; two on one network would clash)\
\ttrap '"''"' 2\
\tPRESET_HOSTNAME="${PRESET_HOSTNAME:-}" /usr/local/sbin/pidesktop-set-hostname "${RealUserName:-}"\
\ttrap - INT\
' "$_fl"
fi
grep -q pidesktop-set-hostname "$_fl" 2>/dev/null && bash -n "$_fl" && log "first login: asks for the computer name" || warn "first login: computer-name step NOT inserted (armbian-firstlogin changed?)"
# A Wi-Fi radio that is on but joined to nothing scans the 2.4 GHz band every few seconds (NetworkManager's disconnected-state
# scans, back-off 5 s -> ~1 min), and on the shared Wi-Fi/Bluetooth chip that makes Bluetooth audio stutter — A/B/A by ear on two
# boards, PipeWire and HCI error-free, coex params loaded (2026-11-01). The wizard has just offered Wi-Fi: if no network was set
# up and a wired connection is in use, switch the radio off and say so. The network icon turns it back on at any time.
if [[ -f $_fl ]] && ! grep -q pidesktop-wifi-radio "$_fl"; then
	# Before armbian-firstlogin's per-display-manager block (its comment line "rpardini: hacks per-dm"), so the step runs for
	# GDM (5B, GNOME) as well as SDDM: until 2026-12-23 it was inserted before an SDDM-only line and never ran on GNOME.
	sed -i '/^\t# rpardini: hacks per-dm/i\
\t# pidesktop-wifi-radio: Plaid Pi — a searching Wi-Fi radio makes Bluetooth audio stutter; off when wired and no Wi-Fi network was set up\
\tif command -v nmcli >/dev/null \&\& [ "$(nmcli -t radio wifi 2>/dev/null)" = enabled ] \&\& ! nmcli -t -f TYPE con show 2>/dev/null | grep -q "^802-11-wireless" \&\& nmcli -t -f TYPE con show --active 2>/dev/null | grep -q "^802-3-ethernet"; then\
\t\tnmcli radio wifi off \&\& echo -e "\\nWi-Fi switched off: no Wi-Fi network was set up and the wired connection is in use (a searching Wi-Fi radio makes Bluetooth audio stutter). The network icon turns it back on at any time."\
\tfi\
' "$_fl"
fi
grep -q pidesktop-wifi-radio "$_fl" 2>/dev/null && bash -n "$_fl" && log "first login: Wi-Fi radio off when wired and no Wi-Fi network set up" || warn "first login: Wi-Fi radio step NOT inserted (armbian-firstlogin changed?)"
# Time zone and language at first login: Plaid Pi's short menu (pidesktop-set-timezone) instead of Armbian's location lookup and
# its lists (the maintainer, 2026-11-28: "we gotta fix that back to simple"; "short menu but add china, taiwan, japan").
# Why: Armbian looks the zone up from the public IP (ipinfo.io, then ipwhois.app over plain http). On 2026-11-28 ipwhois.app
# answered "Rate limit exceeded": the zone became "null", every locale was enabled and generated for many minutes, and a restart
# left the board without its desktop; the fallback lists (341 locales, and tzselect's three
# levels) were no better. Armbian's step still runs for its Wi-Fi offer (no internet: connect a wireless network), with a local
# check (a default route) in place of asking ipinfo.io, and returns before the lookup; nothing is sent anywhere.
install -Dm0755 -o root -g root "$OV"/usr/local/sbin/pidesktop-set-timezone /usr/local/sbin/pidesktop-set-timezone
if [[ -f $_fl ]] && ! grep -q pidesktop-set-timezone "$_fl"; then
	python3 - "$_fl" <<'PY' || warn "CRITICAL: first login: time-zone menu NOT inserted (armbian-firstlogin changed?)"
import sys
p = sys.argv[1]; s = open(p).read()
def one(old, new, count=1):
    global s
    n = s.count(old)
    if n != count: sys.exit(f"anchor found {n} times, want {count}: {old[:70]!r}")
    s = s.replace(old, new)
one(". /usr/lib/armbian/armbian-common\n",
    ". /usr/lib/armbian/armbian-common\n"
    "# Plaid Pi: \"is there internet?\" from a default route, without asking an outside service for this board's address\n"
    "pidesktop_online() { ip -4 route show default 2>/dev/null | grep -q . && echo online; }\n")
one("curl --max-time 5 -s https://ipinfo.io/ip", "pidesktop_online", count=3)
one("\t# Call the geolocation API and capture the output\n",
    "\t# Plaid Pi: no location lookup and no locale or time-zone lists here; pidesktop-set-timezone asks (after this step)\n"
    "\t[ -n \"${PIDESKTOP_REGION:-}\" ] && return 0\n"
    "\t# Call the geolocation API and capture the output\n")
one("\tset_timezone_and_locales || exit 1\n",
    "\tPIDESKTOP_REGION=1 set_timezone_and_locales || exit 1\n"
    "\tPRESET_TIMEZONE=\"${PRESET_TIMEZONE:-}\" PRESET_LOCALE=\"${PRESET_LOCALE:-}\" /usr/local/sbin/pidesktop-set-timezone \"${RealUserName:-}\" || exit 1\n")
open(p + ".new", "w").write(s)
PY
	[[ -f $_fl.new ]] && bash -n "$_fl.new" && cat "$_fl.new" > "$_fl"
	rm -f "$_fl.new"
fi
if grep -q '/usr/local/sbin/pidesktop-set-timezone' "$_fl" 2>/dev/null && ! grep -q 'ipinfo.io' "$_fl" && bash -n "$_fl" && [[ -x /usr/local/sbin/pidesktop-set-timezone ]]; then
	log "first login: Plaid Pi's short time-zone menu, no location lookup (nothing sent anywhere)"
else
	warn "CRITICAL: first login: time-zone menu NOT in place (armbian-firstlogin changed?)"
fi
# Armbian's first login turns on GDM autologin for the new user ("1st run goes without login"). Plaid Pi shows the login
# screen (lock screen, several users, and the branding lives there): keep the file it writes, with autologin off.
if [[ -f $_fl ]] && grep -q 'AutomaticLoginEnable = true' "$_fl"; then
	sed -i 's/AutomaticLoginEnable = true/AutomaticLoginEnable = false/' "$_fl"
	bash -n "$_fl" && log "first login: GDM autologin stays off" || warn "first login: autologin edit broke armbian-firstlogin"
else
	warn "first login: no 'AutomaticLoginEnable = true' in armbian-firstlogin — check it does not enable autologin another way"
fi
# The SDDM branch of the same script writes /etc/sddm.conf.d/autologin.conf for the first session: send that heredoc
# to /dev/null instead, so a KDE image shows SDDM's login screen too (pidesktop-login-screen-sddm.service is the
# boot-time safety net). Harmless on GNOME, where that branch never runs.
if [[ -f $_fl ]] && grep -q 'cat <<- EOF > /etc/sddm.conf.d/autologin.conf' "$_fl"; then
	sed -i 's#cat <<- EOF > /etc/sddm.conf.d/autologin.conf#cat <<- EOF > /dev/null   \# Plaid Pi: no SDDM autologin#' "$_fl"
	bash -n "$_fl" && log "first login: SDDM autologin stays off" || warn "first login: SDDM autologin edit broke armbian-firstlogin"
elif [[ $PDDE == kde ]]; then
	warn "first login: SDDM autologin line not found in armbian-firstlogin — check how it enables autologin now"
fi
# Root's password at the first login (known issue SYS-6, found 2026-12-07). The framework builds every image with the root
# password "1234" (its default for ROOTPWD, lib/functions/configuration/main-config.sh), and Armbian's first login asks
# for a new one but took two empty answers: passwd refuses an empty password, its message was thrown away, and root kept
# "1234" for good (that works at a console and with su, not over SSH). Now two empty answers mean "no root password":
# root is locked (usermod -p '*': no password logs in as root, as on stock Ubuntu) at the end of the setup, when the new
# account exists and is in the sudo group. Root is not locked in the image, and not before the end of the setup, on
# purpose: the setup switches the console's automatic login off before its first question, so one that is cut short (a
# refused user name, Ctrl-C, a power cut) needs root's password to get back in. With root locked from the start nobody
# could log in after that (found by review, 2026-12-08). Replayed in a VM with the 7.5 image's own files: two empty
# answers, a typed password, Ctrl-C at the user name, a power cut after the account was made, and passwords that
# passwd refuses.
# More of the same family: a user name that is a system account ("root") was taken for a half-made user and was given
# the new password, or none; a name that is only a group ("users") failed after every question; passwd's result was
# thrown away for the account too, so a password it refuses (bash's echo prints nothing for "-n") left an account
# nobody can log in to: it is asked again now, and root is locked only if the new account can log in and is in the
# sudo group. An account made without a password (Armbian allows it) is told what that means.
if [[ -f $_fl ]] && ! grep -q pidesktop-root-lock "$_fl"; then
	python3 - "$_fl" <<'PY' || warn "first login: the root-password edits were not made (armbian-firstlogin changed?)"
import sys
p = sys.argv[1]; s = open(p).read()
def one(old, new, count=1):
    global s
    n = s.count(old)
    if n != count: sys.exit(f"anchor found {n} times, want {count}: {old[:70]!r}")
    s = s.replace(old, new)
# 1. two empty answers to the root question: set nothing, remember it
one('\t\tif [[ "$first_input" == "$second_input" ]]; then\n\t\t\t# minimal might not have this\n',
    '\t\tif [[ -z "$first_input$second_input" ]]; then\n'
    '\t\t\t# Plaid Pi (pidesktop-root-lock): two empty answers = no root password wanted. Armbian went on to passwd, which\n'
    '\t\t\t# refuses an empty password (message thrown away), and root kept the build\'s "1234". Locked at the end instead.\n'
    '\t\t\tPIDESKTOP_ROOT_LOCK=1\n'
    '\t\t\techo -e "\\nNo root password chosen. When this setup is finished, root is locked (nobody can log in as root) and your own account does administrator work with sudo. Until then root keeps the password it has now (1234 on a new image)."\n'
    '\t\t\tbreak\n'
    '\t\telif [[ "$first_input" == "$second_input" ]]; then\n\t\t\t# minimal might not have this\n')
# 2. a user name that is a system account
one('\t\t[ -z "$RealUserName" ] && return\n',
    '\t\t[ -z "$RealUserName" ] && return\n'
    '\t\t# Plaid Pi (pidesktop-system-name): "root", "daemon", "nobody" and the like exist already. The branch below took\n'
    '\t\t# such a name (an account without /home/<name>) for a half-made user and gave it the new password, or none.\n'
    '\t\t# A name that is only a group ("users", "sudo") made useradd fail after every question had been asked.\n'
    '\t\tif { pd_uid=$(id -u "$RealUserName" 2>/dev/null) && { [ "$pd_uid" -lt 1000 ] || [ "$pd_uid" -gt 60000 ]; }; } || { ! id "$RealUserName" > /dev/null 2>&1 && getent group "$RealUserName" > /dev/null 2>&1; }; then\n'
    '\t\t\techo -e "\\n\\x1B[91mError\\x1B[0m: $RealUserName is a name the system uses, choose another name"\n'
    '\t\t\tRealUserName=""\n'
    '\t\t\t[ -n "$PRESET_USER_NAME" ] && return 1\n'
    '\t\t\tcontinue\n'
    '\t\tfi\n')
# 3. an account without a password: Armbian allows it; say what it means
one('\t\t\telse\n\t\t\t\tpasswd -d "$RealUserName" > /dev/null 2>&1\n\t\t\tfi\n',
    '\t\t\telse\n\t\t\t\tpasswd -d "$RealUserName" > /dev/null 2>&1\n'
    '\t\t\t\t# Plaid Pi (pidesktop-empty-password): Armbian allows an account without a password; say what that means\n'
    '\t\t\t\techo -e "\\n\\e[0;31mWarning:\\x1B[0m $RealUserName has no password. Anyone at this computer, and any program running on it, can use this account and sudo without one. To set one later: open a terminal and type passwd"\n'
    '\t\t\tfi\n')
# 4. the end of the setup: lock root if no root password was wanted
one('\t# force a full firstlogin rerun.\n\tFIRSTLOGIN_SUCCESS=1\n',
    '\t# force a full firstlogin rerun.\n'
    '\t# Plaid Pi (pidesktop-root-lock): both root answers were empty. Everything that must work is set up and the new\n'
    '\t# account can use sudo, so root (still on the build\'s "1234") is locked now: no password logs in as root.\n'
    '\tif [[ -n "${PIDESKTOP_ROOT_LOCK:-}" ]]; then\n'
    '\t\tpd_acct=$(passwd -S "${RealUserName:-}" 2>/dev/null | cut -d" " -f2)\n'
    '\t\tif [[ "$pd_acct" == P || "$pd_acct" == NP ]] && id -nG "${RealUserName:-}" 2>/dev/null | tr " " "\\n" | grep -qx sudo && usermod -p \'*\' root; then\n'
    '\t\t\techo -e "\\nRoot is now locked: nobody can log in as root. For administrator work, put sudo in front of a command and give your own password."\n'
    '\t\telse\n'
    '\t\t\techo -e "\\n\\e[0;31mWarning:\\x1B[0m root was NOT locked and keeps the password it has (1234 on a new image). Log in as root and set your own: passwd"\n'
    '\t\tfi\n'
    '\tfi\n'
    '\tFIRSTLOGIN_SUCCESS=1\n')
# 5. Ctrl-C at the account step: no account, and root is the only login left
one('\techo -e "\\nDisabling user account creation procedure\\n"\n',
    '\techo -e "\\nDisabling user account creation procedure\\n"\n'
    '\t# Plaid Pi (pidesktop-root-lock): no account, and no root password was chosen: root is the only login left\n'
    '\t[[ -n "${PIDESKTOP_ROOT_LOCK:-}" ]] && echo -e "\\e[0;31mWarning:\\x1B[0m no root password was chosen, so root keeps the password it has (1234 on a new image). Set your own now: passwd\\n"\n')
# 6. root: passwd refused what was typed (its message is thrown away): treat it as "no root password", never leave 1234 in silence
one('\t\t\t) | passwd root > /dev/null 2>&1\n\t\t\tbreak\n',
    '\t\t\t) | passwd root > /dev/null 2>&1 || {\n'
    '\t\t\t\t# Plaid Pi (pidesktop-passwd-result): passwd did not take it; go the "no root password" way\n'
    '\t\t\t\tPIDESKTOP_ROOT_LOCK=1\n'
    '\t\t\t\techo -e "\\n\\e[0;31mWarning:\\x1B[0m that root password was not accepted. Root is locked when this setup is finished instead; until then it keeps the password it has now (1234 on a new image)."\n'
    '\t\t\t}\n'
    '\t\t\tbreak\n')
# 7. the account: same
one('\t\t\t\t) | passwd "$RealUserName" > /dev/null 2>&1\n',
    '\t\t\t\t) | passwd "$RealUserName" > /dev/null 2>&1 || {\n'
    '\t\t\t\t\t# Plaid Pi (pidesktop-passwd-result): passwd did not take it; ask again instead of leaving an account nobody can log in to\n'
    '\t\t\t\t\techo -e "\\n\\x1B[91mError\\x1B[0m: that password was not accepted, choose another"\n'
    '\t\t\t\t\t[ -n "$PRESET_USER_PASSWORD" ] && return 1\n'
    '\t\t\t\t\tcontinue\n'
    '\t\t\t\t}\n')
open(p + ".new", "w").write(s)
PY
	[[ -f $_fl.new ]] && bash -n "$_fl.new" && cat "$_fl.new" > "$_fl"
	rm -f "$_fl.new"
fi
if [[ $(grep -c pidesktop-root-lock "$_fl" 2>/dev/null) -eq 3 ]] && grep -q pidesktop-system-name "$_fl" && grep -q pidesktop-empty-password "$_fl" && [[ $(grep -c pidesktop-passwd-result "$_fl") -eq 2 ]] && bash -n "$_fl"; then
	log "first login: two empty root answers lock root when the setup is finished; names the system uses are refused; a password passwd refuses is asked again; an account without a password is told so"
else
	warn "CRITICAL: first login: the root-password edits are NOT in place (root would keep the build's 1234) — refusing to finish this image"; exit 1
fi
printf '%s %s (Linux \\r) — \\l\n\n' "$PDNAME" "$PDV" > /etc/issue
apt-get purge -y -qq armbian-zsh armbian-config armbian-plymouth-theme 2>/dev/null || true   # keep armbian-bsp-cli-* (boot scripts, firstlogin) + armbian-firmware
for f in /etc/update-motd.d/*armbian*; do [[ -f $f ]] && chmod -x "$f"; done
# Privacy audit before the 4.0 release (2026-10-03): nothing in the image may phone home on its own.
#  - whoopsie, Ubuntu's crash-report UPLOADER, cannot be removed: gnome-control-center Depends on whoopsie-preferences,
#    which depends on whoopsie (apt refuses the purge against our held Settings package). So it is switched off twice:
#    both units masked (whoopsie.path watches /var/crash for *.upload files; nothing here ever creates one, since
#    apport-gtk is absent and automatic reporting is off) and report_crashes=false in /etc/default/whoopsie.
#    apport itself stays: it only writes local /var/crash files, useful for debugging, and never uploads by itself.
#  - armbian-quotes fetches a quote of the day from github.armbian.com by cron: the cron job goes.
#  Still contacting the network by design and disclosed in PRIVACY.md: apt (Ubuntu/Armbian/PPAs), unattended-upgrades,
#  fwupd's LVFS metadata refresh, chrony (Ubuntu's NTS pools), mDNS on the LAN, and the
#  first-login wizard's IP-based timezone/locale suggestion (Armbian's; on the list to replace).
if dpkg -s whoopsie >/dev/null 2>&1; then
	systemctl mask whoopsie.path whoopsie.service >/dev/null 2>&1 || true
	[[ -f /etc/default/whoopsie ]] && sed -i 's/^report_crashes=.*/report_crashes=false/' /etc/default/whoopsie
	grep -q '^report_crashes=' /etc/default/whoopsie 2>/dev/null || echo 'report_crashes=false' >> /etc/default/whoopsie
	if [[ $(readlink /etc/systemd/system/whoopsie.path) == /dev/null && $(readlink /etc/systemd/system/whoopsie.service) == /dev/null ]]; then
		log "privacy: whoopsie kept (Settings depends on it) but masked, report_crashes=false"
	else
		warn "privacy: whoopsie units NOT masked"
	fi
else
	log "privacy: whoopsie not installed"
fi
rm -f /etc/cron.d/armbian-quotes /etc/cron.daily/armbian-quotes 2>/dev/null
ls /etc/cron.d/armbian-quotes >/dev/null 2>&1 && warn "privacy: armbian-quotes cron still present" || log "privacy: armbian-quotes cron absent"
# Armbian's 20-ip-info curls ipv4.whatismyip.akamai.com at every login to print a WAN address: off, with the rest of the
# Armbian banner. Only our one-line 05-pi-desktop and the unattended-upgrades notice remain.
[[ -f /etc/default/armbian-motd ]] && sed -i 's/^MOTD_DISABLE=.*/MOTD_DISABLE="header ap-info ip-info containers-info sysinfo tips updates commands fwupd autoreboot-warn armbian-config"/' /etc/default/armbian-motd
# Canonical's IP policy (modified images must not carry Ubuntu's trademarks): the Ubuntu wallpaper and docs packages leave,
# the OS name is Plaid Pi, formerly Pi-Desktop (pidesktop-os-release keeps NAME/PRETTY_NAME/LOGO/URLs; ID=ubuntu stays for apt/PPA tooling).
# ubuntu-wallpapers CANNOT go: Ubuntu's gnome-shell package depends on it. It stays installed and unused: its entries are
# hidden from Settings > Appearance (the chooser XMLs are diverted away) and the default wallpaper is ours.
# ubuntu-docs stays too: gnome-user-docs (GNOME's Help content) depends on it on Ubuntu; it is documentation, not a mark.
safe_purge plymouth-theme-ubuntu-text || true
# armbian-imager: Armbian's branded SD-card writer, pulled in by their desktop package list; it loses its update source
# once the resolute-desktop component goes (config hook). safe_purge refuses if anything else would go with it.
safe_purge armbian-imager || true
# GNOME Software goes (the maintainer's decision, 2026-10-10, as on the maintainer's own Plaid): Pro Updates is the update window, the daily apt job
# installs security updates, first-click installers and apt add apps. It also stops GNOME Software's background update
# downloads (PRIVACY.md). Nothing else depends on it (gnome-control-center lists it only as an alternative).
if [[ $PDDE == kde ]]; then   # same decision for KDE's store: Discover (and its PackageKit/Flatpak/fwupd/snap backends)
	_dp=$(dpkg-query -W -f='${db:Status-Abbrev} ${Package}\n' 'plasma-discover*' 2>/dev/null | awk '$1 ~ /^.i/ {print $2}' | xargs)
	[[ -n $_dp ]] && { safe_purge $_dp || true; }
	log "KDE: Discover removed [${_dp:-not installed}]"
	# snapd came in with Discover's snap backend (Recommends) and is enabled; the GNOME image has none (PRIVACY.md).
	safe_purge snapd || warn "snapd purge refused"
	# Apps the KDE desktop list brings that duplicate a KDE app or that the GNOME edition never ships (the maintainer,
	# 2026-10-29: "apps we don't need?"): Terminator (Konsole), KWrite (Kate), GNOME Help + its documents (KDE Help
	# Center), Transmission, Qrca (a barcode scanner without a camera), Software Sources / Additional Drivers (Qt).
	# One safe_purge per app: each refuses on its own if anything else would leave with it.
	for _app in "terminator" "kwrite" "yelp gnome-user-docs" "transmission-gtk transmission-common" "qrca" "software-properties-qt"; do
		safe_purge $_app || warn "KDE app trim: [$_app] kept (purge refused)"
	done
	# keep what the GNOME image keeps: fwupd (firmware updates, PRIVACY.md lists its timer) and flatpak would otherwise
	# leave with the hook's autoremove once Discover's backends are gone
	for p in fwupd flatpak; do dpkg -s "$p" >/dev/null 2>&1 && apt-mark manual "$p" >/dev/null; done
else
safe_purge gnome-software gnome-software-common gnome-software-plugin-deb gnome-software-plugin-flatpak \
	gnome-software-plugin-fwupd gnome-software-plugin-snap || true
fi
# flatpak stays (Pro Updates offers Flathub apps per user): mark it manual, or the next `apt autoremove` would take it.
# libflatpak0 was only there for GNOME Software's Flatpak plugin (the flatpak command does not use it).
dpkg -s flatpak >/dev/null 2>&1 && apt-mark manual flatpak >/dev/null
safe_purge libflatpak0 || true
log "after the GNOME Software purge, apt autoremove would remove: [$(apt-get -s autoremove 2>/dev/null | awk '/^Remv /{print $2}' | xargs)]"
[[ $PDDE == gnome ]] && for x in /usr/share/gnome-background-properties/*ubuntu*.xml /usr/share/gnome-background-properties/*resolute*.xml; do
	[[ -f $x ]] && dpkg-divert --quiet --add --rename --divert "$x.pidesktop-hidden" "$x"
done
log "branding: Ubuntu wallpapers hidden from the chooser ($(ls /usr/share/gnome-background-properties/*.pidesktop-hidden 2>/dev/null | wc -l) lists diverted); ubuntu-docs kept for GNOME Help"
# Pi-Desktop logo (branding/, CC BY-SA 4.0): Settings > About (LOGO=pi-desktop), the login screen and the boot screen. The boot
# theme derives from Ubuntu's spinner (its descriptor is Plymouth's; its spinner frames and three dialog pictures are Ubuntu's own; all GPL-2+) with our fallback logo.
BR="$OV"/branding
if [[ -f $BR/pi-desktop.svg ]]; then
	install -Dm0644 -o root -g root "$BR"/pi-desktop.svg /usr/share/icons/hicolor/scalable/apps/pi-desktop.svg
	install -Dm0644 -o root -g root "$BR"/pi-desktop.svg /usr/share/pixmaps/pi-desktop.svg
	for s in 16 22 24 32 48 64 128 256 512; do
		[[ -f $BR/pi-desktop-$s.png ]] && install -Dm0644 -o root -g root "$BR/pi-desktop-$s.png" "/usr/share/icons/hicolor/${s}x${s}/apps/pi-desktop.png"
	done
	gtk-update-icon-cache -q -f /usr/share/icons/hicolor 2>/dev/null || true
	log "branding: pi-desktop icon ($(ls /usr/share/icons/hicolor/*/apps/pi-desktop.* | wc -l) sizes)"
	[[ -f /usr/share/icons/hicolor/512x512/apps/pi-desktop.png ]] || warn "the dock's Show Apps logo (512 px pi-desktop.png) is missing"
else
	warn "branding: pi-desktop.svg missing — About keeps no logo"
fi
# Login-screen wordmark: Ubuntu's greeter shows /usr/share/pixmaps/ubuntu-logo-text*.{png,svg} under the login box, and
# armbian-bsp-cli points those at Armbian's wordmark. Point them at ours (tartan pi + "Plaid Pi", made by
# branding/make-wordmark.py; -dark = cream text for the dark greeter). ubuntu-logo.svg follows to the square logo.
if [[ -f $BR/plaid-pi-logo-text-dark.png && -f $BR/plaid-pi-logo-text.png ]]; then
	# base-files (Armbian's build of it, from apt.armbian.com) OWNS these five links and re-creates them on every upgrade:
	# on 2026-11-15 a Pro Updates run (base-files 26.11.0-trunk -> 26.11.1) put Armbian's wordmark back on the login
	# screen of a test image. Divert them first, so an upgrade writes the package's link next to ours and ours stays.
	for f in /usr/share/pixmaps/ubuntu-logo-text.png /usr/share/pixmaps/ubuntu-logo-text.svg \
	         /usr/share/pixmaps/ubuntu-logo-text-dark.png /usr/share/pixmaps/ubuntu-logo-text-dark.svg /usr/share/pixmaps/ubuntu-logo.svg; do
		dpkg-divert --quiet --add --rename --divert "$f.armbian" "$f" || warn "branding: could not divert $f (an upgrade of base-files may restore Armbian's wordmark)"
	done
	for v in "" -dark; do
		for e in png svg; do
			install -Dm0644 -o root -g root "$BR/plaid-pi-logo-text$v.$e" "/usr/share/pixmaps/plaid-pi-logo-text$v.$e"
			ln -sfn "plaid-pi-logo-text$v.$e" "/usr/share/pixmaps/ubuntu-logo-text$v.$e"
		done
	done
	ln -sfn pi-desktop.svg /usr/share/pixmaps/ubuntu-logo.svg
	# Armbian's own logo files stay on disk (armbian-bsp owns them) but must never show: overwrite them with ours, and
	# the user icon armbian-firstlogin copies into AccountsService for every new user (the avatar next to the username
	# on the login screen) becomes the Plaid Pi logo.
	for v in "" -dark; do
		install -m0644 -o root -g root "$BR/plaid-pi-logo-text$v.png" "/usr/share/pixmaps/armbian-logo-text$v.png"
		install -m0644 -o root -g root "$BR/plaid-pi-logo-text$v.svg" "/usr/share/pixmaps/armbian-logo-text$v.svg"
	done
	install -m0644 -o root -g root "$BR/pi-desktop.svg" /usr/share/pixmaps/armbian-logo.svg
	install -Dm0644 -o root -g root "$BR/pi-desktop-512.png" /usr/share/armbian/armbian-user-icon.png
	[[ -f /usr/share/pixmaps/armbian/armbian.png ]] && install -m0644 -o root -g root "$BR/pi-desktop-512.png" /usr/share/pixmaps/armbian/armbian.png
	log "branding: Armbian logo files and the first-login user icon replaced with the Plaid Pi logo"
	log "branding: login-screen wordmark -> $(readlink /usr/share/pixmaps/ubuntu-logo-text-dark.png)"
else
	warn "branding: plaid-pi-logo-text*.png missing — the login screen keeps Armbian's wordmark"
fi
if [[ -f $BR/pi-desktop.plymouth && -f $BR/plymouth-bgrt-fallback.png && -d /usr/share/plymouth/themes/spinner ]]; then
	install -d /usr/share/plymouth/themes/pi-desktop
	cp -a /usr/share/plymouth/themes/spinner/*.png /usr/share/plymouth/themes/pi-desktop/ 2>/dev/null   # Ubuntu's spinner frames and the dialog pictures of its plymouth package (GPL-2+)
	rm -f /usr/share/plymouth/themes/pi-desktop/watermark.png            # Ubuntu's small corner logo: gone, and ours shows once, centred
	install -m0644 -o root -g root "$BR"/plymouth-bgrt-fallback.png /usr/share/plymouth/themes/pi-desktop/bgrt-fallback.png
	install -m0644 -o root -g root "$BR"/pi-desktop.plymouth /usr/share/plymouth/themes/pi-desktop/pi-desktop.plymouth
	update-alternatives --install /usr/share/plymouth/themes/default.plymouth default.plymouth /usr/share/plymouth/themes/pi-desktop/pi-desktop.plymouth 200 >/dev/null 2>&1
	update-alternatives --set default.plymouth /usr/share/plymouth/themes/pi-desktop/pi-desktop.plymouth >/dev/null 2>&1
	# Armbian's image step does NOT rebuild the initrd here: it reuses a cached one unless the hash of a few paths changes
	# (/etc/initramfs-tools among them; lib/functions/image/initrd.sh). The 4.0 bake of 2026-10-03 shipped Ubuntu's bgrt
	# splash from that cache although the alternative pointed at ours. A marker that carries the theme's content hash lives
	# in a hashed path, so any change to the theme invalidates the cache and the plymouth hook packs the new theme.
	install -d /etc/initramfs-tools/conf.d
	printf '# Pi-Desktop boot theme: pi-desktop, content %s (cache key for the initrd; do not remove)\n' \
		"$(cat /usr/share/plymouth/themes/pi-desktop/pi-desktop.plymouth /usr/share/plymouth/themes/pi-desktop/bgrt-fallback.png | sha256sum | cut -c1-16)" \
		> /etc/initramfs-tools/conf.d/zz-pidesktop-theme
	update-initramfs -u -k all >/dev/null 2>&1 || true
	log "plymouth: pi-desktop theme = $(basename "$(readlink -f /etc/alternatives/default.plymouth)") (initrd cache key $(cut -d' ' -f7 /etc/initramfs-tools/conf.d/zz-pidesktop-theme))"
else
	warn "plymouth: pi-desktop theme assets missing — Ubuntu spinner stays"
fi
# licence summary inside the image (our code GPL-3.0-or-later, our art CC BY-SA 4.0, where the sources are)
install -Dm0644 -o root -g root "$OV"/usr/share/doc/pi-desktop/copyright /usr/share/doc/pi-desktop/copyright
case "$BOARD" in   # the copyright summary names the board the image is for
	orangepi5)      sed -i 's/an image for the Orange Pi 5B built/an image for the Orange Pi 5 built/' /usr/share/doc/pi-desktop/copyright;;
	orangepi5-plus) sed -i 's/an image for the Orange Pi 5B built/an image for the Orange Pi 5 Plus built/' /usr/share/doc/pi-desktop/copyright;;
esac
if [[ $PDDE == kde ]]; then   # the notice must list what a KDE image contains (no Dhruva, Plaid icons, gcc patch, screensaver)
	python3 "$OV"/kde/copyright-kde.py /usr/share/doc/pi-desktop/copyright && log "copyright: KDE edition notice" || warn "copyright: KDE edit FAILED — the notice still describes the GNOME edition"
fi
if [[ $PDDE == kde ]]; then DEL="KDE Plasma $(dpkg-query -W -f='${Version}' plasma-workspace 2>/dev/null | sed -E 's/^[0-9]+://; s/-.*//')"; else DEL="GNOME 50"; fi
cat > /etc/update-motd.d/05-pi-desktop <<-M
	#!/bin/sh
	printf '\\n  ${PDNAME} ${PDV}  ·  built from Ubuntu 26.04 packages  ·  ${DEL}  ·  kernel %s\\n\\n' "\$(uname -r)"
M
chmod +x /etc/update-motd.d/05-pi-desktop

# ---------------------------------------------------------------- CVE mitigations: modprobe blocks (esp4/6, ipcomp/6, rds, rds_tcp; 5.5: nfnetlink_queue, openvswitch) — modules unused on a desktop
install -d /etc/modprobe.d && install -m0644 -o root -g root "$OV"/etc/modprobe.d/*.conf -t /etc/modprobe.d/ 2>/dev/null && log "modprobe.d: $(ls "$OV"/etc/modprobe.d/)" || warn "modprobe.d: CVE mitigation files NOT installed"

# ---------------------------------------------------------------- boot args: CMA 512M (framework bootenv ships cma=256M; belt and braces with userpatches/bootenv)
# + FRL FLT_update polling off (kernel patch 0008): the older BSP never polled after FRL training and ran 4K@120 24/7 on
# the reference monitor; rkr7.2's 100 ms SCDC polling wedged the sink's DDC → black screens in 14 min–3 h. poll off:
# 2 h+ clean at 4K@120 incl. incident #3's load (2026-09-24). Only acts in FRL mode (>4K@60); TMDS modes never poll.
# + 4K@120 offered (test5 soak, 2026-09-25): kernel patch 0009 hides FRL modes unless rockchipdrm.allow_frl=1. With 0010
# (no FFE writes while the PHY is suspended: blank/wake hang) and 0011 (retrain after an HPD blip: black after a monitor
# power-cycle) every 120 Hz test passed on test4. Drop the arg from armbianEnv.txt to hide 120 Hz again, no rebuild.
for f in /boot/armbianEnv.txt /usr/share/armbian/armbianEnv.txt; do
	[[ -f $f ]] || continue
	sed -i 's/cma=256M/cma=512M/' "$f"
	grep -q '^extraargs=' "$f" || echo 'extraargs=' >> "$f"
	grep -q 'dw_hdmi_qp.frl_update_poll_ms=' "$f" || sed -i '/^extraargs=/ s/$/ dw_hdmi_qp.frl_update_poll_ms=0/' "$f"
	# Orange Pi 5 Plus too since 6.5: 4K@120 proven on a 5 Plus on 2026-11-12/13 (kernel 0020 gives its vp0 the v0pll dclk;
	# HDMI0 FRL training succeeded every time, 4K120 playback measured). KWin still starts at the EDID's preferred mode
	# (60 Hz on our monitors); this only offers 100/120 Hz. userpatches/bootenv/rk35xx.txt no longer carries the argument
	# (it went to every RK3588 board); this adds it per board image.
	grep -q 'rockchipdrm.allow_frl=' "$f" || sed -i '/^extraargs=/ s/$/ rockchipdrm.allow_frl=1/' "$f"
	log "$f: $(grep ^extraargs "$f")"
done

# ---------------------------------------------------------------- hold our Armbian kernel/DT/boot/BSP/firmware packages
# The image enables apt.armbian.com. Our builds are 26.11.0-trunk and win over the repo today (newest there: 26.8.3), but
# Armbian's next release 26.11.1 sorts higher: Software Updater would swap in their stock rkr7.2 kernel + DTB and silently
# drop all our kernel patches (120 Hz fixes, WPA3 0006, AFBC, v0pll DT). Our kernel is updated by our own bakes instead.
for p in linux-image-vendor-rk35xx linux-dtb-vendor-rk35xx linux-headers-vendor-rk35xx "linux-u-boot-${BOARD}-vendor" \
	"armbian-bsp-cli-${BOARD}-vendor" armbian-firmware; do   # BOARD = orangepi5b or orangepi5
	dpkg -s "$p" >/dev/null 2>&1 && apt-mark hold "$p" >/dev/null 2>&1
done
log "held Armbian packages: $(apt-mark showhold | grep -cE '^(linux-(image|dtb|headers|u-boot)|armbian-(bsp-cli|firmware))')/6"

# ---------------------------------------------------------------- analog audio: ES8388 3.5 mm jack was silent (OUT1 driver switch defaults off)
install -Dm0644 "$OV"/etc/systemd/system/pidesktop-es8388-out1.service /etc/systemd/system/pidesktop-es8388-out1.service
systemctl enable pidesktop-es8388-out1.service >/dev/null 2>&1 && log "analog audio: pidesktop-es8388-out1.service enabled (OUT1 Switch on at boot)" || warn "es8388 OUT1 service enable failed"
# jack and HDMI/DP are separate cards: follow the jack like a laptop (plug -> jack, unplug -> previous output)
install -Dm0755 "$OV"/usr/local/bin/pidesktop-headphone-follow /usr/local/bin/pidesktop-headphone-follow
install -Dm0644 "$OV"/etc/systemd/user/pidesktop-headphone-follow.service /etc/systemd/user/pidesktop-headphone-follow.service
systemctl --global enable pidesktop-headphone-follow.service >/dev/null 2>&1 && log "analog audio: headphone-follow user service enabled" || warn "headphone-follow enable failed"
# two HDMI outputs (Orange Pi 5 Plus): follow the connected port. The unit's ConditionPathExists keeps it idle elsewhere.
install -Dm0755 "$OV"/usr/local/bin/pidesktop-hdmi-follow /usr/local/bin/pidesktop-hdmi-follow
install -Dm0644 "$OV"/etc/systemd/user/pidesktop-hdmi-follow.service /etc/systemd/user/pidesktop-hdmi-follow.service
systemctl --global enable pidesktop-hdmi-follow.service >/dev/null 2>&1 && log "HDMI audio: hdmi-follow user service enabled (runs only with a second HDMI card)" || warn "hdmi-follow enable failed"

# ---------------------------------------------------------------- Bluetooth: the two 2.0.x AP6275P fixes (CNX 2026-07-27) — NEVER drop these again
# Fix 2 (ubuntu-rockchip#2 / f432b71): Cypress BT/WiFi coex timing. This kernel is bcmdhd (CONFIG_BCMDHD=y) and downloads
# /lib/firmware/ap6275p/nvram_ap6275p.txt -> nvram_AP6275P.txt. NOT brcm/brcmfmac43752-pcie.txt (brcmfmac never loads here).
apt-get install -y -qq --no-install-recommends libnotify-bin >/dev/null 2>&1 || warn "libnotify-bin not installed — no Bluetooth toasts"   # bt-sentinel
NVRAM=/lib/firmware/ap6275p/nvram_AP6275P.txt
if [[ -f $NVRAM ]]; then
	dpkg-divert --quiet --add --rename --divert "$NVRAM.armbian" "$NVRAM" && cp -a "$NVRAM.armbian" "$NVRAM"   # survive armbian-firmware upgrades
	grep -q '^btc_params8=' "$NVRAM" || printf '%s\n' '#BT Coex timing params (Pi Studio BT-3 mitigation, ubuntu-rockchip#2)' 'btc_params8=0x4e20' 'btc_params1=0x7530' 'btc_params50=0x972c' >> "$NVRAM"
	log "nvram: $(grep -c '^btc_params' "$NVRAM") btc_params lines in $NVRAM"
	# The driver asks for the lowercase name. armbian-firmware built 2026-11-14 (SAbf5f) ships it as a 17-byte text FILE holding the
	# link target ("nvram_AP6275P.txt") instead of the symlink every earlier build had, so bcmdhd would read that text as its nvram.
	# Divert the packaged file and put the link back (a later armbian-firmware cannot undo it).
	NVLC=/lib/firmware/ap6275p/nvram_ap6275p.txt
	if [[ "$(readlink "$NVLC")" != nvram_AP6275P.txt ]]; then
		nvdiv=0
		if [[ -e $NVLC || -L $NVLC ]]; then
			dpkg-divert --quiet --add --rename --divert "$NVLC.armbian" "$NVLC" || { nvdiv=1; warn "nvram: could not divert $NVLC (a later armbian-firmware could put the plain file back)"; }
		fi
		if ln -sfn nvram_AP6275P.txt "$NVLC" && [[ $nvdiv == 0 ]]; then
			log "nvram: $NVLC restored as the link to nvram_AP6275P.txt (armbian-firmware shipped it as a plain file)"
		else
			warn "nvram: $NVLC link restored without a diversion, or not restored"
		fi
	fi
else
	warn "$NVRAM missing — AP6275P firmware layout changed; coex params NOT applied"
fi
# Fix 1 (ubuntu-rockchip#1 / 814a50f): boot race — unblock BT by type (never WiFi), power-cycle, attach, verify address, retry;
# plus the self-healing sentinel (bt-revive v4 restarts bluetooth-hciattach.service instead of driving patchram).
HA=/usr/local/sbin/bluetooth-hciattach.sh
if [[ -f $HA ]]; then
	dpkg-divert --quiet --add --rename --divert "$HA.armbian" "$HA"   # BSP package owns the original
	install -m0755 "$OV"/bt/bluetooth-hciattach.sh "$HA"
	install -m0755 "$OV"/bt/bt-revive "$OV"/bt/bt-sentinel /usr/local/sbin/
	install -m0644 "$OV"/bt/bt-sentinel.service /etc/systemd/system/bt-sentinel.service
	install -Dm0644 "$OV"/etc/systemd/system/bluetooth.service.d/10-pidesktop-wait-hci0.conf /etc/systemd/system/bluetooth.service.d/10-pidesktop-wait-hci0.conf
	install -Dm0644 "$OV"/etc/udev/rules.d/99-pidesktop-bt-unblock.rules /etc/udev/rules.d/99-pidesktop-bt-unblock.rules
	systemctl enable bt-sentinel.service >/dev/null 2>&1
	sed -i 's/^#\?AutoEnable=.*/AutoEnable=true/' /etc/bluetooth/main.conf 2>/dev/null || true
	log "bluetooth: hardened hciattach + bt-sentinel installed"
else
	warn "$HA missing — Armbian bluetooth-hciattach extension not active for this board; BT boot-race fix NOT applied"
fi

# ---------------------------------------------------------------- test1 fixes that were archived but never baked (audit 2026-09-24)
# (1) codec service + 2D engine are root-only on an Armbian rootfs -> hardware video impossible for the desktop user
rm -f /etc/udev/rules.d/99-pidesktop-rockchip-codec.rules
install -Dm0644 "$OV"/etc/udev/rules.d/70-pidesktop-rockchip-codec.rules /etc/udev/rules.d/70-pidesktop-rockchip-codec.rules
# (2) bluez mpris-proxy relays browser media-session state to AVRCP; the WiiM mutes ~10 s on each STOPPED (every YouTube ad)
systemctl --global disable mpris-proxy.service >/dev/null 2>&1 || true
install -Dm0644 "$OV"/etc/systemd/user-preset/90-pidesktop-no-mpris-proxy.preset /etc/systemd/user-preset/90-pidesktop-no-mpris-proxy.preset
# (3) *.local names: libnss-mdns is installed but not in nsswitch; gvfs-fuse + cifs-utils for NAS shares from Files
sed -i 's/^hosts:.*/hosts:          files mymachines mdns4_minimal [NOTFOUND=return] dns myhostname/' /etc/nsswitch.conf
apt-get install -y -qq --no-install-recommends libnss-mdns gvfs-fuse cifs-utils >/dev/null 2>&1 || warn "mdns/gvfs-fuse/cifs install failed"
# (4) no root password logins over SSH
install -Dm0644 "$OV"/etc/ssh/sshd_config.d/10-pidesktop.conf /etc/ssh/sshd_config.d/10-pidesktop.conf
# (5) Firefox's neutral policy file (no Armbian homepage/bookmarks, telemetry off) now travels with the Firefox installer
#     (pidesktop-install-app firefox diverts any distro policy and installs ours).
# (5b) Chromium and Chrome: Armbian's desktop branding (armbian-configng desktops/branding/browsers) drops policy files
#     that set armbian.com as homepage and startup page and add a read-only "Armbian" managed-bookmarks folder, which
#     also makes the browser say "Managed by your organization". Move them OUT of the policy directories: Chromium's
#     loader (components/policy/core/common/config_dir_policy_loader.cc) reads every regular file in managed/ and
#     recommended/, whatever its name, so the first 5.0 bake's rename to .distrib changed nothing (found 2026-10-18 on
#     the first fresh-image Chrome start). pidesktop-install-chrome does the same for images built before this.
#     Armbian's master_preferences files are neutral (skip first-run UI, no imports) and stay.
install -d /usr/share/pi-desktop/parked-policies/chromium /usr/share/pi-desktop/parked-policies/chrome
for b in managed recommended; do
	for f in /etc/chromium/policies/$b/armbian.json /etc/chromium/policies/$b/armbian.json.distrib; do
		[[ -f $f ]] && mv -f "$f" "/usr/share/pi-desktop/parked-policies/chromium/$b-armbian.json"
	done
	for f in /etc/opt/chrome/policies/$b/armbian.json /etc/opt/chrome/policies/$b/armbian.json.distrib; do
		[[ -f $f ]] && mv -f "$f" "/usr/share/pi-desktop/parked-policies/chrome/$b-armbian.json"
	done
done
_left=$(find /etc/chromium/policies /etc/opt/chrome/policies -type f 2>/dev/null | wc -l)
[[ $_left -eq 0 ]] && log "browsers: Armbian Chromium/Chrome policies moved to /usr/share/pi-desktop/parked-policies (policy dirs empty)" || warn "browsers: $_left file(s) still in the Chromium/Chrome policy dirs"
# GStreamer second pass (see install_gst_overlay): every GStreamer package installed since the first pass moves to 1.28.9 too
install_gst_overlay
_mixed=$(dpkg-query -W -f='${Package} ${Version}\n' 'gstreamer1.0-*' 'libgst*' 'gir1.2-gst*' 2>/dev/null | awk '$2 ~ /^1\.28\.2/ {print $1}' | tr '\n' ' ')
[[ -z $_mixed ]] && log "GStreamer: one version throughout ($(dpkg-query -W -f='${Version}' libgstreamer1.0-0))" || warn "GStreamer: still at 1.28.2 next to 1.28.9: $_mixed"
# Ubuntu's pipewire-libcamera is an empty transitional package (Depends: libspa-0.2-libcamera). Our ~pd66 libspa-0.2-libcamera
# Provides it and owns the plugin, so the stray only shows up as "1.6.2 beside 1.6.12" in the first-boot check: purge it when
# it holds no files of its own and nothing else would go with it (checked 2026-11-14 on the 5 Plus: only itself).
if dpkg -s pipewire-libcamera >/dev/null 2>&1 && ! dpkg -s pipewire-libcamera 2>/dev/null | grep -q "^Version: .*~pd"; then
	_own=$(dpkg -L pipewire-libcamera 2>/dev/null | grep -v -E '^/\.?$|^/usr$|^/usr/share$|^/usr/share/doc(/|$)' | wc -l)
	_rm=$(apt-get -s purge pipewire-libcamera 2>/dev/null | grep -c -E '^(Remv|Purg) ')
	if [[ $_own -eq 0 && $_rm -eq 1 ]]; then apt-get purge -y -qq pipewire-libcamera >/dev/null && log "PipeWire: Ubuntu's empty pipewire-libcamera purged (libspa-0.2-libcamera ~pd66 provides it)"
	else warn "PipeWire: pipewire-libcamera kept ($_own own files, purge would remove $_rm packages)"; fi
fi
# (6) Plaid terminal greeting: fastfetch with the tartan pi logo on interactive shells
apt-get install -y -qq --no-install-recommends fastfetch >/dev/null 2>&1 || true
# the logo's wordmark names the edition: PLAID PI PLUS on the 5 Plus (plaid-plus.ans), PLAID PI on the others
LOGO=plaid.ans; [[ ${BOARD:-} == orangepi5-plus ]] && LOGO=plaid-plus.ans
install -Dm0644 "$OV/fastfetch/$LOGO" /usr/share/pi-desktop/fastfetch/plaid.ans
install -Dm0644 "$OV"/fastfetch/config.jsonc /etc/fastfetch/config.jsonc
# the greeting's footer names the board: "ORANGE PI 5B" in the overlay, the Orange Pi 5 build says "ORANGE PI 5", the
# 5 Plus build "ORANGE PI 5 PLUS"
case "$BOARD" in
	orangepi5)      sed -i 's#// ORANGE PI 5B - #// ORANGE PI 5 - #' /etc/fastfetch/config.jsonc;;
	orangepi5-plus) sed -i -e 's#// ORANGE PI 5B - #// ORANGE PI 5 PLUS - #' -e "s#// PLAID PI ${PDV} //#// PLAID PI PLUS ${PDV} //#" -e "s#echo 'Plaid Pi ${PDV}'#echo '${PDNAME} ${PDV}'#" /etc/fastfetch/config.jsonc;;
esac
grep -q PI_DESKTOP_FETCHED /etc/bash.bashrc || cat "$OV"/fastfetch/bash.bashrc.snippet >> /etc/bash.bashrc
log "test1 fixes: codec udev, mpris-proxy off, mdns+gvfs-fuse+cifs, root ssh key-only, plaid fastfetch"

# ---------------------------------------------------------------- Pure Audio: the desktop steps aside, music plays bit-perfect to a USB DAC from RAM (2026-11)
# The player service and its polkit rule name the account, which only exists after Armbian's first login: the bake stages the
# sources (overlay pure-audio/, copied from the app's repository at one commit by the maintainer's sync script) and a first-login
# step runs their installer for the new user, right after the computer-name step. Nothing starts at boot: the "Pure Audio" menu
# entry switches, and refuses while there is no music folder yet. The guide (PDF) is in /usr/share/doc/pure-audio and in each new
# account's Documents folder (the maintainer, 2026-11-28: "have that installed in home/documents").
PAS=/usr/local/lib/pure-audio/src
if [[ -f $OV/pure-audio/wiim-hires && -f $OV/pure-audio/pure-audio/install.sh && -f $OV/pure-audio/Pure-Audio-Guide.pdf ]]; then
	install -d -m0755 "$PAS" "$PAS/pure-audio"
	install -m0755 "$OV"/pure-audio/wiim-hires "$PAS/wiim-hires"
	install -m0644 "$OV"/pure-audio/LICENSE "$PAS/LICENSE"
	[[ -f $OV/pure-audio/SOURCE-COMMIT ]] && install -m0644 "$OV"/pure-audio/SOURCE-COMMIT "$PAS/SOURCE-COMMIT"
	for f in "$OV"/pure-audio/pure-audio/*; do
		case ${f##*/} in install.sh|pure-audio|tune) install -m0755 "$f" "$PAS/pure-audio/" ;; *) install -m0644 "$f" "$PAS/pure-audio/" ;; esac
	done
	install -Dm0644 "$OV"/pure-audio/Pure-Audio-Guide.pdf /usr/share/doc/pure-audio/Pure-Audio-Guide.pdf
	install -d -m0755 /etc/skel/Documents /mnt/nfs
	ln -sfn /usr/share/doc/pure-audio/Pure-Audio-Guide.pdf "/etc/skel/Documents/Pure Audio Guide.pdf"
	_fl=/usr/lib/armbian/armbian-firstlogin
	if [[ -f $_fl ]] && ! grep -q pure-audio/src/pure-audio/install.sh "$_fl"; then
		sed -i '/^\t# ask user to select automated locales or not$/i\
\t# Plaid Pi: Pure Audio for the new account (its player runs as this user); nothing starts at boot\
\tif [ -n "${RealUserName:-}" ]; then bash /usr/local/lib/pure-audio/src/pure-audio/install.sh "${RealUserName}" >/dev/null 2>\&1 || logger -t pure-audio "first login: installing Pure Audio for ${RealUserName} failed"; fi\
' "$_fl"
	fi
	if grep -q pure-audio/src/pure-audio/install.sh "$_fl" 2>/dev/null && bash -n "$_fl"; then
		log "Pure Audio: sources in $PAS (player $(sha256sum "$PAS/wiim-hires" | cut -c1-12)), installed for the new user at first login; guide in ~/Documents"
	else
		warn "Pure Audio: first-login install step NOT inserted (armbian-firstlogin changed?)"
	fi
else
	warn "Pure Audio: overlay pure-audio/ incomplete (player, installer or guide missing) — copy Pure Audio into overlay/pidesktop/pure-audio/ before the bake"
fi

# ---------------------------------------------------------------- persistent journal (hang/crash evidence survives the reboot; 200 MB cap)
install -Dm0644 "$OV"/etc/systemd/journald.conf.d/10-pidesktop-persistent.conf /etc/systemd/journald.conf.d/10-pidesktop-persistent.conf
install -d -m2755 -g systemd-journal /var/log/journal 2>/dev/null || install -d /var/log/journal
log "journald: persistent (200 MB)"

# ---------------------------------------------------------------- RK3588 only: firmware no driver here can load, the kernel's second device-tree copy
# Measured 2026-11-19 on the 5 Plus (kernel 6.1.191 vendor): armbian-firmware is 545 MB, and no module or built-in driver of
# this kernel declares anything in the parts below. Qualcomm phone/laptop SoC firmware (qcom/: Adreno GPU, SoC DSPs, video;
# adsp*: a Qualcomm DSP image; 372 MB); Wi-Fi 7 cards this 6.1 kernel has no driver for (ath12k/, mediatek/mt7925/: if a
# kernel with ath12k or mt7925 ever ships, drop those two patterns); other SoCs' video and DSP firmware (mediatek/mt81xx,
# Amlogic meson/ + video/, i.MX imx/ + vpu/ + v4l-coda*, Chips&Media cnm/, Samsung s5p-mfc*, Tegra nvidia/); TI WiLink
# ti-connectivity/ (no wlcore), Novatek tablet panels novatek/ and Seekwave seekwave/ (no drivers). Kept: every Wi-Fi,
# Bluetooth and network family this kernel drives (rkwifi/ and ap62xx/ for bcmdhd, updates/ with ath11k and regulatory.db,
# uwe562x/ for sprdwl, ...) and LICENSES/. linux-image also ships a second copy of every device tree in
# /usr/lib/linux-image-<version>/ for u-boot-menu/flash-kernel, which Plaid Pi does not use (boot.scr loads /boot/dtb/).
# About 536 MB on disk and about 140 MB of the download. dpkg's path-exclude keeps them out when the firmware or the kernel is
# updated later; armbian-firmware lists its files under /lib/firmware, so both spellings are excluded.
NOTRK="qcom/* adsp* ath12k/* mediatek/mt7925/* mediatek/mt81* meson/* video/* imx/* vpu/* v4l-coda* cnm/* s5p-mfc* nvidia/* ti-connectivity/* novatek/* seekwave/*"
FWB=$(du -sb /usr/lib/firmware | cut -f1); DTC=$(du -scb /usr/lib/linux-image-*/ 2>/dev/null | tail -1 | cut -f1)
{
	echo "# Plaid Pi (RK3588 only): firmware no driver in this kernel can load, and the kernel's second device-tree copy."
	echo "# Written by the Plaid Pi recipe's customize-image.sh. Delete this file to get them back with the next package update."
	for p in $NOTRK; do echo "path-exclude=/lib/firmware/$p"; echo "path-exclude=/usr/lib/firmware/$p"; done
	echo "path-exclude=/usr/lib/linux-image-*/*"
} > /etc/dpkg/dpkg.cfg.d/90-pidesktop-rk3588-only
chmod 644 /etc/dpkg/dpkg.cfg.d/90-pidesktop-rk3588-only   # the chroot umask left it group-writable (664); dpkg.cfg.d files are 644
for p in $NOTRK; do
	t=${p%/\*}; case $t in ''|/*|.*) warn "RK3588 only: skipping odd pattern '$p'"; continue ;; esac
	rm -rf /usr/lib/firmware/$t   # unquoted on purpose: adsp*, mt81*, v4l-coda*, s5p-mfc* are globs
done
find /usr/lib -mindepth 1 -maxdepth 1 -type d -name 'linux-image-*' -exec find {} -mindepth 1 -delete \;
for k in rkwifi brcm arm/mali rtl_nic mediatek ath11k intel updates LICENSES; do
	[ -e "/usr/lib/firmware/$k" ] || { warn "CRITICAL: RK3588 only: /usr/lib/firmware/$k is gone — refusing to finish this image"; exit 1; }
done
log "RK3588 only: firmware $((FWB / 1048576)) -> $(( $(du -sb /usr/lib/firmware | cut -f1) / 1048576 )) MiB, second device-tree copy ($((DTC / 1048576)) MiB) removed; dpkg path-exclude: /etc/dpkg/dpkg.cfg.d/90-pidesktop-rk3588-only"

# ---------------------------------------------------------------- no agentic desktop in the image (see the apt pin 01-pidesktop-no-agentic-desktop)
_agi=$(dpkg-query -W -f='${db:Status-Abbrev} ${Package}\n' claude-code codex grok-cli 'armbian-hyprland-shell*' 'omarchy-*' 2>/dev/null | awk '$1 ~ /^.i/ {print $2}' | tr '\n' ' ')
if [[ -n $_agi ]]; then
	warn "agentic desktop / agent CLIs were installed by the build: $_agi- purging them"
	apt-get purge -y -qq $_agi >/dev/null 2>&1 || true
	_agi=$(dpkg-query -W -f='${db:Status-Abbrev} ${Package}\n' claude-code codex grok-cli 'armbian-hyprland-shell*' 'omarchy-*' 2>/dev/null | awk '$1 ~ /^.i/ {print $2}' | tr '\n' ' ')
fi
[[ -z $_agi ]] && log "no agentic desktop: none of claude-code, codex, grok-cli, armbian-hyprland-shell, omarchy-* installed" \
	|| warn "CRITICAL: still installed after the purge: $_agi"

# ---------------------------------------------------------------- final guard: a desktop image must still contain its desktop
# (The first version of this guard sat after the script's exit 0 and never ran; bake #4 of 2026-10-03 shipped without
# GNOME's Help content because of a purge this guard would not have caught either. Belt and braces: it runs here.)
MISSING=""
if [[ $PDDE == kde ]]; then CORE="plasma-workspace plasma-desktop kwin-wayland sddm systemsettings dolphin konsole okular plasma-pa zenity pipewire wireplumber kio-fuse"   # kio-fuse: pidesktop-local-path (mpv smb:// drops) — came in by Recommends until 2026-11-01
else CORE="gnome-shell gdm3 libmutter-18-0 mutter-common gnome-session-bin gnome-control-center nautilus chromium pipewire wireplumber fonts-adwaita gnome-user-docs yelp"; fi
for p in $CORE; do
	dpkg -s "$p" >/dev/null 2>&1 || MISSING="$MISSING $p"
done
if [[ -n $MISSING ]]; then
	warn "CRITICAL: core desktop packages missing:$MISSING — refusing to finish this image"
	exit 1
fi
log "final guard: core desktop packages present"

# ---------------------------------------------------------------- nothing of the build computer in the image
# Found by the 7.0 review (2026-11-28): the root file system is made in a chroot on the build computer, so the SSH host keys'
# comment lines and the ssl-cert package's self-signed "snakeoil" certificate carried that computer's host name, and
# /etc/timezone its time zone (the framework copies the host's). armbian-firstrun makes new host keys on the first boot;
# nothing made a new certificate, so every board had the same one, private key included.
rm -f /etc/ssh/ssh_host_*_key /etc/ssh/ssh_host_*_key.pub
if [[ -e /etc/ssl/certs/ssl-cert-snakeoil.pem || -e /etc/ssl/private/ssl-cert-snakeoil.key ]]; then
	find /etc/ssl/certs -maxdepth 1 -lname '*ssl-cert-snakeoil.pem' -delete 2>/dev/null   # its hash link
	rm -f /etc/ssl/certs/ssl-cert-snakeoil.pem /etc/ssl/private/ssl-cert-snakeoil.key
fi
# Each board makes its own on the first boot: Ubuntu's ssl-cert.service (enabled by the ssl-cert package) runs when the
# private key is missing (seen on bake #15: CN = the board's name, made at first boot). A unit of our own raced it for the
# debconf lock and failed, so there is none.
systemctl is-enabled ssl-cert.service >/dev/null 2>&1 || warn "ssl-cert.service is not enabled: boards would have no snakeoil certificate"
echo Etc/UTC > /etc/timezone            # matches /etc/localtime; the first login sets the owner's zone
chown root:root /boot/armbianEnv.txt /boot/boot.cmd 2>/dev/null   # they were owned by the build user's number (1000 = the first account)
for _f in /usr/lib/linux-u-boot-*/u-boot-metadata*.sh; do          # a record of the build's variables, with the build drive's paths
	[[ -f $_f ]] && sed -i -E 's#(/[A-Za-z0-9._-]+)+/cache/sources/#/build/cache/sources/#g; s#(/[A-Za-z0-9._-]+)+/userpatches/#/build/userpatches/#g' "$_f"
done
_bh=$(ls /etc/ssh/ssh_host_*_key* /etc/ssl/certs/ssl-cert-snakeoil.pem 2>/dev/null | wc -l)
[[ $_bh -eq 0 && $(cat /etc/timezone) == Etc/UTC ]] && log "no host keys, no shared certificate, time zone file UTC (the image check scans for the build computer's name)" || warn "CRITICAL: build-computer traces left: $_bh key/certificate files"

# ---------------------------------------------------------------- manifest
[[ "$GPU" == panthor ]] && sed -i '/Arm Mali user-space driver (libmali)/d' /usr/share/doc/pi-desktop/copyright 2>/dev/null   # no libmali on a Panthor image

{
	echo "${PDNAME} ${PDV} — built $(date -u +%F' '%T) UTC — BOARD=$BOARD DESKTOP=$PDDE RELEASE=$RELEASE FAMILY=$LINUXFAMILY GPU=$GPU"
	echo; echo "## key packages"
	dpkg-query -W -f='${Package} ${Version}\n' 'linux-image-*' 'linux-dtb-*' 'linux-u-boot-*' gnome-shell mutter gdm3 plasma-workspace kwin-wayland sddm mesa-vulkan-drivers libegl-mesa0 'libmali-*' \
		pipewire wireplumber librockchip-mpp1 librockchip-mpp-dev librockchip-vpu1 librga2 rockchip-vaapi libva2 mpv libmpv2 libplacebo387 libdvdread8t64 libgstreamer1.0-0 gstreamer1.0-plugins-good pro-updates ffmpeg chromium firefox linux-firmware bluez alsa-ucm-conf 2>/dev/null | sort
	echo; echo "## outside apt (/usr/local/bin, recorded by Pro Updates)"; echo "yt-dlp $(cat /var/lib/pro-updates/tools/yt-dlp.json)"
	echo; echo "## held"; apt-mark showhold
	echo; echo "## pulseaudio present?"; dpkg -l 'pulseaudio*' 2>/dev/null | grep '^ii' || echo none
} > /etc/pi-desktop-manifest.txt
log "manifest: /etc/pi-desktop-manifest.txt"; cat /etc/pi-desktop-manifest.txt
apt-get clean
# Armbian's post-customize hooks (armbian-config install) pre-flight-check that /var/lib/apt/lists is empty;
# our apt-get update above filled it. Empty it (first boot's apt update regenerates it).
find /var/lib/apt/lists -type f ! -name lock -delete 2>/dev/null
find /var/cache/apt -type f -delete 2>/dev/null   # framework pre-flights tolerate at most 1 file here too
# initrd cache key (found 2026-12-24): the framework reuses a cached initrd when the kernel modules, bash and the
# initramfs settings match an earlier bake (lib/functions/image/initrd.sh), but the initrd also carries /etc/os-release,
# udev rules and files from installed packages: 8.5 shipped 8.0's os-release in its initrd, 9.0 shipped 8.5's (the
# board's boot splash does not show the name). A hash of those, in a file the framework hashes, makes a change of any
# of them build a new initrd.
printf '# %s, inputs %s (cache key for the initrd; do not remove)\n' "$(grep -m1 '^PRETTY_NAME=' /etc/os-release)" \
	"$(cat /etc/os-release /etc/udev/rules.d/* /var/lib/dpkg/status 2>/dev/null | sha256sum | cut -c1-16)" \
	> /etc/initramfs-tools/conf.d/zz-pidesktop-release
# Login screen (found 2026-12-25): Ubuntu's gdm3 update at build time (50.1 -> 50.3) ran gdm3's postinst, which links
# display-manager.service; the first 5B 9.0 test image then started GDM at the first boot, before armbian-firstlogin had
# made an account (its setup was only reachable on a text console). armbian-firstlogin makes the link itself once the
# account exists (gdm3 and sddm alike), so the image ships without it.
rm -f /etc/systemd/system/display-manager.service
# Machine ID (found 2026-12-21): the framework empties /etc/machine-id and removes /var/lib/dbus/machine-id before this
# script, but a package set up here makes the D-Bus file again. Left in place, systemd copies it into the empty
# /etc/machine-id at first boot and every board flashed from this image has the same ID. Each board makes its own now.
rm -f /var/lib/dbus/machine-id
: > /etc/machine-id
exit 0

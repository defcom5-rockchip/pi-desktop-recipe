#!/bin/bash
# install.sh [USER] : install Pure Audio on this board (run as root). Nothing starts at boot.
#   bash install.sh plaid        install / update for user "plaid"
#   bash install.sh --remove     remove everything (keeps /etc/default/pure-audio)
set -eu
D=$(cd "$(dirname "$0")" && pwd)
if [ "${1:-}" = --remove ]; then
  systemctl -q is-active pure-audio.target && { echo "leave Pure Audio first (pure-audio off)"; exit 1; }
  rm -f /etc/systemd/system/pure-audio.target /etc/systemd/system/pure-audio{,-tune,-enter,-exit,-fan,-reboot,-poweroff}.service \
        /etc/polkit-1/rules.d/50-pure-audio.rules /usr/local/bin/pure-audio /usr/local/bin/pure-audio-player \
        /usr/local/share/applications/pure-audio.desktop
  # /usr/local/lib/pure-audio/src (an image's staged copy, with this installer and the licence) stays: it reinstalls
  rm -f /usr/local/lib/pure-audio/tune; rmdir /usr/local/lib/pure-audio 2>/dev/null || true
  rm -rf /usr/local/share/doc/pure-audio /var/lib/pure-audio
  systemctl daemon-reload; echo "Pure Audio removed (settings kept in /etc/default/pure-audio)"; exit 0
fi
U=${1:-${SUDO_USER:-}}
[ -n "$U" ] && id "$U" >/dev/null 2>&1 || { echo "usage: install.sh USER"; exit 2; }
install -Dm755 "$D/../wiim-hires" /usr/local/bin/pure-audio-player
install -Dm755 "$D/tune" /usr/local/lib/pure-audio/tune
install -Dm755 "$D/pure-audio" /usr/local/bin/pure-audio
install -Dm644 "$D/pure-audio.target" /etc/systemd/system/pure-audio.target
for u in pure-audio-tune pure-audio-enter pure-audio-exit pure-audio-fan pure-audio-reboot pure-audio-poweroff; do install -Dm644 "$D/$u.service" /etc/systemd/system/$u.service; done
sed -e "s/@USER@/$U/g" -e "s/@UID@/$(id -u "$U")/g" -e "s/@GID@/$(id -g "$U")/g" \
    "$D/pure-audio.service.in" > /etc/systemd/system/pure-audio.service
sed "s/@USER@/$U/g" "$D/50-pure-audio.rules.in" > /etc/polkit-1/rules.d/50-pure-audio.rules
chmod 644 /etc/systemd/system/pure-audio.service /etc/polkit-1/rules.d/50-pure-audio.rules
[ -f /etc/default/pure-audio ] || install -Dm644 "$D/pure-audio.default" /etc/default/pure-audio
install -d -m755 /mnt/nfs   # the default music folder: the player starts (empty library) before any share is added
grep -q '^PA_FAN_OFF=' /etc/default/pure-audio || sed -n '/^# Fan:/,/^PA_FAN_OFF_BELOW=/p' "$D/pure-audio.default" >> /etc/default/pure-audio
grep -q '^WIIM_IP=' /etc/default/pure-audio || sed -n "/^# A WiiM streamer's address/,/^WIIM_IP=/p" "$D/pure-audio.default" >> /etc/default/pure-audio
# older installs put the stage in /dev/shm (logind RemoveIPC wipes it): the service sets it now
sed -i "/^PA_STAGE=\/dev\/shm\/pure-audio-stage$/d" /etc/default/pure-audio
install -Dm644 "$D/pure-audio.desktop" /usr/local/share/applications/pure-audio.desktop
[ -f "$D/README.md" ] && install -Dm644 "$D/README.md" /usr/local/share/doc/pure-audio/README.md
systemctl daemon-reload
systemd-analyze verify /etc/systemd/system/pure-audio.target /etc/systemd/system/pure-audio*.service 2>&1 | grep -v "^$" || true
echo "Pure Audio installed for $U. Switch with: pure-audio on   (back: pure-audio off). Nothing starts at boot."

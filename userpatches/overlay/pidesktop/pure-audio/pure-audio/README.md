# Pure Audio

Headless music mode for the board. The desktop closes, the music plays to your USB DAC as it is
in the file (or, with a WiiM's address in the settings, to the WiiM over the network), and you
control it from your phone. The page shows BIT-PERFECT while nothing on the board changes the
samples, and says what does otherwise (a rate the DAC does not take, a lossy file, the DAC's own
volume turned down). What the DAC or the cable does after that, it cannot see.

## Switch
- **Into Pure Audio:** the **Pure Audio** entry in the app menu, or `pure-audio on`.
- **Back to the desktop:** the **Desktop** button on the phone page, or `pure-audio off`.
- **Restart:** the **Restart** button on the phone page restarts the board to the desktop (also
  when Pure Audio starts at power-on: that one restart comes back to the desktop).
- **Shut down:** the **Shut down** button on the phone page (in Pure Audio), or one press of the
  board's power button. Wait 30 seconds before switching the power off.
- **Start in Pure Audio at power-on:** `pure-audio boot on` (`pure-audio boot off` to undo).
- **Phone page:** `http://<board address>:8930/`. `pure-audio status` prints it.

## What it does
- Plays with mpv straight to the DAC's ALSA hardware device: no PipeWire, no
  resampling, no software volume. Volume is on your amplifier.
- Each track opens the DAC at the file's own sample rate. Samples go out as 32-bit
  (or 24-bit when that is all the DAC takes); 16- and 24-bit values arrive unchanged.
  Gapless between tracks at the same rate.
- Copies the current track and the next ones into RAM first, so playback never reads
  the NAS or the SD card. A track too big for the free RAM plays from the NAS.
- The page shows **BIT-PERFECT** when the DAC runs at the file's own rate and format
  and the player changes nothing, or says what changed (resampled, float converted to
  integer, a lossy or DSD file, player volume not at 100 %).
- Playlists from the phone: add to the queue, play next, reorder, remove, save and load
  playlists, shuffle (tracks or whole albums) and repeat, all while the music plays (see the
  wiim-hires README). The shuffle order is decided in advance, so the next tracks are still
  copied to RAM and played gaplessly. Saved playlists are kept in
  `~/.local/share/wiim-hires/playlists` of the user Pure Audio runs as, the folder the desktop
  app uses too. Their tracks are named relative to the music folder (`/mnt/nfs` here; on the
  desktop the SMB share or `~/Music`), so a playlist saved in one finds its tracks in the other
  only if the music sits at the same paths below both: here the share's own folder (`Music/...`)
  is part of the path.
- When something goes wrong, the page says what and waits instead of skipping:
  - the DAC drops off USB: playback resumes at the same spot when it is back;
  - another program holds the DAC (for example Rhythmbox on the desktop): it starts
    when the DAC is free;
  - the NAS cannot be reached: it pauses at that track; press play to retry.
- While on: Wi-Fi off for the session (when Ethernet is up; a reboot always brings it
  back), Bluetooth off, the fan off (it comes back on if the chip reaches 70 °C and goes off
  again below 60 °C; `PA_FAN_OFF=0` leaves it alone), the player pinned to one big core at real-time priority with
  the DAC's USB interrupt on the same core, and the desktop audio server stopped so it
  cannot grab the DAC. All of it is put back when you leave.
- Switching starts or stops only the desktop (no `systemctl isolate`), so other
  services keep running and the clock is never touched.
- The control page has no login: anyone on your home network can open it, play, stop, restart
  or shut the board down, and download the music. Use it on a network you trust. A web page you
  visit cannot do those things through your browser (commands are accepted only from the page
  itself, addressed to the board's own address or name), and it serves nothing but the music
  under the music folder.

## Music over NFS
`pure-audio share NAS:/volume1/Music` adds that NFS share, read-only, as a folder in the music
folder `/mnt/nfs` (`/mnt/nfs/Music`; the folder keeps the share's own name). Add as many shares
as you like; each one is a top-level source in the library. It tries each share first and says what to fix on the NAS if it fails. The mounts wait
for first use, so the board boots fine with the NAS off. `pure-audio share` lists them;
`pure-audio share remove NAME` (or `all`) takes them out again. Synology's own `#recycle`,
`#snapshot` and `@eaDir` folders, which NFS shows and SMB hides, are left out of the library.

On a Synology: Control Panel > File Services > NFS > Enable NFS service (NFSv3 is enough);
then for each folder, Shared Folder > (folder) > Edit > NFS Permissions > Create: the board's
address, Read only, Squash "Map all users to admin", Security AUTH_SYS (shown as "sys"). The
mount path to use is shown at the bottom of that tab, for example `/volume1/Music`.

## Settings
`/etc/default/pure-audio`: music folder, port, DAC, WiiM address, RAM budget, core, radios, fan.
Comments after a value are fine; a value that makes no sense is ignored and logged
(`journalctl -u pure-audio`).

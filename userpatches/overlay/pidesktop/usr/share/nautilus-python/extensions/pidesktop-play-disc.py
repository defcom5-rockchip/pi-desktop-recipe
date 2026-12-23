# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright (C) 2026 defcom5-rockchip (Plaid Pi). See LICENSE in the recipe repository.
# Plaid Pi: "Play DVD or Blu-ray" in the Files right-click menu (GNOME), as Dolphin's service menu on KDE.
# Shown on the folder background and on selected folders; hands the folders to cinemosk-play, which finds the disc copy at
# any level (VIDEO_TS or BDMV inside) and plays it full screen in mpv, or says that it found none.
import shutil
import subprocess

import gi

gi.require_version("Nautilus", "4.1")
from gi.repository import GObject, Nautilus

PLAYER = "/usr/local/bin/cinemosk-play"


def _local_path(file_info):
    location = file_info.get_location()
    # network folders (smb://, sftp://) have a local path only through the gvfs FUSE mount
    return location.get_path() if location is not None else None


def _spawn(argv):
    """Start argv in its own systemd scope: Files runs as a D-Bus service (org.gnome.Nautilus.service) and everything
    in that service is stopped when Files exits, which would close the player it opened. Plain start without systemd-run."""
    run = shutil.which("systemd-run")
    cmd = [run, "--user", "--scope", "--collect", "--quiet", "--"] + argv if run else argv
    try:
        subprocess.Popen(cmd, stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL,
                         start_new_session=True)
    except OSError:
        pass


def _play(_item, paths):
    _spawn([PLAYER] + paths)


def _item(name, paths):
    item = Nautilus.MenuItem(name=name, label="Play DVD or Blu-ray", icon="cinemosk")
    item.connect("activate", _play, paths)
    return [item]


class PiDesktopPlayDisc(GObject.GObject, Nautilus.MenuProvider):
    def get_background_items(self, folder):
        path = _local_path(folder)
        return _item("PiDesktopPlayDisc::background", [path]) if path else []

    def get_file_items(self, files):
        if not files or not all(f.is_directory() for f in files):
            return []
        paths = [_local_path(f) for f in files]
        return _item("PiDesktopPlayDisc::folders", paths) if all(paths) else []

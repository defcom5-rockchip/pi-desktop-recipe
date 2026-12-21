-- SPDX-License-Identifier: GPL-3.0-or-later
-- Copyright (C) 2026 defcom5-rockchip (Pi-Desktop). See LICENSE in the recipe repository.
-- pidesktop-netpath.lua — two things for files dropped on mpv or opened from the file manager's network view:
--  1. A network URL mpv has no handler for (smb://, sftp://, ftp(s)://, nfs://, mtp://, afp://) is turned into a local path by the
--     desktop's own FUSE bridge (kio-fuse on KDE, GVFS on GNOME) through /usr/local/bin/pidesktop-local-path.
--     Such a path is read a little at a time, so the OSD suggests the Network Drive, which reads well ahead.
--  2. When a load fails, say what went wrong on the OSD. (Keeping the window open is the desktop entry's job: it starts mpv
--     with --idle=yes, because before mpv 0.42 pseudo-gui's idle=once quit on a failed load, and a runtime change of idle
--     is not honoured.)
--     A kio-fuse path fails to open when the file manager has not been given that share's password (KIO cannot ask
--     through FUSE; the kernel reports EPERM), so for network drops the message points at the Network Drive.
--     mpv has already cleared "path" by the time end-file fires, so the name is remembered from the on_load hook.
local schemes = { smb = true, sftp = true, ftp = true, ftps = true, nfs = true, mtp = true, afp = true }
local last_url, last_is_net = nil, false

mp.add_hook("on_load", 50, function()
    local url = mp.get_property("stream-open-filename")
    if not url then return end
    last_url, last_is_net = url, false
    local scheme = url:match("^([%a][%w+.-]*)://")
    if not scheme or not schemes[scheme:lower()] then return end
    -- Only an address the user opened, or an entry of a playlist that is a local file or on a share. Not an entry of a
    -- playlist fetched from the web or from an FTP server, which can be as public as a web server (mpv refuses such entries
    -- itself, but this hook runs first, and the file bridge would connect to them), nor an address another hook (yt-dlp)
    -- put in place of the one opened.
    local pl = mp.get_property("playlist-path", ""):match("^([%a][%w+.-]*)://")
    pl = pl and pl:lower()
    if url ~= mp.get_property("path") or (pl and (not schemes[pl] or pl == "ftp" or pl == "ftps")) then return end
    last_is_net = true
    local r = mp.command_native({ name = "subprocess", playback_only = false, capture_stdout = true,
                                  args = { "/usr/local/bin/pidesktop-local-path", url } })
    if r and r.status == 0 and r.stdout and r.stdout ~= "" then
        local path = r.stdout:gsub("\n$", "")
        mp.msg.info("network location opened through the desktop's file bridge: " .. path)
        mp.set_property("stream-open-filename", path)
        mp.osd_message("Playing over the network, read a little at a time.\nFor smooth playback add this share as a Network Drive (see the How-To).", 6)
    else
        mp.msg.warn("no local path for " .. url)
    end
end)

mp.register_event("end-file", function(e)
    if e.reason ~= "error" then return end
    local name = last_url or "the file"
    local hint = ""
    if last_is_net or name:match("^/run/user/%d+/kio%-fuse%-") or name:match("/gvfs/") then
        hint = "\nOpen it from the Network Drive instead (How-To, section 4): the file manager's own network view can't hand the file over."
    end
    mp.osd_message("Couldn't open " .. name .. hint, 10)
end)

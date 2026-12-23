-- Plaid Pi (KDE on Wayland): play video the default renderer cannot draw in time through the zero-copy output.
--
-- Measured on the Orange Pi 5 Plus (2026-12-21, Mesa's Panfrost driver, 4K screen): the default renderer drops about
-- half the frames of HDR video at 60 frames a second, at any picture size once it fills the screen (its HDR-to-SDR
-- pass takes 20-23 ms of GPU time per frame, the budget is 16.7 ms), and of the heaviest 8-bit 4K60 AV1 scenes;
-- vo=dmabuf-wayland with the decoder queue drops under 1 %. dmabuf-wayland hands the decoder's picture to the
-- compositor as it is: no mpv scaling filters, shaders or tone-mapping controls (KWin scales it and maps HDR to the
-- screen), and it shows hardware-decoded pictures only. So it is chosen per file, only above 30 frames a second,
-- only for 4K or HDR, only where the hardware decodes the codec, and it is taken back if hardware decoding does not
-- start. 4K is known before the file starts; HDR only from the first picture, so an HDR file below 4K switches
-- output once at its start.
-- Off switch: --script-opts=pidesktop_fastvo-enable=no, or any --vo= on the command line or in the user's mpv.conf.
local o = { enable = true, min_pixels = 3840 * 1600, min_fps = 31 }
require("mp.options").read_options(o, "pidesktop_fastvo")

local hw = { h264 = true, hevc = true, vp9 = true, av1 = true, vp8 = true, mpeg2video = true }
local picked = false      -- this file plays through dmabuf-wayland by our choice
local candidate = false   -- fast enough to need it if its first picture turns out to be HDR

local function kde_wayland()
    return (os.getenv("XDG_CURRENT_DESKTOP") or ""):find("KDE") ~= nil and (os.getenv("WAYLAND_DISPLAY") or "") ~= ""
end

local function pick(why)
    mp.set_property("file-local-options/vo", "dmabuf-wayland")
    mp.set_property("file-local-options/vd-queue-enable", "yes")
    mp.set_property("file-local-options/vd-queue-max-samples", "8")
    picked, candidate = true, false
    mp.msg.info(why .. ": zero-copy output")
end

mp.add_hook("on_preloaded", 50, function()
    picked, candidate = false, false
    if not o.enable or not kde_wayland() then return end
    if mp.get_property("vo", "") ~= "" then return end                 -- the user chose an output
    if mp.get_property("hwdec", "no") == "no" then return end
    -- tracks are not selected yet at this point: the video track mpv will take is the one --vid names, else the first
    -- that is not a cover picture
    local vid = tonumber(mp.get_property("vid", "auto"))
    for _, t in ipairs(mp.get_property_native("track-list", {})) do
        if t.type == "video" and not t.image and not t.albumart and (not vid or t.id == vid) then
            local w, h, fps = t["demux-w"] or 0, t["demux-h"] or 0, t["demux-fps"] or 0
            if hw[t.codec or ""] and w <= 4096 and h <= 2304 and fps >= o.min_fps then
                if w * h >= o.min_pixels then
                    pick(string.format("%dx%d at %.3f fps (%s)", w, h, fps, t.codec))
                else
                    candidate = true
                end
            end
            return
        end
    end
end)

-- hardware decoding did not start (a profile the decoder lacks, a damaged file): back to the default renderer,
-- which shows software-decoded pictures
mp.observe_property("hwdec-current", "string", function(_, v)
    if picked and v == "no" then
        picked = false
        mp.msg.warn("no hardware decoding for this file: back to the default output")
        mp.set_property("file-local-options/vo", "")
    end
end)

mp.observe_property("video-params", "native", function(_, p)
    if candidate and p and p["hw-pixelformat"] and (p.gamma == "pq" or p.gamma == "hlg") then
        pick(string.format("HDR (%s) above 30 fps", p.gamma))
    end
end)

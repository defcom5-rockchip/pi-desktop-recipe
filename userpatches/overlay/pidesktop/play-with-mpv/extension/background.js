// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 defcom5-rockchip (Plaid Pi). See LICENSE in the recipe repository.
// Play with mpv: two right-click entries that hand one http(s) URL to the native host,
// which starts mpv. Nothing else is read or sent.

const HOST = "io.github.defcom5_rockchip.play_with_mpv";
const WEB = ["http://*/*", "https://*/*"];

chrome.runtime.onInstalled.addListener(() => {
  chrome.contextMenus.removeAll(() => {
    chrome.contextMenus.create({ id: "link", title: "Play link with mpv", contexts: ["link"], targetUrlPatterns: WEB });
    chrome.contextMenus.create({ id: "page", title: "Play page with mpv", contexts: ["page"], documentUrlPatterns: WEB });
  });
});

chrome.contextMenus.onClicked.addListener((info) => {
  const url = info.menuItemId === "link" ? info.linkUrl : info.pageUrl;
  chrome.runtime.sendNativeMessage(HOST, { url }).catch(console.error);
});

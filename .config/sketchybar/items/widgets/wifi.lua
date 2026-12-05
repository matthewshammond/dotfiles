local icons = require("icons")
local colors = require("colors")
local settings = require("settings")
local popup = require("helpers.popup")

-- Execute the event provider binary which provides the event "network_update"
-- for the network interface "en0", which is fired every 2.0 seconds.
sbar.exec(
	"killall network_load >/dev/null; $CONFIG_DIR/helpers/event_providers/network_load/bin/network_load en0 network_update 2.0"
)
local popup_width = 250

local wifi_up = sbar.add("item", "widgets.wifi1", {
	position = "right",
	padding_left = -5,
	width = 0,
	icon = {
		padding_right = 0,
		font = {
			style = settings.font.style_map["Bold"],
			size = 9.0,
		},
		string = icons.wifi.upload,
		color = colors.wifi_widget_icon or colors.white,
	},
	label = {
		font = {
			family = settings.font.numbers,
			style = settings.font.style_map["Bold"],
			size = 9.0,
		},
		color = colors.wifi_widget_upload or colors.yellow,
		string = "en0 Bps",
	},
	y_offset = 4,
})

local wifi_down = sbar.add("item", "widgets.wifi2", {
	position = "right",
	padding_left = -5,
	icon = {
		padding_right = 0,
		font = {
			style = settings.font.style_map["Bold"],
			size = 9.0,
		},
		string = icons.wifi.download,
		color = colors.wifi_widget_icon or colors.white,
	},
	label = {
		font = {
			family = settings.font.numbers,
			style = settings.font.style_map["Bold"],
			size = 9.0,
		},
		color = colors.wifi_widget_download or colors.blue,
		string = "en0 Bps",
	},
	y_offset = -4,
})

local wifi = sbar.add("item", "widgets.wifi.padding", {
	position = "right",
	label = { drawing = false },
})

-- Background around the item
local wifi_bracket = sbar.add("bracket", "widgets.wifi.bracket", {
	wifi.name,
	wifi_up.name,
	wifi_down.name,
}, {
	background = { color = colors.wifi_widget_bg or colors.transparent },
	popup = { align = "center", height = 30 },
})

local ssid = sbar.add("item", {
	position = "popup." .. wifi_bracket.name,
	icon = {
		font = {
			style = settings.font.style_map["Bold"],
		},
		string = icons.wifi.router,
	},
	width = popup_width,
	align = "center",
	label = {
		font = {
			size = 15,
			style = settings.font.style_map["Bold"],
		},
		max_chars = 18,
		string = "????????????????",
	},
	background = {
		height = 2,
		color = colors.grey or 0xffd5c4a1,  -- Fallback to hex value if colors.grey is not available
		y_offset = -15,
	},
})

local hostname = sbar.add("item", {
	position = "popup." .. wifi_bracket.name,
	icon = {
		align = "left",
		string = "Hostname:",
		width = popup_width / 2,
	},
	label = {
		max_chars = 20,
		string = "????????????",
		width = popup_width / 2,
		align = "right",
	},
})

local ip = sbar.add("item", {
	position = "popup." .. wifi_bracket.name,
	icon = {
		align = "left",
		string = "IP:",
		width = popup_width / 2,
	},
	label = {
		string = "???.???.???.???",
		width = popup_width / 2,
		align = "right",
	},
})

local public_ip = sbar.add("item", {
	position = "popup." .. wifi_bracket.name,
	icon = {
		align = "left",
		string = "Public IP:",
		width = popup_width / 2,
	},
	label = {
		string = "???.???.???.???",
		width = popup_width / 2,
		align = "right",
	},
})

local mask = sbar.add("item", {
	position = "popup." .. wifi_bracket.name,
	icon = {
		align = "left",
		string = "Subnet mask:",
		width = popup_width / 2,
	},
	label = {
		string = "???.???.???.???",
		width = popup_width / 2,
		align = "right",
	},
})

local router = sbar.add("item", {
	position = "popup." .. wifi_bracket.name,
	icon = {
		align = "left",
		string = "Router:",
		width = popup_width / 2,
	},
	label = {
		string = "???.???.???.???",
		width = popup_width / 2,
		align = "right",
	},
})

sbar.add("item", { position = "right", width = settings.group_paddings })

wifi_up:subscribe("network_update", function(env)
	-- Use custom theme colors if available, otherwise fall back to standard colors
	local up_color = (env.upload == "000 Bps") and colors.grey or (colors.wifi_widget_upload or colors.yellow)
	local down_color = (env.download == "000 Bps") and colors.grey or (colors.wifi_widget_download or colors.blue)
	local icon_color = colors.wifi_widget_icon or colors.white
	
	wifi_up:set({
		icon = { color = icon_color },
		label = {
			string = env.upload,
			color = up_color,
		},
	})
	wifi_down:set({
		icon = { color = icon_color },
		label = {
			string = env.download,
			color = down_color,
		},
	})
end)

local function update_status()
	sbar.exec("ipconfig getifaddr en0", function(ip)
		local connected = not ((ip or ""):gsub("%s", "") == "")
		wifi:set({
			icon = {
				string = connected and icons.wifi.connected or icons.wifi.disconnected,
				color = connected and (colors.wifi_widget_icon or colors.white) or colors.red,
			},
		})
	end)
end

-- wifi_change/system_woke can fire before DHCP has assigned an address, so
-- re-check shortly after, and poll as a fallback so the icon never sticks.
wifi:set({ update_freq = 30 })
wifi:subscribe({ "wifi_change", "system_woke" }, function()
	update_status()
	sbar.delay(5, update_status)
end)
wifi:subscribe({ "routine", "forced" }, update_status)

-- Subscribe to theme changes to update colors
wifi_up:subscribe("theme_changed", function()
    -- Trigger a network update to refresh colors
    sbar.trigger("network_update")
end)

wifi_down:subscribe("theme_changed", function()
    -- Trigger a network update to refresh colors
    sbar.trigger("network_update")
end)

local function trim(value)
	return (value or ""):gsub("^%s+", ""):gsub("%s+$", "")
end

-- macOS Location Services redacts the SSID to "<redacted>" for most CLI tools.
local function network_name(raw, connected)
	raw = trim(raw)
	if raw == "" or raw:lower():find("redacted", 1, true) or raw:lower():find("not associated", 1, true) then
		return connected and "Wi-Fi" or "Disconnected"
	end
	return raw
end

local wifi_popup = popup.controller(wifi_bracket)

-- Public IP needs an external lookup; cache it so repeated hovers don't spam it.
local public_ip_cache = { value = nil, fetched_at = 0 }
local PUBLIC_IP_TTL = 60

local function update_public_ip()
	if public_ip_cache.value and os.time() - public_ip_cache.fetched_at < PUBLIC_IP_TTL then
		public_ip:set({ label = public_ip_cache.value })
		return
	end
	sbar.exec("curl -s --max-time 3 https://ifconfig.me", function(result)
		result = trim(result)
		if result:match("^[%x%.:]+$") then
			public_ip_cache.value = result
			public_ip_cache.fetched_at = os.time()
			public_ip:set({ label = result })
		else
			public_ip:set({ label = "—" })
		end
	end)
end

local function show_details()
	wifi_popup.keep()
	update_public_ip()
	sbar.exec("ipconfig getifaddr en0", function(ip_result)
		ip_result = trim(ip_result)
		local connected = ip_result ~= ""
		ip:set({ label = connected and ip_result or "—" })
		sbar.exec("ipconfig getsummary en0 | awk -F ' SSID : ' '/ SSID : / {print $2}'", function(ssid_result)
			ssid:set({ label = network_name(ssid_result, connected) })
		end)
	end)
	sbar.exec("networksetup -getcomputername", function(result)
		hostname:set({ label = trim(result) })
	end)
	sbar.exec("networksetup -getinfo Wi-Fi | awk -F 'Subnet mask: ' '/^Subnet mask: / {print $2}'", function(result)
		mask:set({ label = trim(result) })
	end)
	sbar.exec("networksetup -getinfo Wi-Fi | awk -F 'Router: ' '/^Router: / {print $2}'", function(result)
		router:set({ label = trim(result) })
	end)
end

local function bind_icon(item)
	item:subscribe("mouse.entered", show_details)
	item:subscribe("mouse.exited", wifi_popup.hide_soon)
end

bind_icon(wifi)
bind_icon(wifi_up)
bind_icon(wifi_down)

local function copy_label_to_clipboard(env)
	local label = sbar.query(env.NAME).label.value
	sbar.exec('echo "' .. label .. '" | pbcopy')
	sbar.set(env.NAME, { label = { string = icons.clipboard, align = "center" } })
	sbar.delay(1, function()
		sbar.set(env.NAME, { label = { string = label, align = "right" } })
	end)
end

ssid:subscribe("mouse.clicked", copy_label_to_clipboard)
hostname:subscribe("mouse.clicked", copy_label_to_clipboard)
ip:subscribe("mouse.clicked", copy_label_to_clipboard)
public_ip:subscribe("mouse.clicked", copy_label_to_clipboard)
mask:subscribe("mouse.clicked", copy_label_to_clipboard)
router:subscribe("mouse.clicked", copy_label_to_clipboard)

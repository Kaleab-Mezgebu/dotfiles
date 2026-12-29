-- Keyboard, mouse and touchpad. The Settings app (Super + I) changes all of this.

-- Start with the keyboard this computer was set up with; "localectl" shows it
local function keyboard()
	local set = {}
	local file = io.open("/etc/vconsole.conf")
	if not file then return "us", "", "" end
	for line in file:lines() do
		local key, value = line:match("^%s*([%u_]+)%s*=%s*[\"']?(.-)[\"']?%s*$")
		if key then set[key] = value end
	end
	file:close()
	local layout, variant = set.XKBLAYOUT or "", set.XKBVARIANT or ""
	-- Only the console keyboard is known: systemd has a list of which is which
	local names = layout == "" and set.KEYMAP and io.open("/usr/share/systemd/kbd-model-map")
	if names then
		for line in names:lines() do
			local console, xkb, _, kind = line:match("^(%S+)%s+(%S+)%s+(%S+)%s+(%S+)")
			if console == set.KEYMAP then
				layout, variant = xkb, kind == "-" and "" or kind
				break
			end
		end
		names:close()
	end
	if layout == "" then return "us", "", "" end
	-- Shortcuts are read by the first language, so that one needs Latin letters
	local others = " ru ua by bg mk rs me gr il ara iq sy ir af pk in bd lk th la kh mm np mn kz kg tj uz ge am ma dz eg et jo mv bt "
	if others:find(" " .. layout:match("^[^,]+") .. " ", 1, true) then
		layout, variant = "us," .. layout:gsub(",us$", ""), "," .. variant
	end
	variant = variant:gsub(",+$", "")
	return layout, variant, layout:find(",") and "grp:win_space_toggle" or ""
end
local layout, variant, options = keyboard()

hl.config({
	input = {
		kb_layout = layout,
		kb_variant = variant,
		kb_options = options,
		follow_mouse = 1,
		sensitivity = 0, -- -1.0 to 1.0
		touchpad = {
			natural_scroll = false,
		},
	},
})

-- Three fingers sideways: the next or previous workspace follows your hand.
-- About 6 mm is enough, however fast you are; less glides back.
hl.config({
	gestures = {
		workspace_swipe_distance = 250, -- a whole screen; 25 is about 3 mm
		workspace_swipe_cancel_ratio = 0.18, -- the part of it that counts as meant
		workspace_swipe_min_speed_to_force = 0, -- only the distance counts, so a three-finger tap never switches
	},
})
hl.gesture({
	fingers = 3,
	direction = "horizontal",
	action = "workspace",
})

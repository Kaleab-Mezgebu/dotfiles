-- Graphics cards. Intel, AMD and NVIDIA need nothing here; Hyprland finds them itself.
-- In a virtual machine without a real card, everything is drawn by the processor,
-- so the effects that cost the most are turned off.
local simulated = {
	["0x1af4"] = true, -- QEMU and others (virtio)
	["0x1b36"] = true, -- QEMU (QXL)
	["0x1234"] = true, -- QEMU (standard)
	["0x15ad"] = true, -- VMware
	["0x80ee"] = true, -- VirtualBox
	["0x1414"] = true, -- Hyper-V
}
local found, real = 0, 0
for n = 0, 15 do
	local file = io.open("/sys/class/drm/card" .. n .. "/device/vendor")
	if file then
		found = found + 1
		if not simulated[file:read("l")] then
			real = real + 1
		end
		file:close()
	end
end

if found > 0 and real == 0 then
	hl.config({
		decoration = { blur = { enabled = false }, shadow = { enabled = false } },
		animations = { enabled = false },
	})
end

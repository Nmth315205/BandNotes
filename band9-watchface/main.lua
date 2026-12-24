-- BandNotes launcher for Smart Band 9 (192 x 490, EasyFace device 366).
-- Uses the documented Vela Activity Manager command for this app only.
-- No pairing changes, network, filesystem writes, memory patching or modules.
local lvgl = require("lvgl")
local dataman = require("dataman")
local base = SCRIPT_PATH or ""
local function asset(name) return base .. name .. ".png" end

local root = lvgl.Object(nil, {
    w = lvgl.HOR_RES(), h = lvgl.VER_RES(), bg_color = 0x000000,
    bg_opa = 255, border_width = 0, pad_all = 0
})
root:clear_flag(lvgl.FLAG.SCROLLABLE)
root:add_flag(lvgl.FLAG.EVENT_BUBBLE) -- preserve the system long-press gesture

local function image(parent, name, x, y, w, h)
    local obj = parent:Image { src = asset(name), x = x, y = y, w = w, h = h }
    obj:clear_flag(lvgl.FLAG.CLICKABLE) -- let the button receive taps through its image
    obj:add_flag(lvgl.FLAG.EVENT_BUBBLE)
    return obj
end

image(root, "title", 12, 54, 168, 32)
local digitX = { 16, 52, 104, 140 }
local digits = {}
for i = 1, 4 do digits[i] = image(root, "digit0", digitX[i], 110, 36, 64) end
image(root, "colon", 88, 110, 16, 64)

local hour, minute = 0, 0
local function paintTime()
    local value = string.format("%02d%02d", hour % 24, minute % 60)
    for i = 1, 4 do digits[i]:set { src = asset("digit" .. value:sub(i, i)) } end
end
local subscriptions = {}
subscriptions[1] = dataman.subscribe("timeHour", root, function(_, value)
    hour = math.floor(value / 256); paintTime()
end)
subscriptions[2] = dataman.subscribe("timeMinute", root, function(_, value)
    minute = math.floor(value / 256); paintTime()
end)

image(root, "hint", 12, 192, 168, 44)
local button = lvgl.Object(root, {
    x = 12, y = 258, w = 168, h = 108, radius = 24,
    bg_color = 0x16B9DD, bg_opa = 255, border_width = 0, pad_all = 0
})
button:clear_flag(lvgl.FLAG.SCROLLABLE)
button:add_flag(lvgl.FLAG.CLICKABLE)
button:add_flag(lvgl.FLAG.EVENT_BUBBLE)
image(button, "open", 0, 0, 168, 108)
local status = image(root, "ready", 12, 390, 168, 44)
local launching = false
button:onevent(lvgl.EVENT.SHORT_CLICKED, function()
    if launching then return end
    launching = true
    -- A foreground am command may wait for this UI thread. Request NSH
    -- background execution; support still depends on the device's firmware.
    -- This status means requested, never confirmed opened.
    status:set { src = asset("requested") }
    if type(os) ~= "table" or type(os.execute) ~= "function" then
        status:set { src = asset("noapi") }
        return
    end
    local called, success, reason, code = pcall(function()
        return os.execute("am start com.band11.notes &")
    end)
    -- Do not touch page widgets after a successful launch; the page may be gone.
    if not called then
        status:set { src = asset("apierror") }
    elseif success ~= true and success ~= 0 then
        local missing = (reason == "exit" and code == 127) or success == 127 or success == 32512
        status:set { src = asset(missing and "nocommand" or "rejected") }
    end
end)

function pageOnPause()
    for _, token in ipairs(subscriptions) do dataman.pause(token) end
end
function pageOnResume()
    launching = false -- allow a new request only after leaving/resuming the face
    for _, token in ipairs(subscriptions) do dataman.resume(token) end
end

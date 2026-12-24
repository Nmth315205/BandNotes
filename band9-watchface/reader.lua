-- Original offline reader. All text is rendered by the paired iPhone to PNG.
-- Only our own bounded manifest is read; no commands, networking or app launch.
local lvgl = require("lvgl")
local dataman = require("dataman")
local base = SCRIPT_PATH or ""
local function asset(name) return base .. name .. ".png" end
local counts = {}
local file
if type(io) == "table" and type(io.open) == "function" then
    local ok, value = pcall(io.open, base .. "index.dat", "rb")
    if ok then file = value end
end
if file then
    local ok, text = pcall(function() return file:read(4097) end)
    pcall(function() file:close() end)
    if not ok or type(text) ~= "string" then text = "" end
    if #text <= 4096 then
        local lines = {}
        for line in text:gmatch("[^\r\n]+") do lines[#lines + 1] = line end
        local size = tonumber(lines[2])
        if lines[1] == "BNR1" and size and size >= 0 and size <= 10 and size % 1 == 0 and #lines == size + 2 then
            local total, valid = 0, true
            for i = 1, size do
                local value = tonumber(lines[i + 2])
                if not value or value < 1 or value > 40 or value % 1 ~= 0 then valid = false; break end
                counts[i] = value; total = total + value
            end
            if not valid or total > 40 then counts = {} end
        end
    end
end
local root = lvgl.Object(nil, {w=lvgl.HOR_RES(), h=lvgl.VER_RES(), bg_color=0, bg_opa=255, border_width=0, pad_all=0})
root:clear_flag(lvgl.FLAG.SCROLLABLE)
root:add_flag(lvgl.FLAG.EVENT_BUBBLE)
local function view()
    local obj = lvgl.Object(root, {x=0,y=0,w=192,h=490,bg_color=0,bg_opa=255,border_width=0,pad_all=0})
    obj:clear_flag(lvgl.FLAG.SCROLLABLE); obj:add_flag(lvgl.FLAG.EVENT_BUBBLE)
    return obj
end
local function image(parent, name, x,y,w,h)
    local obj = parent:Image{src=asset(name),x=x,y=y,w=w,h=h}
    obj:clear_flag(lvgl.FLAG.CLICKABLE); obj:add_flag(lvgl.FLAG.EVENT_BUBBLE)
    return obj
end
local function button(parent, name, x,y,w,h, callback)
    local obj = lvgl.Object(parent,{x=x,y=y,w=w,h=h,bg_color=0x16B9DD,bg_opa=255,border_width=0,pad_all=0})
    obj:clear_flag(lvgl.FLAG.SCROLLABLE); obj:add_flag(lvgl.FLAG.CLICKABLE); obj:add_flag(lvgl.FLAG.EVENT_BUBBLE)
    image(obj,name,0,0,w,h)
    obj:onevent(lvgl.EVENT.SHORT_CLICKED, callback)
    return obj
end
local home, library, reader = view(), view(), view()
local function show(active)
    for _, obj in ipairs({home, library, reader}) do
        if obj == active then obj:clear_flag(lvgl.FLAG.HIDDEN) else obj:add_flag(lvgl.FLAG.HIDDEN) end
    end
end
image(home,"title",12,54,168,32)
local digits, digitX = {}, {16,52,104,140}
for i=1,4 do digits[i]=image(home,"digit0",digitX[i],110,36,64) end
image(home,"colon",88,110,16,64)
local hour, minute = 0,0
local function paintTime()
    local value=string.format("%02d%02d",hour%24,minute%60)
    for i=1,4 do digits[i]:set{src=asset("digit" .. value:sub(i,i))} end
end
local subscriptions={}
subscriptions[1]=dataman.subscribe("timeHour",root,function(_,value) hour=math.floor(value/256); paintTime() end)
subscriptions[2]=dataman.subscribe("timeMinute",root,function(_,value) minute=math.floor(value/256); paintTime() end)
image(home,"summary",12,190,168,44)
image(home,"hint",12,390,168,44)
local note, page = 1,1
local title=image(library,"empty",12,120,168,180)
local body=image(reader,"empty",12,112,168,284)
local function paintNote()
    if #counts > 0 then title:set{src=asset(string.format("n%02d_title",note))} end
end
local function paintPage() body:set{src=asset(string.format("n%02d_%03d",note,page))} end
button(home,"read",12,258,168,108,function() paintNote(); show(library) end)
button(library,"home",12,58,168,40,function() show(home) end)
button(library,"open",12,320,168,60,function()
    if #counts == 0 then return end
    page=1; paintPage(); show(reader)
end)
button(library,"prev",12,410,74,45,function() if note>1 then note=note-1; paintNote() end end)
button(library,"next",106,410,74,45,function() if note<#counts then note=note+1; paintNote() end end)
button(reader,"back",12,58,168,40,function() show(library) end)
button(reader,"prev",12,410,74,45,function() if page>1 then page=page-1; paintPage() end end)
button(reader,"next",106,410,74,45,function() if page<counts[note] then page=page+1; paintPage() end end)
show(home)
function pageOnPause() for _,token in ipairs(subscriptions) do dataman.pause(token) end end
function pageOnResume() for _,token in ipairs(subscriptions) do dataman.resume(token) end end

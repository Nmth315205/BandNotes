"""Exercise the actual Lua event handlers with an isolated LVGL/dataman host.

Requires lupa. os.execute is replaced before loading the watchface, so no shell
commands are run on the host. This checks behavior, not firmware compatibility.
"""
from pathlib import Path
import unittest
from lupa import LuaRuntime

SOURCE = (Path(__file__).parent / "main.lua").read_text(encoding="utf-8")
HOST = r'''
objects = {}; calls = {}; subscriptions = {}; paused = {}; resumed = {}
lvgl = {FLAG={SCROLLABLE=1, EVENT_BUBBLE=2, CLICKABLE=3}, EVENT={SHORT_CLICKED=10}}
function lvgl.HOR_RES() return 192 end
function lvgl.VER_RES() return 490 end
local function object(parent, props)
  local obj = {parent=parent, props=props, flags={}, changes=0}
  function obj:add_flag(flag) self.flags[flag]=true end
  function obj:clear_flag(flag) self.flags[flag]=nil end
  function obj:Image(values) return object(self, values) end
  function obj:set(values)
    self.changes=self.changes+1
    for k,v in pairs(values) do self.props[k]=v end
  end
  function obj:onevent(event, fn) self.event=event; self.callback=fn end
  table.insert(objects,obj)
  return obj
end
lvgl.Object=object
dataman={}
function dataman.subscribe(key,obj,fn)
  subscriptions[key]={obj=obj,fn=fn}; return key
end
function dataman.pause(key) table.insert(paused,key) end
function dataman.resume(key) table.insert(resumed,key) end
function require(name) if name=='lvgl' then return lvgl end; if name=='dataman' then return dataman end; error(name) end
SCRIPT_PATH='/face/lua/'
os.execute=function(command)
  if command:sub(-2) ~= ' &' then error('foreground command would block the UI') end
  table.insert(calls,command)
  changesAtLaunch=objects[#objects].changes
  return true,'exit',0
end
'''

class LauncherTests(unittest.TestCase):
    def host(self, command=None):
        lua = LuaRuntime(unpack_returned_tuples=True)
        lua.execute(HOST)
        if command: lua.execute("os.execute=" + command)
        lua.execute(SOURCE)
        return lua

    def button(self, lua):
        return next(obj for _, obj in lua.globals().objects.items() if obj.callback is not None)

    def test_loading_does_not_launch_and_preserves_system_gesture(self):
        lua = self.host()
        self.assertEqual(len(lua.globals().calls), 0)
        self.assertTrue(lua.globals().objects[1].flags[2])
        self.assertEqual(self.button(lua).event, 10)

    def test_click_only_launches_bandnotes_and_does_not_mutate_page_after_success(self):
        lua = self.host()
        status = lua.globals().objects[len(lua.globals().objects)]
        self.button(lua).callback()
        self.assertEqual(list(lua.globals().calls.values()), ["am start com.band11.notes &"])
        self.assertTrue(status.props.src.endswith('requested.png'))
        self.assertEqual(status.changes, lua.globals().changesAtLaunch)

    def test_repeated_taps_do_not_spawn_repeated_launches(self):
        lua = self.host()
        for _ in range(5): self.button(lua).callback()
        self.assertEqual(len(lua.globals().calls), 1)
        lua.globals().pageOnPause(); lua.globals().pageOnResume()
        self.button(lua).callback()
        self.assertEqual(len(lua.globals().calls), 2)

    def test_button_artwork_does_not_capture_taps(self):
        lua = self.host()
        button = self.button(lua)
        self.assertTrue(button.flags[3])
        for _, obj in lua.globals().objects.items():
            if obj.props.src:
                self.assertIsNone(obj.flags[3])

    def test_missing_command_is_visible_and_does_not_retry(self):
        lua = self.host("function(cmd) table.insert(calls,cmd); return nil,'exit',127 end")
        self.button(lua).callback()
        self.assertEqual(len(lua.globals().calls), 1)
        self.assertTrue(lua.globals().objects[len(lua.globals().objects)].props.src.endswith('nocommand.png'))

    def test_api_exception_does_not_crash_the_face(self):
        lua = self.host("function(cmd) error('not supported') end")
        self.button(lua).callback()
        self.assertTrue(lua.globals().objects[len(lua.globals().objects)].props.src.endswith('apierror.png'))

    def test_missing_os_api_is_distinguished_from_command_failure(self):
        lua = self.host('nil')
        self.button(lua).callback()
        self.assertEqual(len(lua.globals().calls), 0)
        self.assertTrue(lua.globals().objects[len(lua.globals().objects)].props.src.endswith('noapi.png'))

    def test_other_failure_is_not_reported_as_missing_command(self):
        lua = self.host("function(cmd) return nil,'exit',1 end")
        self.button(lua).callback()
        self.assertTrue(lua.globals().objects[len(lua.globals().objects)].props.src.endswith('rejected.png'))

    def test_time_values_and_pause_resume(self):
        lua = self.host()
        for key, value in [('timeHour', 23), ('timeMinute', 59)]:
            sub = lua.globals().subscriptions[key]
            sub.fn(sub.obj, value * 256)
        assets = [obj.props.src for _, obj in lua.globals().objects.items() if obj.props.src]
        for digit in ['2','3','5','9']:
            self.assertIn('/face/lua/digit' + digit + '.png', assets)
        lua.globals().pageOnPause(); lua.globals().pageOnResume()
        self.assertEqual(len(lua.globals().paused), 2)
        self.assertEqual(len(lua.globals().resumed), 2)

if __name__ == '__main__':
    unittest.main()

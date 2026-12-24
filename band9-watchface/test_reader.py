"""Run the production reader in a host with LVGL and a read-only manifest.
This verifies navigation/data bounds, not physical firmware compatibility.
"""
from pathlib import Path
import unittest
from lupa import LuaRuntime
from test_launcher import HOST

SOURCE = (Path(__file__).parent / 'reader.lua').read_text(encoding='utf-8')

class ReaderTests(unittest.TestCase):
    def host(self, manifest='BNR1\n2\n2\n1\n', io_override=None):
        lua = LuaRuntime(unpack_returned_tuples=True)
        lua.execute(HOST.replace('CLICKABLE=3','CLICKABLE=3, HIDDEN=4'))
        lua.globals().manifest = manifest
        lua.execute('''
          reads=0; closed=0
          io.open=function(path,mode)
            assert(path==SCRIPT_PATH..'index.dat' and mode=='rb')
            return {read=function(_,n) reads=reads+1; return manifest:sub(1,n) end,
                    close=function() closed=closed+1 end}
          end
          function tap(index)
            local n=0
            for _,obj in ipairs(objects) do
              if obj.callback then n=n+1; if n==index then obj.callback(); return end end
            end
            error('button missing')
          end
        ''')
        if io_override: lua.execute(io_override)
        lua.execute(SOURCE)
        return lua

    def sources(self,lua):
        return [o.props.src for _,o in lua.globals().objects.items() if o.props.src]

    def test_read_select_flip_back_and_repeat(self):
        lua=self.host(); g=lua.globals()
        self.assertTrue(g.objects[3].flags[4]); self.assertTrue(g.objects[4].flags[4])
        for _ in range(3):
            g.tap(1); self.assertIsNone(g.objects[3].flags[4])
            g.tap(3); self.assertIn('/face/lua/n01_001.png',self.sources(lua))
            g.tap(8); self.assertIn('/face/lua/n01_002.png',self.sources(lua))
            g.tap(8); self.assertNotIn('/face/lua/n01_003.png',self.sources(lua))
            g.tap(7); self.assertIn('/face/lua/n01_001.png',self.sources(lua))
            g.tap(6); g.tap(2)
        self.assertEqual(len(g.calls),0)
        self.assertEqual(g.reads,1); self.assertEqual(g.closed,1)

    def test_second_note_and_bounds(self):
        lua=self.host(); g=lua.globals();g.tap(1);g.tap(5);g.tap(5)
        self.assertIn('/face/lua/n02_title.png',self.sources(lua))
        g.tap(3);g.tap(7);g.tap(8)
        self.assertIn('/face/lua/n02_001.png',self.sources(lua))
        g.tap(6);g.tap(4);g.tap(4);g.tap(3)
        self.assertIn('/face/lua/n01_001.png',self.sources(lua))

    def test_empty_and_invalid_manifests_keep_home_usable(self):
        for manifest in ['BNR1\n0\n','bad','BNR1\n11\n'+'1\n'*11,'BNR1\n1\n0\n',
                         'BNR1\n2\n30\n30\n','BNR1\n1\n1\nextra\n','BNR1\n1.5\n1\n','x'*5000]:
            with self.subTest(manifest=manifest[:30]):
                lua=self.host(manifest);g=lua.globals();g.tap(1);g.tap(3)
                self.assertTrue(g.objects[4].flags[4])
                g.tap(2);self.assertIsNone(g.objects[2].flags[4])
                self.assertEqual(len(g.calls),0)

    def test_missing_or_unreadable_manifest_does_not_break_clock_or_navigation(self):
        for override in ["io=nil", "io.open=function() return nil end", "io.open=function() error('unavailable') end",
                         "io.open=function() return {read=function() error('read failed') end,close=function() end} end"]:
            with self.subTest(override=override):
                lua=self.host(io_override=override);g=lua.globals()
                g.tap(1);g.tap(3);self.assertTrue(g.objects[4].flags[4])
                g.tap(2);self.assertIsNone(g.objects[2].flags[4])

    def test_long_press_bubbles_and_images_do_not_capture_buttons(self):
        lua=self.host()
        for _,o in lua.globals().objects.items():
            self.assertTrue(o.flags[2])
            if o.props.src: self.assertIsNone(o.flags[3])
            if o.callback: self.assertTrue(o.flags[3])

    def test_clock_and_lifecycle(self):
        lua=self.host();g=lua.globals()
        for key,value in [('timeHour',23),('timeMinute',59)]:
            sub=g.subscriptions[key];sub.fn(sub.obj,value*256)
        for digit in ['2','3','5','9']: self.assertIn('/face/lua/digit'+digit+'.png',self.sources(lua))
        g.pageOnPause();g.pageOnResume();self.assertEqual(len(g.paused),2);self.assertEqual(len(g.resumed),2)

if __name__=='__main__': unittest.main()

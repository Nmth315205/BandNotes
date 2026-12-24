# Public reference search follow-up (user requested autonomous retrieval)

An accessible original Band 9 Toolbox binary was retrieved for read-only
inspection from Sucharek233/MB10-Toolbox, orig_decomp/toolbox-561170-6b5468e222.bin.
119708 bytes; SHA-256 f1f83a922aa5de92ad1c110ff37aa71b17d160da3299c2f1ab89be68455fdb31.
Repository README attributes this original Band 9 file to Neux and the modified
version to the repository author. It is retained only in work/, never installed,
executed, or included in BandNotes outputs/source archives.

The reference has no native action-table entries. Its published Lua source was
reviewed; it supplies app hide/unhide/uninstall operations but did not establish
an installed-QuickApp launch call suitable for BandNotes. Do not advertise the
Toolbox file as a working BandNotes launcher.

The public brigealong/miband9-face-packer explicitly rejects btn_/app_ features
and does not supply the missing routing declaration. Other inspected Band 9
watchface projects did not establish this route either. The old BandBBS slot
launcher remains unavailable without login. No file access restrictions were
bypassed, no protected metadata database was decoded, and no firmware or native
memory modifications were attempted.

Sources:
- https://github.com/Sucharek233/MB10-Toolbox
- https://github.com/Sucharek233/MB10-Toolbox/blob/master/orig_decomp/167210065/_lua/lua/main1.lua
- https://github.com/brigealong/miband9-face-packer

Result remains unresolved. No new device build is justified by these references.
A reader implemented inside the face would be a separate product approach,
requiring the user's preference and implementation/device validation.

---

# Device result: v3 native route is zero (not a working launcher)

User tested 1.1.8: Steps opens, BandNotes does not. iPhone sync still opens
the installed reader. Read-only inspection of our own compiled ordinary Gen2
resource tables found the target at (12,205): action 0, app 0. The Steps control
at (12,340): action 0x01330001, app 0. Thus No Errors from the compiler did not
validate the arbitrary package-name declaration. This is a confirmed packaging
failure in v3, not evidence of a touch, crypto or pairing failure.

inspect_actions.py reads bounded plain action/element metadata only, based on:
https://github.com/wsx68696/UnpackMiColorFace/blob/master/Decompiler/FaceV2Decompiler.cs
build_native.py now rejects zero/missing target actions before accepting the
result. Checks against the actual v3 artifact reject its broken target, accept
the user-verified Steps action and reject truncated metadata.

No new IPA is built from this route. The known package-name declaration still
fails the guard. A real QuickApp route is needed before another device build.
A historical reference uses installation-order slots, not arbitrary package
names: https://www.bandbbs.cn/threads/12562/ . Its attachment requires login
(HTTP 403), so it has not been accessed. A legitimately supplied file could be
inspected for action metadata without redistributing its artwork or code.
Its old firmware/reboot behavior does not establish support on 2.3.98.

---

# 1.1.8 native action experiment after WF-02

User verified: 1.1.7 face displays WF-02, reader still opens when syncing
from the same iPhone. Therefore app installation and phone-side launch work;
background shell acceptance does not prove the child command opened a QuickApp.
Do not infer firmware blocking or that am exists from WF-02.

The user also reported subsequent taps seem frozen. V2 suppressed repeat
requests until resume; this is not evidence the first tap was lost.

The new original v3 face has NO Lua widget or shell launcher. It uses EasyFace's
public native image action naming: btn_[com.band11.notes]_RGBA and a separate
btn_[steps]_RGBA control. Native handling replaces the custom one-shot latch.
The compiler accepted standalone target and steps projects for DeviceType 366,
then compiled the combined original face with no errors. This is compile-time
validation only. The action-name documentation predates Band 9 and does NOT
prove full package-name routing on M2345B1 firmware 2.3.98.

ID: 366241228. Version: 65538. Label: BandNotes v3.
This is a temporary launcher panel without a clock; never show a fake time.
Old faces remain installed and the user can long-press to select another.
The iPhone installer keeps the normal iOS bond, exact model guard, pinned
resource digest and original working v8 RPK.

Device check: install 1.1.8 over the app, install bundled face, select v3.
Tap BandNotes. If it does not open, tap BƯỚC CHÂN and report whether Steps opens.
If Steps works but BandNotes does not, native taps are working and this does
not establish a supported QuickApp route. Do not request reset/re-pairing.
No WF-02 or other Lua status is expected on the native v3 face.

Build: python band9-watchface/build_native.py --output <NEW folder> --compiler <Compiler.exe>
Only images and an XML project are supplied to the stock compiler. Historical
Lua scripts/tests stay in this repository as v1/v2 references; their host tests
do not validate the v3 native tap dispatch. Resource integrity and transfer
protocol checks are exercised by the iOS test suite.

References:
- https://github.com/m0tral/EasyFace/wiki/Actions
- https://www.bandbbs.cn/threads/16870/

---

# BandNotes watchface launcher 1.1.7: WF-01 follow-up

The user installed 1.1.6 and tapped the face; the photo shows WF-01.
This proves touch delivery and a failed/unsupported command result, but does
not prove a timeout or missing am command. Do not claim the cause is known.

The v2 face (ID 366241227, version 65537) requests only
`am start com.band11.notes &`. NSH background execution avoids waiting for
completion on the LVGL callback thread when the firmware supports it.
There is no foreground fallback, automatic retry, alternate command, or
change to pairing, firmware, notes, or app privileges. Duplicate taps are
ignored until the face resumes. The new ID preserves the installed old face
and avoids the installer's existing-face short circuit.

Status is set before the launch request. No widgets are touched after an
accepted return, because the page may be destroyed by a successful launch.
Acceptance means only task submission, never proof the reader opened.

- WF-02: request returned true/0, but user still sees the face; launch unverified.
- WF-03: os.execute is unavailable.
- WF-04: Lua command call raised an exception.
- WF-05: exit status 127 / conventional encoded status 32512; command unavailable.
- WF-06: another failure or unrecognized return; not assumed missing command.

Normal iPhone BLE metadata and the working v8 RPK stay unchanged. The iPhone
installer still checks pinned resource digest, exact model, old face retention,
and explicit install confirmation. The user selects the visibly labeled
BandNotes v2 face. Firmware 2.3.98 support remains unverified.

Validation: nine host Lua tests cover fixed background command, no auto-launch,
no post-acceptance widget changes, duplicate suppression, error classes,
non-clickable artwork, time values and pause/resume. Host tests cannot prove
firmware command support. Full iOS checks run in GitHub Actions.

References:
- https://nuttx.apache.org/docs/latest/applications/nsh/nsh.html
- https://nuttx.apache.org/docs/12.2.0/applications/nsh/builtin.html

---

Historical 1.1.6 design (foreground command below is superseded):

# BandNotes Band 9 watchface launcher (iPhone 1.1.6)

The user approved a watchface button as an alternative to a native launcher
icon. Keep the existing iPhone bond and working v8 RPK. No Android companion
mode, re-pairing, factory reset or firmware changes are needed by this design.
The Android BLE experiment failed on the user's M2345B1 / 2.3.98; this build
always uses the previously working iOS companion metadata, even after upgrading
from an enabled 1.1.5 preference.

## What is implemented

- An original 192x490 Lua watchface, EasyFace DeviceType 366, ID `366231226`,
  version `65536`. It displays a clock and one short-tap button.
- The button requests `am start com.band11.notes` using the documented Vela
  Activity Manager shell command. It makes no shell calls at load time, accepts
  no arbitrary command or package input, and writes no files or system state.
- Images render text without depending on firmware font hooks. Long presses
  bubble to the native watchface picker. Dataman subscriptions pause/resume.
- Firmware-specific launch support remains unverified. If the call fails, the
  watchface displays WF-01 rather than trying guessed commands or native hooks.
- The iPhone installs only the bundled face with a matching header and SHA-256,
  only on model M2345B1 with an iOS companion session. It shares the resource
  transfer lock with QuickApp install and note sync.
- Installation uses standard WatchFace 4/4, Mass file type 16 and result 4/5
  (`2` means success). It reads the watchface registry before and after, checks
  the new ID and retention of old IDs, and never sends delete or re-pair commands.
- The old menu-add and Android trial controls are removed from the UI. Existing
  menu backup restoration remains available if a backup exists.

This does not restore a native app-menu icon or prove the physical launcher
works. Acknowledged installation is reported separately from a successful tap.

## Build and validation

Run `band9-watchface/build.py --output <scratch> --compiler <Compiler.exe>` on
Windows with Pillow and Segoe UI. Standard Gen2 metadata fields (ID at 40 and
version at 4) are set for this original face after compilation. No signatures,
firmware or compiler binaries are modified.

Compiler source: https://github.com/m0tral/EasyFace/releases/tag/v4.51

Compiler ZIP SHA-256:
`70d4ee7a6f3595ac6c9a436b55798e5aa229c50542c89d49689a87a74a534d1e`

The output face SHA-256 is pinned in BandNotesWatchface.swift. If rebuilt bytes
change, inspect the new output and update the pin together with the resource.
The compiler itself is not included in this repository.

The Lua event tests use lupa with os.execute replaced before loading production
Lua; no host commands run. Swift tests check protocol layouts, response codes,
resource integrity, metadata validation and RPK transfer compatibility. They do
not emulate the physical Band 9.

## Device check

1. Install iPhone 1.1.6 over the current app with the same signing identity.
2. Keep the watch paired with iPhone. Close Mi Fitness temporarily to free the
   active app connection; use BandNotes' saved-device quick connection.
3. Press Cài mặt đồng hồ có nút mở BandNotes. Wait for the registry confirmation.
4. On the band, long-press the current face and select BandNotes. Short-tap the
   button. Report whether the reader opens or WF-01 appears.
5. Reopen Mi Fitness and repeat the tap. Check after disconnect/reconnect and
   after reboot. These persistence cases are not yet verified.
6. To remove the visual change, select another watchface using the system
   picker. Never reset or re-pair just to test this feature.

## References

- Band 9 Lua layout and event example:
  https://github.com/m0tral/MiWatchLuaWatchfaces/tree/master/MiBand9
- Community Vela Activity Manager command reference:
  https://github.com/FangAiden/Vela_Application_Documentation/blob/main/docs-shell/runtimes-and-media.md
- WatchFace wire definitions:
  https://github.com/AstralSightStudios/AstroBox-NG-Module-Pb/blob/main/protos/xiaomi/wear_watch_face.proto
- Prior Band 9 iOS watchface-launcher report (older firmware, not validation of
  this build): https://www.bandbbs.cn/threads/12213/

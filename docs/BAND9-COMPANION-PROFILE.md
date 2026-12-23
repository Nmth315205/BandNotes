# Band 9 menu compatibility trial (iPhone 1.1.5)

On M2345B1 firmware 2.3.98, the user confirmed that the unchanged v8 RPK
appears after an AstroBox Windows install. Pairing back to iPhone hides its
menu entry while the note reader still launches and syncs. Adding its package
to System 2/30 was not retained; readback confirmed restoration of the old menu.

The previous iPhone build always encoded CompanionDevice.device_type=1 (iOS).
AstroBox uses Android (0) on SPP and supports selecting that type on BLE.
This is evidence for a companion-profile experiment, not proof of the firmware's
menu policy. The native launcher menu may also omit third-party entries.

References for the protocol field (no AstroBox implementation copied):

- https://github.com/AstralSightStudios/AstroBox-NG-Module-Pb/blob/main/protos/xiaomi/wear_account.proto
- https://github.com/AstralSightStudios/AstroBox-NG-Module-Core/blob/main/src/device/xiaomi/components/auth.rs

The new option is off by default and stored per CoreBluetooth peripheral UUID.
It changes only the companion type in the existing device-info payload. AuthKey,
proof verification, session key derivation, encryption, transfer, RPK, note reader
and note storage are unchanged. Changing the option requires disconnection so it
cannot silently change an active session. Manual and automatic reconnections
both read the same saved preference inside the BLE manager.

## Device validation still required

1. Keep the existing iPhone pairing. Do not select Connect new phone or reset.
2. Force-quit Mi Fitness, open BandNotes, press Ngắt if connected.
3. Enable Tương thích menu Band 9 (thử nghiệm), then Kết nối nhanh.
4. Confirm the status shows Tương thích Android (Band 9), check the physical
   app menu without pressing the old menu-write button, and sync a note.
5. Disconnect and reconnect using BandNotes, then reopen BandNotes and repeat
   to check preference persistence and visible menu behavior.
6. Separately check what happens when Mi Fitness reconnects. It can report the
   iOS profile again; this app cannot guarantee persistence across its sessions.
7. Check iPhone notifications. Return to iOS by disconnecting, turning off the
   option, and reconnecting if native notification behavior changes.

No UI message treats an authentication success or menu readback as proof that
the physical icon is visible. If the option fails, share the menu report; it now
includes the active companion type and profile-selection log without AuthKey.

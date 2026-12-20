# Samsung Odyssey Neo G9

Switch a 57-inch Samsung Odyssey Neo G9 (G95NC) between two 4K Mac displays and one full-width Windows desktop. Run **Work** or **Game** on either computer. Each command talks to the monitor over the video cable using DDC/CI, then exits.

| Shortcut | Left half | Right half |
| --- | --- | --- |
| **Work** | Mac on HDMI 2, 3840 × 2160 | Mac on HDMI 3, 3840 × 2160 |
| **Game** | Windows on DisplayPort | Same picture across both halves, 7680 × 2160 |

The port assignments are fixed. The commands change the G9's layout and sources. Your computer sets resolution, scaling and refresh rate. Keyboard, mouse and USB routing are separate.

## Before the first switch

1. Connect the Mac to HDMI 2 and HDMI 3 through a dock that passes DDC/CI. Connect the PC to DisplayPort. Use one G95NC.
2. In the monitor menu, set Picture-by-Picture (PBP) to **50/50** once. Choose HDMI 2 on the left and HDMI 3 on the right. Check that the Mac sees two separate displays.
3. Start with both computers awake. Run the read-only check below on the computer that will send the command. Let each switch finish before trying another. A few seconds of blank screen is normal.

## macOS

Build locally on Apple silicon with Xcode Command Line Tools. The deployment target is macOS 13.

```sh
git clone https://github.com/weilinear/detox.git
cd detox/samsung_g9
./macos/build.sh
./macos/build/g9 status
```

Open **G9 Game.app** or **G9 Work.app** in `macos/build/`. Both are self-contained and ad hoc signed. You can move them to Applications and drag them to the Dock. To switch while the PC is on screen, create two Mac shortcuts with **Open App** and assign keys such as Control–Option–W and Control–Option–G. The keyboard must still reach the Mac.

The same actions are available in Terminal.

```sh
./macos/build/g9 diagnose   # read-only status samples
./macos/build/g9 game       # exit PBP and select DisplayPort
./macos/build/g9 work       # restore both Mac inputs
```

The Mac checks the display identity, validates replies and waits for two matching readings. It uses private macOS IOAVService functions that may change with an OS update.

## Windows

1. Keep the four files in [windows/](windows/) together. Download `winddcutil.exe` from [the author's dist folder](https://github.com/scottaxcell/winddcutil/tree/main/dist) and put it beside them.
2. Run **Check G9.cmd**. This reads the monitor. If multiple displays appear, identify the G9 and edit `set "monitorID="` near the top of that file, for example `set "monitorID=2"`. Run the check again. Verify the display yourself, especially after changing cables or drivers.
3. Run **Game.cmd** or **Work.cmd**. For hotkeys, create desktop shortcuts and set **Properties → Shortcut key** on each. Try Ctrl+Alt+G and Ctrl+Alt+W with Windows unlocked.

Already using the first Windows scripts? Replace **Check G9.cmd** and recheck the display ID. The existing launchers and shortcuts can stay.

**DP only.cmd** is a manual fallback. It bypasses the PBP status check and selects DisplayPort directly. Use it only after verifying the monitor ID and turning off PBP yourself.

## Why Work checks both halves

Enabling PBP can leave the PC on one side. In the two-way layout, a read of Samsung's `0xE3` reports both inputs. A write changes one pane. For example, reading `0x0102` means the Mac fills both halves, while writing that value assigns HDMI 3 to the right.

| Read of `0xE3` | Left | Right | Next step |
| --- | --- | --- | --- |
| 4096 (`0x1000`) | DP | HDMI 1 | Set the right pane first, then read again |
| 4098 (`0x1002`) | DP | HDMI 3 | Set the left pane to HDMI 2 |
| 272 (`0x0110`) | HDMI 2 | DP | Set the right pane to HDMI 3 |
| 258 (`0x0102`) | HDMI 2 | HDMI 3 | Done |

Windows keeps DisplayPort connected until the last command when possible. Losing DP can also end its control connection, so check the final picture. Run Work again if one pane still shows the PC. If the HDMI inputs are reversed, swap them in the monitor menu once.

## What has worked here

The Mac completed Work → Game → Work on an M3 MacBook Air through a Cable Matters 107044 dock with both computers awake and firmware `M-C9557GGPA-1009.2`. Windows switched to full-screen DP. The original Windows return path produced DP + HDMI 1. The revised script handles that case in simulation and still needs a full return test on the PC.

The Mac utility runs independently of Windows. Whether the G9 will still answer over HDMI after a PC shutdown or monitor sleep is unverified. Switch to Work before shutdown when possible. If controls stop responding, wake the monitor, select HDMI 2 manually and retry Work. If the read-only check fails, check the cables, dock and [firmware reports](https://github.com/rockowitz/ddcutil/issues/397) before attempting a switch.

## Tests and references

From `detox/samsung_g9`, run `./tests/mac.sh` on an Apple silicon Mac or `powershell.exe -NoProfile -File .\tests\windows.ps1` in Windows PowerShell 5.1. The Mac tests parse sample replies and check pane transitions. The Windows tests run the actual batch files against a simulated monitor in a temporary directory. Neither test changes a display.

Thanks to [g95nc-control](https://github.com/obezuk/g95nc-control/blob/main/monitor.py) for the two-pane mappings, [g95nc-ddc](https://github.com/mwd102/g95nc-ddc/blob/main/docs/protocol.md) for the layout commands, [m1ddc](https://github.com/waydabber/m1ddc) and [monctl](https://github.com/bacnh85/monctl) for Apple silicon DDC examples, and [winddcutil](https://github.com/scottaxcell/winddcutil) for the Windows command-line interface.

# ChatSmithing v1.06.001 — game checks

After installation, use `/reload` and confirm `/cs status` reports 1.06.001.

1. Observe a Global message containing an achievement link with ordinary text before and after it. The ordinary text should keep the channel color; the achievement should keep its gold link color. Check an item link too, including clicking and hovering it.
2. Put messages in two or more tabs. Hold Ctrl+Shift and left-click Clear. All current tabs, including hidden ones, should be empty and their unread counts reset. New messages can arrive immediately afterward. Plain Clear still clears the active tab. Ctrl-dragging Clear, including with Shift held, must not clear messages on release.
3. Play with the same add-ons and settings in the same busy area. Check responsiveness during incoming chat and during resizing. This build reduces measured fallback work; no in-game FPS result is claimed.

If stalls persist, `/cs renderprobe off` temporarily disables rendered-color sampling; compare in the same conditions, then `/cs renderprobe on` restores it. Sampling is a fallback for some otherwise unavailable colors. `/cs colordebug off` stops color-debug recording if still enabled. These are existing options and the installer does not toggle them.

Only if further diagnosis is needed, capture a short comparable logger session with per-add-on CPU profiling enabled, then turn profiling off. The supplied session had profiling off, so it cannot attribute stalls. Native rendering, real mouse hit testing, FPS, protected execution/taint, and combined add-on/server behavior require these client checks.

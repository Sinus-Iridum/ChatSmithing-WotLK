# ChatSmithing v1.06.001 — findings

## Confirmed color defect

`GetEventRenderHex` used the first colored segment as the message color even when that segment was inside an achievement hyperlink. The supplied Global example consequently made the entire LFM message yellow. The repair uses the existing body-markup reader that excludes opaque hyperlinks. Formatting restores the message color after a link reset while preserving the link and original message. Tests cover achievement/item/spell/quest/player links, real body colors, and later native/Prat capture.

## Confirmed Clear defect

`BindControlDrag` suppressed every Ctrl-left mouse press before the Clear callback could inspect Shift. The earlier check invoked the click callback directly and missed that mouse-down path. Ctrl+Shift+Clear now passes through; an actual drag still suppresses a click on release. The regression checks now include mouse-down, mouse-up and click, plus Ctrl-only and Ctrl+Shift drag behavior.

## Measured performance hotspot

The personal SavedVariables were parsed as inert data, never executed or written. At inspection, rendered-color probing and color debugging were enabled, and an atlas rail family was selected. The probe loop normalized queued text and up to 128 recent records on every update while waiting for retries; when due, each probe separately scanned the chat frame's FontStrings. That implementation predates v1.06.000, so this evidence does not establish that it alone explains a new slowdown after that update.

The maintenance path returns before text cleanup while waiting, caches normalized record keys, shares a frame snapshot within a pass, and attempts at most four probes per pass. Five retries and source-color precedence are retained. Atlas rail refresh also avoids rebuilding hidden legacy shapes.

The reproducible isolated benchmark uses 128 recent records, 40 queued probes and 300 synthetic FontStrings. Across 60 waiting passes, string-substitution calls fall from 112,320 to zero. In the next due pass, frame region enumerations fall from 40 to one and text reads from 12,000 to 300. The candidate attempts four probes that pass while the baseline attempts 40; these figures show bounded per-pass work and shared scans, not equal-throughput timing or a measured game FPS improvement. See hotpath-benchmark.json in the local development workspace for the raw counts.

## What the logger can establish

The supplied An Ultra Logger v1.05.001 report records long stalls, including approximately 1.99, 7.96, 1.93, 1.34 and 3.42 seconds. Script profiling was off throughout; deep per-add-on memory data was also unavailable. Nearby add-on loading and world-map activity do not establish causation, and some timing anchors are uncertain. The report cannot attribute the stalls to ChatSmithing or another specific add-on. Whole-client Lua heap figures are not ChatSmithing's memory usage.

This patch removes definite avoidable work in ChatSmithing. The share of the reported in-game slowdown remains unmeasured. A comparable client session is required to confirm the practical improvement and identify any remaining source.

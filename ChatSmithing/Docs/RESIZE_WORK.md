# Configuration and resize operation checks — v1.04.000

All measurements below are isolated Lua/UI-model operations, not game FPS or rendering measurements.

- Warm up all 34 pages with representative items; revisit all pages three times: zero additional frame allocations.
- Move the font-size preview slider 120 times: zero chat-history clears and no saved font-size change before release.
- Send 100 search-change events before the debounce: one results rebuild.
- Resize 120 times at modeled 60 Hz, 1000 retained messages and three views: Live follows all 120 geometry updates, with zero history clears/replays while held. On release mode clips frozen content throughout all 120 updates. Each mode refreshes three views once at completion (3 clears / 3000 message adds), retaining all messages.
- The prior v1.03.003 resize behavior is retained. Native text wrapping, actual font metrics, secure state and the combined add-on collection need game testing.

Exact source hashes and model CPU timings are in config-benchmark.json and resize-benchmark.json in the development workspace. Virtualized lists retain a bounded visible button pool; media listing is bounded at 1000 entries.

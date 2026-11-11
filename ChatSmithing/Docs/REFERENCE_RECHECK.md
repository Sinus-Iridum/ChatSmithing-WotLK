# Reference feature recheck - v1.04.000

All 10 archives revalidated: 2509 files, with original hashes and ZIP CRCs intact. 248 owned sources were read/indexed for configuration and feature declarations. This is a targeted semantic review, not proof of complete parity.

| Reference | Role retained | Rechecked implementation / remaining difference |
| --- | --- | --- |
| Prat / Chatter / both BasicChatMods | Chat behavior and presentation | Rechecked every owned chat module in the supplied versions. Added independent/custom player brackets, custom bracket/name/unknown colors, stable random colors, names in body text, own-name brackets, difficulty levels, known raid markers and custom-input name completion. Native player/item payloads remain opaque. |
| WIM 3.3.7 | Whisper coexistence | Namespace bridge, focus and native input remain. WIM retains its own windows, offline-message protocol, animations, histories, skins, filters and cross-client negotiations. They are not silently claimed as ChatSmithing features. |
| WeakAuras WotLK 4.0.0 | Settings/editor organization and component patterns | Searchable categories, reusable controls, scrollable editors, independent settings palette and data-only import. No aura/trigger runtime was requested. |
| ElvUI 6.09 | Configuration/layout and chat design | Shared appearance, chat layouts, panels, fonts, native bubble styling. No action-bar/unit-frame/full-UI replacement was requested. |
| Skinner | Consistent shared styling | Typed settings controls and visible slider tracks, copy-window palette. No global reskin of every other add-on. |
| kgPanels | Declarative artwork | Anchored artwork panels; arbitrary executable panel scripts are not imported. |
| Elephant 2.9.6-beta | Persistent chat archive | Default-off per-character category/channel archives, session headers, per-log enable, search, text/BBCode copy, clearing/deleting, exclusions/catchers, bounded storage, opt-in whispers and rendered combat text. Uses current capture results, including late native colors, instead of a second event formatter. |

## Exact differences still tracked

- The modern Prat/BCM versions also contain Retail-only newcomer/community and current-client features. They cannot be represented as original 30300 features. Battle.net/RealID is different: it exists in original 3.3.5a; guarded original-event formatting is now included. Actual service availability is server-dependent.
- Player completion is for custom input; native Blizzard/WIM input keeps its existing completion and protected handlers. Known levels/icons use client-visible units/rosters. No automatic /who network polling or copied persistent player database.
- Name presentation updates retained event-owned conversation/NPC lines. Opaque arbitrary add-on print strings and rewritten filter output are retained as supplied. Body-name highlighting is explicit and off by default.
- Elephant has its own Ace2/FuBar/minimap UI, reset dialogs, copy-window behavior and item-site BBCode links. ChatSmithing uses its archive viewer/settings and existing LDB launcher, bounded whole-log copies, line-color BBCode and native hyperlinks. It does not copy Ace2, the Elephant UI/assets, or add an unrelated combat parser.
- Native rendered AddMessage output is observed, including add-on post-processing. Native message filters are not executed a second time. Raw event fallback remains independent of frame-specific native routing/filter suppression; this is documented as an integration limit, not claimed solved by event registration.
- Native non-chat informational events (level-up, /played, guild MOTD and similar) are covered through rendered AddMessage observation. Binary add-on packets remain separately opt-in diagnostics. The exact live server/add-on collection still needs game acceptance.

## Per-archive revalidation

| Archive | Files | CRC / preserved hashes |
| --- | ---: | --- |
| WIM-3.3.7.zip | 184 | Passed / matched |
| WeakAuras-WotLK-4.0.0.zip | 665 | Passed / matched |
| Skinner-b3.12340.16.zip | 515 | Passed / matched |
| kgPanels-1.5.4.3.zip | 114 | Passed / matched |
| Prat-3.0-3.9.100.zip | 202 | Passed / matched |
| ElvUI-6.09.zip | 608 | Passed / matched |
| Chatter-v1.2.11.zip | 116 | Passed / matched |
| BasicChatMods-v12.0.5.zip | 48 | Passed / matched |
| BasicChatMods-v4.04.zip | 14 | Passed / matched |
| Elephant-2.9.6-beta.zip | 43 | Passed / matched |

Full machine-readable option/function/name-format inventory: `reference-audit.json` in the workspace. No reference source or third-party libraries are shipped in the candidate.

The v1.04.000 feature rescan additionally reread the 100-file installed baseline and recovered request export, compared the named media/sound/editor gaps with current implementations, and mapped the complete configuration surface. See FEATURE_RESCAN.md and PAGE_PLAN.md.

# New reference comparison — v1.05.000

All five supplied archives were read and CRC/hash verified: 237 files. Feature entry points, settings and chat integration were inspected for the current request; this is not a blanket semantic audit of every bundled third-party library. Reference source remains outside the release and is never executed as an add-on by the verification scripts.

| Reference | Fundamental purpose found | ChatSmithing adaptation |
|---|---|---|
| AutoFlood 1.1 | Repeated text to a selected chat destination at a configurable interval, with start/stop controls. | Named schedules, destinations/intervals/limits, explicit session Start, Stop/Stop all, joined-channel lookup, optional immediate start, templates and outbound-filter checks. Off by default. |
| STFU Chat Filter | Hide opposing-faction main-language Say/Yell in sanctuaries; retain awareness outside them. | Optional sanctuary/language predicate shared by native and custom intake. No speech-bubble changes. Off by default. |
| AutoInvite | Keywords on chosen sources; eligibility/guild/blacklist checks; invitations, raid conversion, capacity limits, queued players, friend/guild batching and announcements. | Optional keyword modes/source/channel/guild/blacklist/capacity/cooldown controls, session waiting queue, manual/optional automatic processing, conversion completion, online friend/guild queuing and optional replies. Timed-message {invite} supports announcements. Off by default. |
| Peace 40300-R1 | Authorize whispers from friends/guild/group/manual lists and people whispered first; explicit ignores; hold blocked whispers, counts, optional notices/sounds/replies. | Independently written access-policy engine and UI with exact allow/block maps, live social checks, session contacts/held text, counters, optional cooled-down notices/sounds/replies and GM/DEV allowance. No Peace code copied. Off by default. |
| Prat 3.9.113-2 | Custom inbound/outbound patterns, channel scopes, rewriting, blocking, highlights, sound/secondary output, plus normalized repeated-message filtering and a trained classifier. | Existing custom rules cover direction, plain/word/exact/start/end/Lua-pattern matches, author/channel/categories, block/rewrite/marks/sounds/popups/Custom/stash. This update adds exact-event/negative predicates, normalized duplicates and a bounded original trainable classifier. |

## Prat comparison

ChatSmithing's rules and integrated views are broad, but there is no universal 'better' ranking. Prat supports executable Lua replacement snippets and external LibSink output destinations; those are not implemented here. ChatSmithing uses data-only replacements, its own popup/Custom/stash/archive destinations and explicit local training. Its per-rule sound/mark choices still share existing master/palette settings rather than duplicating every Prat per-pattern option. A classifier's quality depends on training examples; passing model tests does not establish stronger spam detection on real traffic.

The supplied modern Prat build also contains APIs for newer clients. Those calls were not transplanted into Interface 30300. Existing font/media, URL, timestamp, player-label and other compatible ChatSmithing features remain; no whole-library or unrelated engine parity is claimed.

## Original client and combat API

The original native panel provides message categories/colors/class names and joined channels, plus combat filter management and Sources/Types/Colors/Formatting/Settings. ChatSmithing adds independent per-tab category controls and opens the full native panel for the actual native frame. This follows the preserved original [30300 ChatConfigFrame source](https://github.com/wowgaming/3.3.5-interface-files/blob/main/ChatConfigFrame.lua) and [panel definition](https://github.com/wowgaming/3.3.5-interface-files/blob/main/ChatConfigFrame.xml).

The legacy combat-feed recovery principle is resetting the client's native buffer after activity without combat-log events; see the [legacy CombatLogFix implementation](https://github.com/Schaka/CombatLogFix/blob/master/CombatLogFix.lua). The new detector is independently written around player damage activity, a configurable observation window, cooldown and optional combat-end deferral. It does not prove immunity to every engine/server log failure. It preserves ChatSmithing's records and does not replace the native formatter/filter pipeline. The successful `IsCombatLog(frame) == false` result remains authoritative for a repurposed ChatFrame2.

The writing assistant can inspect either focused editbox; automatic correction/capitalization/substitution remains on ChatSmithing's custom send path. Native protected-command and Enter handlers retain their ownership.

# Chat interaction audit — ChatSmithing v1.07.000

Both supplied ZIPs passed CRC and path checks. Read-only source intake covered 12,825 Lua/XML/TOC files from AddOns.zip (428 top-level add-on folders, 438 TOCs) and 932 from DBM-Warmane-main.zip (36 folders/TOCs). Neither archive nor another add-on was modified. No archived Lua was executed. The AddOns archive contains Prat 3.4.4, DBM 10.1.13_alpha and an older ChatSmithing 1.03.000; current development starts from verified installed CS 1.06.001, not that historical embedded copy.

- addons: SHA-256 d765ce6e47c3f32d0dc2cd7397b9e20f59b658a8f47b3006f485fa155908a55e
- dbm: SHA-256 96d590cb6a3ac06004110ec32a7e11285e016dfbe72b7c2586036b4e51ab8156

The accompanying CSV inventories every top-level add-on folder in each archive, with non-library candidate-line counts. A match is an investigation lead, not proof of a fault. Libraries were read and included in the raw development inventory, but omitted from per-addon CSV counts to reduce duplicated library noise. Conditional modules, comments, other-client code, unused files, dynamically aliased calls and settings-dependent branches limit static certainty. This is a broad source audit, not execution of 464 add-ons or a live raid test.

## Confirmed DBM contracts and implemented adapter

DBM-Core/modules/Hyperlinks.lua hooks OnHyperlinkClick on native frames. Its garrmission:DBM links do not pass through CS's ordinary SetItemRef delegation to those hooks. The new CS adapter handles cancel, confirmed timer-ignore, update/news and shared-note actions via DBM/DBT public methods. Invalid/missing actions fail without attempting an item tooltip. Shift insertion and ordinary item/spell/player/URL links retain their CS/native handling. The adapter is independently implemented; DBM source/UI code was not copied or executed.

DBM-Core/DBM-Core.lua defines outgoing protocol-whisper filters, incoming status/protocol suppression while DBM is in combat, and optional *** raid-warning/party spam suppression. Raw CS routing previously bypassed those native filters. CS now reads DBM options and its InCombat public method to follow these specific display policies without running DBM's filters or event handler again. Its network traffic, bars, sounds, boss-emote UI, encounters and warning engine remain owned by DBM. Direct AddMessage output to the chosen ordinary native chat frame remains captured with source RGB; the actual combat-log frame retains its existing policy.

CS contextual auto replies defer to DBM's enabled encounter auto responder. Held-whisper blocker replies retain the user's explicit policy; running multiple independent blockers/responders can still cause multiple responses. DBM chat integration defaults on when DBM is available and has an opt-out under Integration & settings > Blizzard & add-ons. Its checks run only on relevant chat/link events; no new polling/scanning loop is added.

The adapter passed mock contract tests, including the selected nondefault output frame, suppression toggles, no network interception, one cancel action, confirmation/cancel, note/update links and contextual reply precedence. This does not certify a particular raid/server or every older/newer DBM fork. The separate DBM source comparison is recorded in the local development evidence.

## Other concrete limits

| Add-on / family | Finding | Current result |
| --- | --- | --- |
| Ouro_Loot | lootgui.lua hooks DEFAULT_CHAT_FRAME for OuroRaid:openloot/help/bcaston/waferthin; some behavior uses private local state. | Confirmed remaining custom-link gap in CS. Ordinary prints remain observable. No speculative broadcast/private-state adapter was added. |
| TriviaBot | TriviaBot.lua replaces the native message handler and hides !tb incoming/[TB] outgoing whispers when Show_Whispers is false. | Confirmed raw-fallback visibility difference. Reproduce with a consenting game partner if this module is used. |
| Peace | Its native whisper filter sends replies, stores blocked messages and can print notifications. | Independent privacy policy; replaying filters could duplicate actions. CS guard does not import Peace's private lists. |
| WIM | LibChatHandler delegates/delays whisper delivery and WIM owns separate message windows. | Existing coexistence retained; WIM + CS guard must be checked in the client. CS holding a message does not prove all independent add-on event consumers held it. |
| STFU_Chat_Filter, Broker_AFK, other native filters | Native suppression/private state is not automatically part of raw CS event capture. | Review needed; use CS's equivalent independent settings deliberately. CSV identifies filter candidates. |
| Prat/Editbox, Misspelled, UnlimitedChatMessage, KPack, Leatrix | Native editbox hooks, formatting, completion and splitting do not all operate on custom editboxes. | Native protected send/Enter path remains unchanged. Choose owners for overlapping input/split features. |
| UnderAchiever | Wraps global SendChatMessage and attaches native OnChar processing. | CS continues through the global send API. Native OnChar decoration does not automatically apply to custom CS input. |
| Recount/Skada/Details, RSA, report/loot/utility add-ons | Ordinary reports use shared chat/output paths; many use standard SetItemRef hooks. | No specific universal CS conflict established. Standard message/native-link paths retained; individual custom/private handlers remain subject to the CSV limits. |
| SausageAutomsg and independent timed/auto-invite tools | Their own schedules and senders continue independently. | CS Stop Timed Messages stops CS schedules only. |

Binary CHAT_MSG_ADDON packets are not normal chat; CS does not consume or alter them. The optional packet-display diagnostic remains off by default. Hooking or rerunning every foreign native filter would be unsafe for correctness: some do work beyond returning a display decision. No blanket filter replay, global input rewrite, addon disabling or foreign source patch was introduced.

## Client acceptance

With DBM enabled, check a timer cancel/ignore control, ordinary DBM print/color, an encounter auto-response and the chosen spam toggles. Confirm boss bars, warnings/sounds and normal party/raid chat still behave. Test WIM alongside CS Whisper Access if used. Any specific OuroRaid/TriviaBot issue remains listed above, not silently classified as compatible. Actual client interaction, network delivery, protected execution/taint, all settings combinations and game FPS remain unverified by tools.

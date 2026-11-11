# v1.05.000 API update

Original 3.3.5a /30300 /Lua5.1. New policies use original ChatFrame_AddMessageEventFilter signatures; passing callbacks return no replacement arguments. The same cached policy governs custom event intake before updating the whisper reply target. Native event/formatter functions are not run a second time. Optional automation uses original SendChatMessage/InviteUnit/ConvertToRaid, joined channel and social/roster APIs. Timers are dormant without active work. CLEU/UNIT_COMBAT monitor registration follows the optional recovery setting.

Full native configuration is opened using CURRENT_CHAT_FRAME_ID and ShowUIPanel(ChatConfigFrame); a temporary foreground layer restores on hide. Combat selection resolves the actual native combat source. No C_ChatInfo, C_Timer, CombatLogGetCurrentEventInfo or Retail/modern-secret APIs were introduced. All new sources load in Lua5.1. Data-only profile validation covers maps, ranges, classifier counts, schedules and tab/icon enums.

See REFERENCE_COMPARISON_v1.05.000.md for primary sources and the distinction between the combat-feed stall and ChatFrame2 identification. Actual client rendering, native font metrics, focus/protected execution/taint and native/server recovery acceptance remain untested in game.

--- Earlier verified API context ---

# v1.04.000 API and validation update

The configuration GUI uses original 30300 Frame/ScrollFrame/Button/Slider/EditBox/FontString APIs, original named PlaySound/PlaySoundFile, GetCursorPosition/effective scale and optional compatible LibSharedMedia. No reference Lua/library is executed or copied into the release. No Retail C_ChatInfo/C_ChatBubbles, sound IDs, modern key-propagation API or replacement secure chat sender is introduced. The underlying original 58-event adapters and 39 native-formatter comparisons remain in force.

Media lookup has built-in fallback, case-insensitive file identity, late registration and bounded visible widgets. Invalid fonts are cached as unavailable for rendering without rewriting saved paths. New channel sounds are opt-in, skip restored/plain/NPC records, deduplicate shared routed records and apply cooldown per direction/category. Named channel overrides use normalized names. New media maps validate types/lengths/counts during profile import.

The new editor adapts existing descriptors/getters/setters and saved paths. There is an explicit placement for all 450 inventoried old descriptor variants and a complete new page plan. Global native input/scale/profile restrictions during combat remain. New entry editors mutate drafts until explicit apply. Undo stores supported setting values in memory, is profile-scoped and never restores whole message/archive/session databases. Imports remain inert data.

Partial-value refresh retains focused edits. Slider previews avoid DB/history changes until release; search and settings-resize requests coalesce. Virtual item/media lists reuse bounded visible rows. The native ScrollFrame owns clipping; layout-review images are a separate model rendering and cannot certify actual client text metrics. Six personal settings snapshots are parsed as inert tables and checked for old-value preservation and full startup.

## Preserved prior API evidence and boundaries

# Original 3.3.5a chat API review

Sources: unmodified original Interface 30300 FrameXML in the wowgaming/3.3.5-interface-files mirror, including ChatFrame.lua/xml, FloatingChatFrame.lua/xml, ChatConfigFrame.lua, UIErrorsFrame.lua, UIPanelTemplates.lua/xml, GlobalStrings.lua, BNet.lua, ItemRef.lua and FrameXML.toc. File URLs and SHA-256 hashes are preserved in the workspace client-source manifest.

- Native chat catalog: all 58 CHAT_MSG events in ChatTypeGroup are registered or guarded in the candidate. Additional server aliases and runtime ChatTypeGroup chat events are guarded; binary CHAT_MSG_ADDON is deliberately separate, opt-in diagnostic traffic.
- Native formatting comparisons: the unmodified ChatFrame_MessageEventHandler is run only in an isolated test model, never in the add-on. Cases cover NPC templates, NPC speech/languages, boss messages, system/combat text, ignored/filter/restriction/AFK/DND status, channel notice/list/join/leave formats, BN whispers/conversations/toasts and empty BN broadcasts. WoW's localized positional format specifiers are modeled. The candidate uses the client's format function for those strings.
- Runtime formatting does not invoke Blizzard's handler twice. That handler also evaluates chat filters, mutates channel lists and last-tell state, plays sounds and flashes tabs. These are not formatting helpers.
- Direct native AddMessage output remains the evidence for add-on prints and final RGB/inline colors. Event occurrences and queued native output are reconciled; raw NPC templates are completed before matching. Repeated identical events remain separate occurrences.
- Native non-CHAT_MSG information (guild MOTD, time played, level-up, skill/talent notices and similar) is observed through rendered AddMessage output. The candidate does not register a second parallel level-up/combat event renderer.
- UI_INFO_MESSAGE / UI_ERROR_MESSAGE use the original client's text-first signature. SYSMSG is an overlay event, not automatically duplicated into the transcript unless another add-on prints it there.
- IsCombatLog(frame) is authoritative when it succeeds. A false result for ChatFrame2 is preserved; frame index is only a fallback for a missing/failing classifier.
- Player and BNplayer links are different identities. NPC speakers have no player link. Known player payloads retain the actual player/realm; BN payloads delegate to SetItemRef. Channel links, item/spell/quest/achievement/trade/enchant links and modifier insertion use the native delegation path.
- Native protected commands, Enter/send handlers, editbox parent and WIM ownership remain with their existing owners. Docking changes points/appearance and tracks scale; restoration keeps the saved parent/points/insets/scale. New scale changes using native input are blocked during combat.
- Archive persistence is outside exported profiles, optional and bounded. Normal/BN private event types are excluded unless explicitly enabled. Arbitrary add-on print text cannot reliably reveal whether its author embedded a private conversation.

## Boundaries requiring game acceptance

This is coverage of the original client catalog and modeled paths, not a promise that every server extension or add-on interception can be inferred. The raw event fallback remains independent of Blizzard's per-frame native filters/private/exclusion lists; the add-on observes their rendered results without executing filters a second time. Some custom filters may therefore need ChatSmithing's own routing/filter controls. Native game rendering, secure/taint state, frame focus, server payloads, actual BN service availability, glyph metrics and combinations of installed add-ons require in-game testing. Modern C_ChatInfo, Retail communities/newcomer systems and C_ChatBubbles are not substituted for original APIs.

Primary source: [original ChatFrame.lua](https://github.com/wowgaming/3.3.5-interface-files/blob/main/ChatFrame.lua), [FloatingChatFrame.lua](https://github.com/wowgaming/3.3.5-interface-files/blob/main/FloatingChatFrame.lua), [UIErrorsFrame.lua](https://github.com/wowgaming/3.3.5-interface-files/blob/main/UIErrorsFrame.lua), [ItemRef.lua](https://github.com/wowgaming/3.3.5-interface-files/blob/main/ItemRef.lua).


## v1.03.002 additions

- IsMouseButtonDown/GetMouseFocus/GetCursorPosition are present in the original client UI source. Resize geometry is coalesced; history rebuilds are deferred while a drag is active. Transient menus use original mouse APIs, UISpecialFrames and existing editbox Escape scripts without taking keyboard ownership.
- The complete original emote token map and native speech list come from ChatFrame.lua. Client EMOTE<n>_TOKEN / localized EMOTE<n>_CMD1 globals are discovered at runtime; fallback data contains 247 distinct non-UNUSED tokens and the native voice list contains 22. The menu uses bounded pages. Known language names come from GetNumLanguages/GetLanguageByIndex; native LanguageMenu_Click assigns editBox.language, and custom sends/queued chunks now use the selected known language as SendChatMessage's third argument.
- Combat.lua observes rendered output only from the authoritative native combat classifier. Native preset selection calls Blizzard_CombatLog_QuickButton_OnClick; configuration selects the native frame ID and opens ChatConfigFrame via ShowUIPanel. Native frames are never moved or reparented by the combat view. The view shares native combat filter decisions and keeps a separately bounded session buffer. Profile exports include its settings, not its message buffer.
- The independent server-notice filter excludes player-channel event categories and changes display visibility without deleting buffered records. Green direct add-on prints can match; explicit phrases/exceptions allow narrower selection. Main/pane/search/Copy chat honor this setting.
- Four personal SavedVariables snapshots are parsed as inert tables, checked for preservation of existing values and fully initialized in the isolated UI model. No SavedVariables file is executed or written.

Primary combat source: [original Blizzard_CombatLog.lua](https://github.com/wowgaming/3.3.5-interface-files/blob/main/Blizzard_CombatLog/Blizzard_CombatLog.lua). Original language/emote source: [ChatFrame.lua](https://github.com/wowgaming/3.3.5-interface-files/blob/main/ChatFrame.lua). All 39 original-handler formatting comparisons and the 58-event catalog coverage remain in force.

Validation: 304/304 isolated Lua 5.1 regression checks, four preserved inert settings fixtures plus their full-startup checks, 39/39 original 30300 formatter comparisons, all 58 catalog chat events, 16 loaded Lua files, TOC/XML/ZIP CRC/hash checks. Actual in-game acceptance remains pending.

## v1.03.003 layout corrections

Live mode retains native two-point ScrollingMessageFrame anchors so the original client owns wrapping and visible-line drawing as dimensions change. It does not replay buffered messages per pixel. The release-only option uses original ScrollFrame/SetScrollChild clipping and restores the original parents/anchors at completion. Geometry requests coalesce within one UI frame; changes are no longer delayed by a 0.12-second layout timer. Existing native/protected editbox ownership is unchanged.

Five independent toolbar orders coexist with inert legacy Top/header settings. Center occupancy suppresses title presentation without rewriting its saved preference. The full emote menu scales as a complete grid; parent-space positioning accounts for both menu scale and the anchor's effective scale. Optional pages retain the original catalog and click actions. All five inert personal settings snapshots preserve existing values and fully initialize.

The resize benchmark records native-anchor contract changes and message operations in an isolated Lua model. It does not implement the game's renderer, text wrapping CPU work, secure execution, or actual FPS.

Validation for v1.03.003: 326/326 isolated Lua 5.1 regression checks, five preserved inert settings fixtures plus their full-startup checks, 39/39 original 30300 formatter comparisons, all 58 catalog chat events, 16 loaded Lua files, TOC/XML/ZIP CRC/hash checks. Actual in-game acceptance remains pending.

Validation for v1.04.000: 370/370 isolated Lua 5.1 checks; six inert settings fixtures preserve existing values and fully initialize; 21 TOC-loaded Lua files; 39/39 original 30300 formatter comparisons and all 58 catalog events. TOC/XML/ZIP CRC/path/hash checks pass. Standalone luac is unavailable; Lua 5.1 loads all sources. Layout images are modeled bounds, not game screenshots. Actual game rendering/FPS/protected execution/combined-add-on acceptance remains pending.

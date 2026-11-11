# ChatSmithing v1.06.000: original 3.3.5a chat review

Checked against the preserved Interface 30300 FrameXML, not modern Classic/Retail. All 58 `CHAT_MSG_` events in the native category catalog are registered; 39 formatter comparisons pass in isolated Lua 5.1. This verifies those adapters, not complete native-chat parity or server-specific extensions.

| Native capability | ChatSmithing status |
| --- | --- |
| Active editbox chat type and target | Native attributes now take precedence over stale Lua fields. Passive observers update the external channel label after `/p`, `/g`, whispers and channel changes. Native protected input remains the supported route for `/target` and other protected commands. |
| Blizzard autocomplete, secure slash parsing and native AFK/DND | Available through Blizzard input. Custom input has its own suggestions, transformations and history; it does not reproduce every secure completion or native input behavior. |
| Chat categories, joined-channel selection and category/class colors | ChatSmithing has per-tab controls. Full native settings remain available through the new Native chat settings action. |
| Per-correspondent temporary whisper windows and native docking | ChatSmithing provides tabs, routes and panes, but does not automatically reproduce Blizzard's temporary-window policy for every correspondent. |
| Channel administration | Use native `/join`, password/moderator/mute/ban commands and channel interfaces. ChatSmithing's channel picker selects joined channels; it is not a complete channel administration console. |
| Battle.net presence whispers and conversations | Receiving/formatting adapters and native hyperlink delegation exist. Custom input, whisper blocking and contextual replies do not implement presence-ID sending or full conversation management. Availability also depends on the server/service. The external channel label does not model every BN mode. |
| Native combat presets, source/type/color/formatting rules | Uses the actual native combat source and Blizzard's settings editor. It does not provide an independent native combat-filter engine for each custom pane. |
| Other add-ons' native private/exclusion lists and event filters | Rendered native output is observed; the raw fallback also captures events. That fallback cannot promise identical results to every third-party filter/private list. ChatSmithing's own policies apply before its intake. Binary add-on protocol traffic remains separate. |

The temporary-window and channel-management distinction follows the original [FloatingChatFrame.lua](https://github.com/wowgaming/3.3.5-interface-files/blob/main/FloatingChatFrame.lua). Input, event filters and BN distinctions follow [ChatFrame.lua](https://github.com/wowgaming/3.3.5-interface-files/blob/main/ChatFrame.lua). Native category and combat editing follow [ChatConfigFrame.lua](https://github.com/wowgaming/3.3.5-interface-files/blob/main/ChatConfigFrame.lua).

The shared menus now use `FULLSCREEN_DIALOG`, as the client's interactive [UIDropDownMenu.xml](https://github.com/wowgaming/3.3.5-interface-files/blob/main/UIDropDownMenu.xml) does, with explicit descendant levels. Model checks cover selection, reopening, outside clicks, and tab deletion; the original client's mouse hit testing still needs game acceptance.

Automatic replies use ordinary original `SendChatMessage` player whispers. One incoming occurrence produces at most one configured reply; zero cooldown does not add a sending loop. Session-held message text is bounded and is not saved. Keyword-triggered names are saved only when their separate persistence option is enabled.

There is no reliable modern encounter-name API in this target. The `{boss}` token uses an observed hostile, fighting boss in target/focus or their targets; otherwise it uses a generic description. It cannot guarantee a boss name when no suitable unit is visible. No protected sender, Enter handler or macro execution was added.

Not tested through tools: native rendering/font metrics/mouse hit testing, actual FPS, protected execution/taint, WIM plus the user's complete add-on combination, server behavior, or actual combat-feed recovery.

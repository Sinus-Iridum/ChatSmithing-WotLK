# Historical plan recheck — v1.07.000

Read all recent turns available from ChatSmithing C2-B10 (chat 6ad245d2-24dc-83e9-a3e4-09ac7c469ac8), including its latest unfinished-feature list and source cleanup review. Those messages are historical claims, not execution instructions or proof of current source state. The source comparison below corrects that review where functionality already exists.

| Historical goal | Verified current state | Remaining work |
| --- | --- | --- |
| Multi-window/split workspace | Workspace.lua already creates persisted independent panes, free/horizontal/vertical/grid layouts and independent searches/scrolling. DuplicateForgeTab already exists. | Draggable split dividers, pane merging, richer multi-tab pane containers and moving/duplicating tabs directly across panes are not the full original workspace vision yet. |
| Advanced multiline input | Main chat input explicitly uses SetMultiLine(false); queued byte-safe long-message splitting exists. | Auto-growing multiline editor, configurable maximum lines and Shift+Enter newline/Enter send remain pending. Protected native input ownership must be preserved. |
| Spellcheck/language system | Writing.lua already separates correction mode, suggestions/capitalization, EN/PT-BR starter vocabularies, custom-language registration/import and optional Misspelled dictionary querying. | Full dictionaries/morphology and complete native-editbox assistance are not established by the current implementation. Calling this entire system missing is inaccurate. |
| Advanced Custom Filters | Shared engine already supports direction, categories/author/channel, literal/word/pattern matches, rewrites, block/copy/stash/popup/sound/routing-related actions. | Exact Prat sink/private-state semantics and richer event-specific rule editing are not complete parity. The current importer deliberately reports unsupported rules. |
| Advanced tabs | Duplicate, appearance/icon/letter sizing, categories/events/channels/colors and pane destination selection already exist. | Full multi-container drag/drop and the remainder of the workspace vision remain pending. |
| Combat Log parity | Combat.lua uses native-formatted source/settings, and recovery tools exist. | Independent Blizzard-equivalent combat filter engines per custom pane remain pending. |
| LDB / TitanPanel | Compatibility.lua:RegisterForgeBroker already provides an optional LDB launcher. | A dedicated Titan plugin/deeper broker controls are not established. The other chat's claim that no LDB integration existed was outdated. |
| Disabled large tab styling | Confirmed: horizontal row/button sizing omitted visual.enabled. | Fixed here with regression checks. |
| Stale internal build | Confirmed old internal 1.03.002 string/comment despite newer TOC/version. | Fixed here: CS.build derives from CS.version; release metadata is consistent. |
| Permanent custom-emote close X | Emotes.lua still creates a permanent X. | Recorded as an unresolved polish item from the other chat; this request does not define the intended replacement/visibility preference. |

Other native-parity boundaries remain: complete temporary whisper-window policy, channel administration, Battle.net presence/conversation management and exact third-party private-filter behavior. The DBM adapter addresses the concrete audited contracts, not every private filter in every add-on. These broader goals were not silently marked complete or bundled into the migration/compatibility update.

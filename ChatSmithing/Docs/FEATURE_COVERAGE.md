Current v1.10.003: Input & writing -> Writing assistant. Enable Writing assistant,
Capitalize sentences and Inline spelling marks. Correction level Accents only
replaces the former First suggestion mode: broad spelling guesses now require
your choice. hello stays Hello; coracao can become Coração with ready PT-BR.
Right-click an underlined word for suggestions, session Ignore or Add to
dictionary. Blizzard drafts also use Correct Blizzard drafts while typing.
Capitalization is immediate; other automatic corrections use the typing pause.
Enter and native send handlers remain unchanged. Automatic native inline
ownership defers to Misspelled when it is loaded. See RELEASE_v1.10.003.txt,
v1.10.003_TEST_PLAN.md and v1.10.003_GENERAL_RECHECK.md for scope and checks.

# Current feature coverage — v1.10.002

# ChatSmithing v1.10.002

Original WoW 3.3.5a / Interface 30300. Author: Sinus_Iridum.

- Added nested split containers, draggable dividers, pane merging, floating/docking, pane-local tab strips and cross-pane move/copy/reordering. Container operations reuse existing message buffers. Empty tab/container layouts remain valid. Layout Undo retains pane presentation and combat sources.
- Added per-view and per-tab message presentation, 4–100 font sizes, independent paragraph/fading/shadow/clock labels, detailed tab geometry/colors/shape labels/scale normalization, finite or indefinite alerts, configurable resize limits, wheel modifiers and delayed return to latest. Session-only All accepted events views share a bounded 1,000-record ring and continue to respect privacy/blocking.
- Added growing custom input with Enter send / Shift+Enter newline, bounded visible lines and internal scrolling, independent appearance/attachment/history-arrow policy, protected alias ownership, rich insertable substitution tokens, optional mention completion/copies and 22 extra destination/channel/scroll bindings. Native assistance is opt-in draft editing; native Enter and protected commands remain owned by Blizzard.
- Added complete pinned upstream EN-US (49,568 roots) and VERO PT-BR (312,368 roots) dictionary/affix data, notices and licenses. Requested indexes build in bounded slices; lookups and suggestion candidates are bounded. Personal words, imports, status/test/export and supported prefix/suffix/continuation/hyphen morphology are available. The checker does not claim every Hunspell grammar or suggestion algorithm.
- Added main/alt placement/color policies, tooltips, previewed imports and guild-note discovery; bounded/expiring retained player information and optional paced LibWho enrichment; class/race labels, level/realm policies and availability-checked original-client RealID presentation.
- Added own achievement completion dates and deliberate Grats links, separate item level/type details, timestamp presets/local-server clock selection, copy timestamp removal, inline-color BBCode and direct URL insertion. Original player/item/achievement payloads and body colors remain opaque/preserved.
- Added per-rule sound/matched-text color/header scope/output destinations, configurable notification fonts/position/animation/lifetime, per-tab/view notification policy, output reentry protection, local inline spam training and leader/named-channel sound controls.
- Added age-based and per-tab retention, expanded sent/native command history, explicit native window/CVar/channel snapshot preview/restore/recovery, native button/tab/copy controls and active/inactive copy opacity. Profile imports never restore native state or start sending jobs.
- Added independent combat filters/presets per pane using one original-30300 collector and a bounded shared ring. Source/target/type/school/crit/miss/amount/name/spell predicates, colors/formatting, preset copy/delete and raw commands are available. Capture defaults off and sleeps when no visible valid combat view needs it.
- Added concrete Ouro_Loot public-action/native handoff, TriviaBot/STFU/Broker_AFK display-policy adapters and explicit WIM display ownership, retaining DBM's existing contracts and global-send participation. Adapters do not replay foreign filters or write foreign state.
- Added optional feature masters with reload/dependency information and expanded deterministic Prat migration. Shared text, URL, identity, history, tab, bubble, wheel and editor options map only from selected source groups into a new inactive profile.
- About now contains technical author/version/build/interface/client/database information. Workspace and Credits sections were removed from About. Profiles follows Integration & settings. Overview no longer contains Validation. Existing emote modes/counts and tooltip/color/clear/zero-tab repairs are retained.

Every current settings page remains searchable and reuses the existing grouped/card/collection interface. See TEST_PLAN.md for actual game acceptance and LIMITATIONS.md for precise ownership/client limits. The common-emote implementation intentionally keeps the 19-entry convenience preset ending at TRAIN; the older research document's longer suggested list is not a frequency ranking or the selected implementation.

Validation totals are recorded by packaging from the current source-hashed reports. Modeled timing/operation counts are not in-game FPS, mouse-hit-testing, taint, server or raid certification. Personal SavedVariables are parsed only as inert data and are never executed or written by the verification/installation tools.

# v1.10.002 scope and client limits

The planned workspace, growing input, language data/checker, Prat presentation/output/history/identity, independent combat, compatibility and technical-UI work is implemented in this candidate. The accompanying CSV preserves all 319 prior audit rows (including prototypes/generated/inactive rows) and records the implementation areas. Equivalent purpose does not mean identical Prat internals or transplanted foreign UI.

- Dictionaries contain complete pinned source data. The runtime supports indexed UTF-8 roots, affix conditions, crossable prefix/suffix pairs, flagged suffix continuations, forbidden/NEEDAFFIX restrictions and bounded hyphen/BREAK compounds. Unrestricted compound grammars/recursive chains, phonetic tables and every Hunspell suggestion heuristic are outside this bounded chat engine. Imports reject known unsupported structural directives. Language status reports indexing/readiness; an unused language has no built index. Text constants still load through the original TOC. Combined imported language data is capped at 750,000 bytes to keep profiles within the existing one-million-byte interchange limit.
- Arbitrary executable Lua replacements/imported scripts are not executed. Original 30300 offers no safe preemptive timeout for arbitrary loops/global/protected calls. Declarative replacements and bounded pattern captures are available. Newer Prat SLUG rendering is not enabled without verified original-client renderer support. Disabled/unexposed reference options and absent pet-battle/newcomer services are distinguished in the audit.
- Original GetGameTime exposes hours/minutes. Server-clock mode does not invent server dates or seconds. RealID controls require actual client APIs/services; Warmane/private-server availability may differ. Optional paced player enrichment requires loaded LibWho to preserve user /who result ownership. Extra LibSink outputs require that library/output handler; unavailable outputs fall back to the CS popup.
- Native Enter/protected commands remain Blizzard-owned. Native draft assistance is opt-in and skips protected commands/combat edits. WIM owns its separate windows, delivery, typing and history; CS privacy does not prove that every other event consumer hid the same whisper. Raw-capture adapters inspect specific contracts rather than replay every foreign filter.
- Ouro_Loot open/help use verified public methods. Private-state bcaston/waferthin actions hand off to an explicit native click; CS does not synthesize private state or trigger speculative broadcasts. Peace/Broker_AFK supplied later-TOC references are source-contract adaptations, not claims that those builds run unchanged on original 30300. Existing DBM bars/warnings/sounds/network behavior remains DBM-owned.
- Combat is optional and retains only events matching at least one active visible selected profile in its bounded session ring. Editing a filter cannot recover previously uncaptured events. The native combat view/filters/logging remain separately available. All accepted events views are also session-bounded, respect blocking/privacy and do not reconstruct uncaptured history.
- Native snapshots are separate character data with explicit preview/restore/recovery. Module enable changes require Reload UI. Imports stay inactive; no import applies native snapshots, joins channels or starts schedules. Existing add-on queues/schedulers remain independent of CS stop controls.

Automated/source checks establish the recorded model contracts and data preservation. Actual fonts/rendering, drag/drop/hit testing, native protected execution, WIM/DBM encounter interactions and real FPS require the in-game acceptance checklist. No universal 464-add-on compatibility or all-server certification is claimed.

Current compatibility patch: v1.10.001 repairs empty/rejected author GUID handling and original-client editor startup. See RELEASE_v1.10.001.txt. Historical v1.10.000 game acceptance limits still apply.

Current v1.10.002 workflow: Writing assistant -> PT-BR -> First suggestion ->
Capitalize sentences -> Correct Blizzard drafts while typing. Type coracao,
pause about one second and check for Coração before Enter. Personal list only
uses saved typo=replacement pairs. Enter never waits for native correction.
Chat panes -> Selected pane selects the outlined area. Splitting selects the
new copy. Choose Merge destination before merging; Undo restores the last change.
See RELEASE_v1.10.002.txt and v1.10.002_TEST_PLAN.md for exact scope/acceptance.

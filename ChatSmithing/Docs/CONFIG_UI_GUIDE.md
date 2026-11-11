# ChatSmithing 1.18.005

Native Blizzard input stays visible when original chat output is hidden.
Run /reload. See Docs/v1.18.005_USER_GUIDE.md and TEST_PLAN.md.

--- Earlier guide ---

# ChatSmithing 1.18.004

Optional top-edge height resizing while the chat stays locked. Enable Resize from
top while locked under Layout & buttons > Window & resizing. Run /reload.
See Docs/v1.18.004_USER_GUIDE.md and TEST_PLAN.md.

--- Earlier guide ---

# ChatSmithing 1.18.003

Transcript scrolling, Refresh/tab redraw, stable copy selection and chat-tab
ordering. Run /reload. See Docs/v1.18.003_USER_GUIDE.md and TEST_PLAN.md.

--- Earlier guide ---

# ChatSmithing 1.18.002

Stable custom-input message anchors; visible settings-search results; centered
Native Blizzard input toggle; native UI item-link insertion into focused CS input.
Run /reload. See Docs/v1.18.002_USER_GUIDE.md and TEST_PLAN.md.

--- Earlier guide ---

# ChatSmithing 1.18.001

Current-tab redraw, wrapped/live help, persistent navigation, round indicators,
name examples and cooperative Prat bubble priority. Line defaults for new profiles.
Load with /reload. See Docs/v1.18.001_USER_GUIDE.md and TEST_PLAN.md.

--- Earlier guide ---

# ChatSmithing 1.18.000

Utility icon card gallery, five Settings icons, private UI help and steadier custom typing.
Restart once for new artwork. See Docs/v1.18.000_USER_GUIDE.md and TEST_PLAN.md.

--- Earlier guide ---

# ChatSmithing 1.17.002

Custom input text/caret padding repaired, with matching spelling marks and a fixed Aa button.
Load with /reload. See Docs/v1.17.002_USER_GUIDE.md and TEST_PLAN.md.

--- Earlier guide ---

# ChatSmithing 1.17.001

Transfer native tabs into the active CS profile without overwriting existing tabs.
Tabs & panes > Tabs > Import from Blizzard chat: Preview, then Import once.
Fixed inactive docked tabs being lost through nil visibility and missing live state.
See Docs/v1.17.001_USER_GUIDE.md and TEST_PLAN.md. Load with /reload.

--- Earlier guide ---

# ChatSmithing 1.17.000

Import native Blizzard chat tab settings into a separate CS profile.
Profiles > Import from Blizzard chat: preview, create, then apply when ready.
Includes dock order, categories, named channels, colors and basic appearance.
See Docs/v1.17.000_USER_GUIDE.md and TEST_PLAN.md. Load with /reload.

--- Earlier guide ---

# ChatSmithing 1.16.002

Fixed repeated Say text turning orange due to emote-word guesses and a shared
same-text color cache. Also fixes rule-output feedback, rejected-profile state
loss, hidden/rewritten saved history, copying and list-editor details.
See Docs/v1.16.002_AUDIT_REPORT.md and TEST_PLAN.md. Load with /reload.

--- Earlier guide ---

# ChatSmithing 1.16.001

Diagnostics now appear in CS with literal, copyable color codes.
Repeated /cs colorlast skips its reports; /cs colorlast emote selects the latest
retained player emote. Fixed a colored-actor reset making emote bodies white.
Native bases/inline segments and earlier features/settings are retained. /reload.
See Docs/v1.16.001_USER_GUIDE.md and TEST_PLAN.md.

--- Earlier guide ---

# ChatSmithing 1.16.000

Input & writing > Login channels joins Global or your own channel list after login.
New-install module opt-ins; visible disabled pages and direct activation/reload help.
CS history and Blizzard controls/snapshots have independent module switches.
Existing module choices and saved feature settings are retained. Use /reload.
See Docs/v1.16.000_USER_GUIDE.md and TEST_PLAN.md.

--- Earlier guide ---

Current release: ChatSmithing 1.15.001 / Interface 30300.
Reload UI; existing hidden-button preferences and saved bookmarks are retained.
Chat buttons: explicit placement shows the button; side overflow uses (...).
Bookmarks: unlimited by default, no automatic eviction or 1000-entry ceiling.
Optional capacity stops new saves when full and never deletes older records.
Capitalization: exactly one consecutive period qualifies; two or more do not.
Both CS and native draft assistance use the same dot-run rule.
See Docs/v1.15.001_USER_GUIDE.md and TEST_PLAN.md.

--- Earlier guide ---

Current release: ChatSmithing 1.15.000 / Interface 30300.
Reload UI to load this update; existing settings are retained.
Layout & buttons > Chat buttons: one selection for visibility and placement.
Guard/DND: visible state/feedback; right-click opens the policy settings.
Minimize: visible idle native input no longer defers hiding.
Tabs > Unread activity: per-tab display limit (0 unlimited) and threshold color.
Feature modules: reference memory estimates, cost reasons and use impact.
/cs memory: manual report. /cs memory collect: one explicit cleanup comparison.
Settings allocate less temporary data during ordinary page rebuilding.
See Docs/v1.15.000_USER_GUIDE.md and TEST_PLAN.md.

--- Earlier guide ---

Current release: ChatSmithing 1.14.000 / Interface 30300.
Distinct utility icons across all ten families, plus a separate legacy emote pair.
Minimize: new toolbar button or /cs minimize. Restore: /cs restore.
Clean screen: /cs minimize clean. Geometry stays separate from restore button.
Bookmarks and notes: /cs bookmarks or History & copying > Bookmarks & notes.
Fully exit/reopen WoW once: new source files and expanded icon atlases.
See Docs/v1.14.000_USER_GUIDE.md and TEST_PLAN.md.

--- Earlier guide ---

Current release: ChatSmithing 1.13.001 / Interface 30300.
Repair: collapsible settings headings keep their text inside when resized.
Use /reload if v1.13.000 was already loaded. No new TOC entry in this repair.
Combat tabs may be renamed: Tabs & panes > Tabs > select tab > Name.
The internal combat type is independent of the display name.
See Docs/v1.13.001_RELEASE_NOTES.md; v1.13.000's feature guide still applies.

--- Earlier guide ---

Current release: ChatSmithing 1.13.000 / Interface 30300.
Create a Combat Log tab: /cs combat tab, or Tabs & panes > Tabs.
Per-tab sounds/counters: Tabs. Frame blink: Highlights & alerts.
Clear/Transcript policy: History & copying > Scrollback & saving.
Fully exit/reopen WoW once: a new optional module is in the TOC.
Read Docs/v1.13.000_USER_GUIDE.md and TEST_PLAN.md for details.

--- Earlier guide ---

Current release: ChatSmithing 1.12.000 / Interface 30300.
NPC dialogue: right-click an NPC name, or /cs npc.
Achievement hover uses a CS-owned preview to avoid TipTacItemRef's nil-line hook.
Fully exit/reopen WoW once: this version adds a new module to the TOC.
Read Docs/v1.12.000_USER_GUIDE.md and TEST_PLAN.md for details.

--- Earlier guide ---

Current v1.11.002: Transcript previews chat colors and uses clean text during copying.
Select All or click the text, then Ctrl+C. Leave text focus or reopen to view colors.
Incoming class colors resolve after the same native event dispatch; no second message is needed for that timing path.
Class names and optional query history are bounded; unchanged/batched tabs avoid repeated layout work.
Prat class-only cache reads and CS-owned remembered classes cover first-message cache differences without GetData/Who calls.
/cs memory opens a manual memory/buffer report, without background polling or forced collection.
Reference features primarily apply to CS frames; native extras stay optional. The interoperability report explains Prat ownership.
Use /reload after updating an existing installation. See v1.11.002_USER_GUIDE.md and TEST_PLAN.

--- Earlier notes ---

Current v1.11.001: Transcript previews chat colors and uses clean text during copying.
Select All or click the text, then Ctrl+C. Leave text focus or reopen to view colors.
Incoming class colors resolve after the same native event dispatch; no second message is needed for that timing path.
Class names and optional query history are bounded; unchanged/batched tabs avoid repeated layout work.
/cs memory opens a manual memory/buffer report, without background polling or forced collection.
Reference features primarily apply to CS frames; native extras stay optional. The interoperability report explains Prat ownership.
Use /reload after updating an existing installation. See v1.11.001_USER_GUIDE.md and TEST_PLAN.

--- Earlier notes ---

Current v1.11.000: Transcript selects chat tabs and Escape closes it. More tabs
includes hidden tabs; All tabs groups text. Lines changes the limit, Refresh loads
new chat and Clear view clears only copy text. Feature modules are account-wide:
Settings > Integration & settings > Blizzard & add-ons > Feature modules. Disabled
modules skip runtime setup after Reload UI; grey cards explain reactivation.
/cs modules list|enable|disable <module name>. See v1.11.000_USER_GUIDE.md.
Use /reload to load this update. No new Lua/XML source or TOC entry.

--- Earlier notes ---

Current v1.10.008: Right-click a red word in Blizzard input and choose a suggestion. Native clicks now use Blizzard's own cursor. The user verified the menu opens. Use /reload to load the permanent fix and clear temporary diagnostics. No GUI step or new setting.

--- Earlier notes ---

Current v1.10.007: Native red words now retain right-click suggestions
when another add-on changes mouse scripts. Click the actual word, choose a spelling
and it replaces the unsent typo. Achivmen offers Achievement. No GUI/check button.
Use /reload; no new Lua/XML source was added. Native coloring and outgoing cleanup
are unchanged. See RELEASE_v1.10.007.txt and v1.10.007_TEST_PLAN.md.

--- Earlier reference notes ---

Current v1.10.006: Blizzard's actual editbox now colors misspelled words
automatically, replacing the failed native overlay. Completed words color while
typing; the current word checks after the brief pause. Right-click for suggestions.
No settings window or Check button is needed. Existing writing/inline switches
still apply, and Correction level Off keeps word replacement manual. Spelling
display codes are removed before native sends and both histories; links remain.
Your custom editor keeps its working marks. No new runtime file: /reload activates
this build. See RELEASE_v1.10.006.txt and v1.10.006_TEST_PLAN.md.

--- Earlier reference notes ---

Current v1.10.005: Blizzard spelling uses colored words through a new native
display layer. Writing assistant -> Inline spelling marks ON -> Blizzard inline
owner ChatSmithing. Correction level Off keeps choices manual. Choose Spelling
color, type Where is the achvment and pause. Right-click the colored typo.
The original native draft, parsing, Enter/send and history retain their text
path. Active/temporary native boxes, font/inset changes and cursor movement are
observed. Custom input retains its working marks. Local fallback commands:
/cs spelling status; /cs spelling check. Existing files changed, no new runtime
file: /reload activates this update on the user's loaded module. See
RELEASE_v1.10.005.txt and v1.10.005_TEST_PLAN.md for the client acceptance test.

Current v1.10.004: Writing assistant -> Inline spelling marks ON -> Blizzard
inline owner ChatSmithing to explicitly test CS. These controls and Inline
spelling status now appear directly below the master Writing assistant switch.
Correction level Off keeps suggestions manual and still permits marks. Automatic
checks Misspelled's enabled/input-hook state. Right-click targeting follows the
mouse, including scaled native channel-prefix insets. Local fallback commands:
/cs spelling status; /cs spelling check. Neither sends or rewrites a draft.
See RELEASE_v1.10.004.txt and v1.10.004_TEST_PLAN.md for exact checks.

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

# Settings guide — v1.10.002

ChatSmithing v1.10.000 — Original WotLK 3.3.5a / Interface 30300
Author: Sinus_Iridum

Open /cs config. Start > About contains technical metadata. Profiles follows
Integration & settings. Overview explains native versus custom input ownership.

Tabs & panes > Chat panes: enable Split workspace, select a container, split,
merge/float/dock and manage its tab sources. Drag tabs between centers or edges;
Ctrl copies, Escape cancels. Undo and reset are provided. Empty layouts are valid.
Appearance > Fonts & text / Timestamps and Chat panes offer explicit View or Tab
scope. Shared appearance is retained until an override is enabled.

Input & writing has growing multiline custom input (Shift+Enter newline), native
draft assistance, aliases/tokens, mention options and complete source dictionaries.
Native Enter and /target /focus /assist remain owned by Blizzard. Dictionary
status distinguishes data/indexing and supported morphology. See language source
notices under Languages/Lexicons/ and v1.10.000_LIMITATIONS.md.

Combat view offers independent pane profiles and optional shared capture.
History contains retention/archive/copy tools; native window memory is an explicit
separate capture/preview/restore on Profiles. Imports never activate profiles,
restore native state or start timed sends. Optional module masters require reload.

Useful fallback commands: /cs workspace; /cs combat; /cs dictionary status;
/cs tokens; /cs altimport; /cs playerinfo; /cs nativememory; /cs timed stop;
/cs clear all. Additional destination/channel/scroll bindings appear in Key Bindings.

The emote common preset deliberately uses 19 leading choices ending in TRAIN;
remaining choices are alphabetical. My usage records this character's requests
only while selected. Existing zero-tab/color/tooltip/clear repairs are preserved.

Read v1.10.000_TEST_PLAN.md, v1.10.000_LIMITATIONS.md and the current option CSV.
Licenses/credits remain in Docs and language notices; About contains technical data.

# v1.10.002 client acceptance

Reload and confirm 1.10.000. Use a copied profile for layout/delete/restore tests.

1. About shows technical author/version/build/interface/client/database details, with no Workspace/Credits sections. Profiles follows Integration; Overview has no Validation section.
2. Enable Split workspace. Split Main left/right, split a child top/bottom, resize dividers live, float/dock, merge and Undo. Check sidebar tabs and top/bottom input attachment too. Hide a pane: remaining cells fill the space. Reload/profile export-import preserves the tree.
3. Move/copy/reorder tabs between containers by dragging and right-click menus; edge drops split, Ctrl copies, Escape cancels. Remove the last container source and delete all global tabs; no hidden startup buffer/tab returns. Recreate sources and restore defaults deliberately.
4. Select View or Tab presentation scope: fonts/sizes/spacing/alignment/fading/shadow/timestamps/events. A view override wins over tab defaults; disabling restores inheritance. Try shape labels, colors/opacity, scale normalization and finite alerts. Exercise wheel policies and return delay without unexpectedly moving other views.
5. Type/paste multiline text: Shift+Enter inserts, Enter sends, growth stops at its line cap and scrolling/caret remain usable. Test history/Alt-arrows, links, top/bottom/free attachments and resizing with active splits. Check 22 extra bindings, including channel 1–9, target whisper, smart group and endpoints.
6. In native mode check /target, /focus, /assist and native Enter, including combat transitions. Enable draft assistance deliberately; protected commands stay untouched. Test ordinary aliases/substitutions/mentions, queued long sends and stop controls. Mention copies remain off until selected.
7. Check dictionary status for EN-US/PT-BR, wait for indexing, test accents/word forms/personal words/imports and bounded suggestions. Switch languages, reload, export/import a profile with personal/imported data; retained data survives. Inspect source/license/status information.
8. Test main/alt placement/colors/tooltips and preview/apply/Undo imports; optional guild-note discovery respects no-clobber. Test bounded expiry/cache clearing and paced LibWho only if loaded. Unavailable RealID services are identified.
9. Compare actual achievement notices after orange emotes and embedded achievement links. Enable completion dates/Grats and click deliberately. Test independent item level/type and URL colors/brackets/direct insertion. Hover links during arrivals/search/resize; timestamp/copy/BBCode options retain payload and body colors.
10. Exercise selected-rule sound, matched-substring color, output scope/sinks and notification position/animation. Per-tab/view disable and destination obey global matching/cooldown. Local output must not recursively notify or filter itself. Test named/leader sounds and inline Wanted/Junk actions.
11. Verify scrollback age/independent tab limits, expanded history and copying without losing retained records when only the visible limit changes. Capture/preview native state, change it, explicitly restore, then preview recovery. Never restore in combat. Test native button/copy placement/alpha.
12. Enable independent combat capture, select different presets in two panes/Main and vary source/target/family/school/crit/amount/color/format. Switch back to a chat tab, hide/show/delete views and edit/delete presets. Check the collector sleeps when unused and no ordinary chat enters combat.
13. With relevant add-ons present, check Ouro open/help/native private-action handoff, Trivia whispers, STFU/AFK policies, WIM ownership/privacy and DBM links/protocol suppression/responder precedence. Verify reports, item links, native/custom input and global send decorators; CS stop affects CS schedules only.
14. Preview selected Prat groups into a new inactive profile. Validate fonts/URLs/timestamps/names/editor/tab/history conversions and review exact skipped reasons. Neither source data nor the active profile changes during preview.
15. Disable optional feature modules, Reload UI and verify dependencies and basic chat/settings; re-enable deliberately. Test small/large settings windows, dropdown wheel/selection/dismissal, pinned previews/search and Undo/reset. Compare idle, resizing, typing, busy-channel and raid FPS/add-on CPU in the real client.

Report build, exact action, expected/observed result, Lua error, relevant add-ons and history/view sizes. The automated harness cannot certify native rendering, mouse handling, taint or server/raid behavior.

Current compatibility patch: v1.10.001 repairs empty/rejected author GUID handling and original-client editor startup. See RELEASE_v1.10.001.txt. Historical v1.10.000 game acceptance limits still apply.

Current v1.10.002 workflow: Writing assistant -> PT-BR -> First suggestion ->
Capitalize sentences -> Correct Blizzard drafts while typing. Type coracao,
pause about one second and check for Coração before Enter. Personal list only
uses saved typo=replacement pairs. Enter never waits for native correction.
Chat panes -> Selected pane selects the outlined area. Splitting selects the
new copy. Choose Merge destination before merging; Undo restores the last change.
See RELEASE_v1.10.002.txt and v1.10.002_TEST_PLAN.md for exact scope/acceptance.

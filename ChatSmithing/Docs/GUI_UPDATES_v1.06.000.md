# v1.06.000 controls

| Need | Location |
| --- | --- |
| Pin all live samples | Integration & settings / Settings appearance / Live previews; on by default |
| Hide outer native Input Channel box | Input & writing / Input & channels; off by default |
| Choose visible buttons, including new actions | Layout & buttons / Five button zones / Visible buttons |
| Whisper guard, keyword blocks, held list, notices and blocker replies | Filters & alerts / Whisper access |
| Contextual replies and quiet mode | Automation / Auto reply & DND |
| Start/stop timed schedules | Automation / Timed messages; fixed control bar above the editor |
| Full new command list | /cs tools; also Help & diagnostics / Chat tools command reference |

For keyword-only blocking, turn Block strangers by default off and Enable keyword sender blocking on; configure Trigger phrases and matching. Or use /cs guard mode keyword followed by /cs guard keywords PHRASES. Trusted exceptions are optional; GM/DEV and self always pass. An unblocked sender can trigger again with another matching message.

Blocker reply lists are edited separately from the fixed Reply text. Choose cycle/random to use the list. Auto reply has its own manual/context message lists. Each list has one message per line; blank lines are ignored. Empty lists send nothing. Zero cooldown removes the sender delay, while occurrence deduplication still prevents duplicate responses across frames.

The internal Do not disturb switch does not change Blizzard's AFK/DND flag. Enable Hold whispers during active reply modes for quiet holding; otherwise auto replies leave incoming whispers visible. Original native AFK/DND can already send a response, so custom replies alongside those flags require their own opt-in.

New action buttons are hidden initially and retain their chosen positions when hidden. Restore default buttons and positions brings the original layout back, hides the new optional actions and preserves custom shortcut definitions. Per-feature settings can still disable built-in history/friend/transcript controls.

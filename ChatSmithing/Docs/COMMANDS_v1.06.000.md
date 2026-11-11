# v1.06.000 raw commands and macros

```text
/cs timed list | status | ui
/cs timed on | off | start ID | stop ID | stop all
/cs timed add "Name" | delete ID
/cs timed text ID Your message here
/cs timed interval ID 60 | destination ID GUILD
/cs timed channel ID Global | limit ID 0 | immediate ID on
/cs stopmessages                         Stop every schedule immediately
/cs guard on | off | mode all | mode keyword
/cs guard keywords word;another phrase | match word|contains|exact
/cs guard notify on|off | reply on|off | cooldown 0
/cs guard replies fixed|cycle|random | text Busy; try again later.
/cs guard allow Name | unallow Name | block Name | unblock Name
/cs blocked                             Open held whispers
/cs blocked senders | unblock Name | unblock all | clear
/cs autoreply on|off | dnd on|off | hold on|off | cooldown 120
/cs autoreply mode fixed|cycle|random | text I am busy in {zone}.
/cs autoreply context dungeon on|off
/cs autoreply context dungeon text In {instance}; reply later.
/cs buttons list | show ID | hide ID | move ID ZONE | reset
/cs preview pin on|off | /cs channelbox nativehide on|off
/cs clear all | /cs clear active
/cs invites on|off | queue | clear | process on|off
/cs combat view | settings | repair | recovery on|off
/cs set PATH VALUE                      Typed workflow/UI settings
/cs get PATH                            Read a workflow/UI setting
/cs page PAGE_ID                        Open a settings page
/cs tools                               This command reference

IDs are shown by the list commands; names with spaces can be quoted. Zones:
left, right, top_left, top_center, top_right. Start requires Timed messages on.
All active timed schedules stop on reload/profile switch. Stop sends nothing.
Keyword mode only holds senders who trigger a configured phrase; other players pass.
Cooldown 0 permits one automatic reply per incoming whisper, without extra repeats.
One message per line in reply-list editors; at most 20 messages, 255 bytes each.
Context priority: boss, combat, dungeon, raid, arena, battleground, away, native DND,
group, outside instances. Manual DND takes priority. Boss names require a hostile,
fighting boss in target/focus (or their targets); no reliable encounter-name API here.
These tools never execute Lua, user macros, or Blizzard protected commands.
```

Use one slash command per macro line. Useful immediate-stop macro:

```text
/cs timed stop all
```

Keyword-only guard example:

```text
/cs guard keywords unsolicitedword;another phrase
/cs guard mode keyword
```

Quiet manual mode example (configure its reply list first):

```text
/cs autoreply dnd on
/cs autoreply hold on
```

Reply/list settings can also be addressed with typed paths, for example `/cs set workflow.privacy.notify on`, `/cs set workflow.privacy.trigger.persist on`, `/cs set workflow.responder.contexts.dungeon.enabled on` and `/cs set appearance.iconFamily rounded`. Invalid types/ranges are rejected. Table/list objects use their dedicated editors; no Lua or macro execution is accepted. Existing /cs commands and /cs forge actions remain.

ChatSmithing languages

DefaultLanguages contains small, original English and Brazilian Portuguese starter vocabularies. They are not complete dictionaries.

For a larger dictionary, open Settings > Writing > Dictionaries. Enter a language identifier (enUS, ptBR, or your own), paste UTF-8 words, one per line, and import. Imports are stored in SavedVariables. Hunspell .dic root words are accepted: the entry count and slash flags are ignored. Hunspell .aff rules are not expanded; import an expanded plain word list for full coverage. Limits: 20000 words and 500000 bytes per import.

CustomLanguages/Load.xml is an optional extension point for local dictionary packs. A pack may call ChatSmithing:RegisterLanguage("id", "Display name", "space separated words") and be listed in Load.xml. Add-on code is trusted Lua; do not install unknown code. The in-game importer accepts data only.

ChatSmithing uses its own assistant by default. Corrections and capitalization are off until enabled. Personal correction uses your exact replacement list. Suggested correction may choose the wrong word and is off by default. The optional Misspelled dictionary bridge queries the installed WordDict:Contains method; it does not replace Misspelled's hooks or modify its files.

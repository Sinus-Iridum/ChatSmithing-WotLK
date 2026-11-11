# Bundled language data — v1.10.002

Pinned LibreOffice dictionaries commit 67032ee957631908098a72edf48dc81cac27e369:
https://github.com/LibreOffice/dictionaries/tree/67032ee957631908098a72edf48dc81cac27e369
The original .dic/.aff/README files remain byte-for-byte unchanged and source
hashes remain in manifest.json. English US contains 49,568 source entries;
VERO PT-BR contains 312,368 source entries. Case/homonym normalization yields
48,262 English and 311,603 PT-BR lookup roots; flags from homonyms are retained.

English SCOWL collective/constituent permissive notices remain in
en_README_en_US.txt. PT-BR VERO 3.2 is redistributed under its offered LGPLv3
option; original Portuguese/English notices and COPYING.LESSER/COPYING.GPL are
included. Original authors/attributions and the alternative MPL notice remain.

The development build_lexicons.py prepares sorted UTF-8 lookup blocks, maximum
8,192 bytes, plus bounded suggestion chunks and accent-only lookup groups. It
is included as a release companion; it is not runtime add-on code. Raw source
files and this generator are the preferred editable representation. Generated
module hashes/encoding and normalized counts are recorded in manifest.json.
Lookups use explicit byte ordering rather than locale-dependent comparisons.

Bundled root data stays in read-only blocks; it is not expanded into a giant
per-word Lua hash. Affix rules are indexed in batches, share condition tokens
and use compact records. Only one active expanded language index is retained.
Unused language text constants still load through the original TOC; no claim
of separate load-on-demand packages is made. Imported dictionaries use bounded
hash pages and existing profile byte limits. A failed job stops once, releases
expanded tables and reports a retryable status; personal replacements remain.

Supported morphology remains UTF-8 roots/flags, prefix/suffix conditions,
crossable pairs, flagged suffix continuation, forbidden/NEEDAFFIX/compound-only
restrictions and bounded hyphen/BREAK handling. Full Hunspell compound grammars,
arbitrary recursive affix chains and all phonetic/suggestion algorithms remain
outside this bounded checker. The retained-source audit and memory probes are
model evidence; native client allocator, FPS and protected behavior require WoW.

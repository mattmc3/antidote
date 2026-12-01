# antidote plugins file grammar

Reference for the `.zsh_plugins.txt` format, as implemented by `bundle_parser` and
`bundle_type` in `antidote.zsh`. The syntax highlighter in
[zsh_plugins.sublime-syntax](zsh_plugins.sublime-syntax) tracks this file.

## Tokenization is delegated to Zsh

This is not a self-contained grammar. antidote splits each line with `${(z)}`, Zsh's
own lexer, then removes one level of quoting with `${(Q)}`. Consequences that no EBNF
below can express:

- Quoting rules are Zsh's. `path:"a b"` is one word; `path:a b` is two.
- Zsh reserved tokens split even mid-line, so a bare leading `{` is read as a
  brace-group token rather than as text.

Input is read from stdin, or from command arguments. Arguments are joined with spaces
and _then_ split on newlines, so several arguments make one line, not one line each -
a multi-line bundle passed as an argument needs embedded newlines. `\r\n` and `\r` are
normalized to `\n` first.

## Grammar

```ebnf
file        = { line } ;
line        = [ entry ] [ comment ] NEWLINE ;
comment     = "#" { any-char } ;                  (* a word starting with # ends the line *)

entry       = ( directive | bundle ) { annotation } ;

directive   = using-directive ;
using-directive   = "using:" target ;

bundle      = word ;                              (* classified by bundle_type, below *)
annotation  = key ":" [ value ] ;
key         = ALPHA { ALPHA | DIGIT | "_" | "-" } ;
value       = word ;
```

A word with no `:` in the annotation position is an error. Annotation keys are matched
literally.

## Directives

A directive occupies the first word of a line and is not a bundle itself.

| Directive         | Effect                                                                                                                                                                              |
| ----------------- | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `using:<target>`  | Sets a context. Bare words on later lines become subplugins of `<target>`, inheriting its annotations. A repo target also emits a `kind:clone` entry; a path target emits no entry. |
| `preset:<bundle>` | Records fallback annotations for every later entry of `<bundle>`. Emits no entry and clones nothing.                                                                                |

One directive per line. Only one `using:` is active at a time, so a new one replaces the
previous. Presets are keyed per bundle, so presets for different bundles coexist and only
a preset for the same bundle replaces an earlier one.

## Annotations

Annotations are `key:value` and are **not validated against the entry type**. The parser
accepts any key on any line, and an annotation that means nothing for that entry is
silently ignored - `foo/bar wibble:wobble` parses and loads normally. So the table below
describes which annotations _have meaning_ where, not which ones are accepted.

### Which annotations apply to which entry

| Annotation       |         `using:`         |     `preset:`      |     git bundle     |    local bundle    |
| ---------------- | :----------------------: | :----------------: | :----------------: | :----------------: |
| `kind:`          |    default for words     | :white_check_mark: | :white_check_mark: | :white_check_mark: |
| `path:`          | subpath prefix for words | :white_check_mark: | :white_check_mark: | :white_check_mark: |
| `branch:`        |        inherited         | :white_check_mark: | :white_check_mark: |         -          |
| `pin:`           |        inherited         | :white_check_mark: | :white_check_mark: |         -          |
| `tag:`           |        inherited         | :white_check_mark: | :white_check_mark: |         -          |
| `conditional:`   |        inherited         | :white_check_mark: | :white_check_mark: | :white_check_mark: |
| `pre:` / `post:` |        inherited         | :white_check_mark: | :white_check_mark: | :white_check_mark: |
| `autoload:`      |        inherited         | :white_check_mark: | :white_check_mark: | :white_check_mark: |
| `fpath-rule:`    |        inherited         | :white_check_mark: | :white_check_mark: | :white_check_mark: |

- **git bundle** is type `repo`, `url`, or `ssh_url`. **local bundle** is `path`, `dir`,
  or `file`.
- `branch:`, `pin:`, and `tag:` only reach git, so they do nothing on a local bundle.
- On `using:`, annotations serve two roles: `path:` and `kind:` configure how bare words
  are expanded, and everything else is inherited by those words. A word's own annotation
  overrides the inherited one. The `using:` entry itself is forced to `kind:clone` and
  has its own `path:` dropped.
- A subplugin word takes the annotation set of its `using:` target's type.
- Any annotation can be preset. A preset is the last place antidote looks, so the value
  order is line, then `using:`, then `preset:`. On a `preset:` line `path:` is an ordinary
  default path, not the bare-word prefix it becomes on a `using:` line.
- Presets are keyed by the directory a bundle clones into, so every spelling of a repo
  shares one set, and they reach bare words under a `using:` for that repo. A path-style
  `using:` is the exception: its bare words resolve to their own subdirectories, so a
  preset on the parent directory does not reach them.

### Values

| Annotation       | Value                                                                                     |
| ---------------- | ----------------------------------------------------------------------------------------- |
| `kind:`          | `zsh` \| `fpath` \| `path` \| `clone` \| `defer` \| `autoload`; anything else is an error |
| `path:`          | subdirectory or file inside the bundle                                                    |
| `branch:`        | git branch name                                                                           |
| `pin:`           | lowercase hex commit SHA, 7 to 64 characters: full (40 for SHA-1, 64 for SHA-256) or abbreviated |
| `tag:`           | a tag name, or a range: `*` \| `^N` \| `^N.M` \| `^N.M.P`                                      |
| `conditional:`   | name of a zero-argument function                                                          |
| `pre:` / `post:` | name of a zero-argument function                                                          |
| `autoload:`      | functions directory inside the bundle                                                     |
| `fpath-rule:`    | `append` \| `prepend`; anything else is an error                                          |

Per-bundle behavior configurable by zstyle rather than annotation, so out of this
grammar: `:antidote:bundle:<bundle>` `min-age`, `zcompile`, `shallow`, `defer-options`.

## Bundle type resolution

`bundle_type` applies these in order and stops at the first match. `~/` and `$`-prefixed
words are expanded first, so classification reads the parse-time environment.

| Test                                  | Type                                                |
| ------------------------------------- | --------------------------------------------------- |
| exists on disk, is a file             | `file`                                              |
| exists on disk                        | `dir`                                               |
| empty or all spaces                   | `empty`                                             |
| starts with `/`, `~`, `$`, or `.`     | `path`                                              |
| contains `://`                        | `url`                                               |
| matches `*@*:*/*`                     | `ssh_url`                                           |
| contains `:` or `@`                   | invalid                                             |
| contains a space or tab               | invalid                                             |
| has three or more `/`-separated parts | invalid                                             |
| ends with `/`                         | invalid                                             |
| contains `/`                          | `repo`                                              |
| anything else                         | subplugin word, valid only under an active `using:` |

Order matters: `a:b/c` is invalid rather than a repo, because the `:`/`@` test precedes
the `/` test.

## Errors

Fatal to the line (the entry is dropped, the run exits non-zero):

- `invalid using: target` - unresolvable target.
- `invalid preset: target` - unresolvable target.
- `invalid bundle` - unresolvable type, or a bare word with no active `using:`.
- `Expecting 'key:value' form for annotation` - an annotation word with no `:`.
- `pin requires a commit SHA of 7 to 64 hex characters` - fewer than 7, or not hex.
- `unsupported tag range` - a `tag:` range other than the listed forms.
- `is not a tag name or range` - a `tag:` value git would not allow as a tag name.
- `no version tag matching` / `has no version tags` - a `tag:` range the repo's tags can't
  satisfy. Unlike the errors above, this is found at clone time, not parse time.
- `unexpected fpath rule` - a `fpath-rule:` other than `append`/`prepend`.
- `unexpected kind value` - a `kind:` outside the listed values.

Fatal to the whole run, before any cloning:

- conflicting `pin:`/`branch:`/`tag:` for one bundle directory
- inconsistent `pin:`/`branch:`/`tag:` across entries sharing a bundle directory
- `tag:` combined with `pin:` or `branch:` on one entry

An entry with an error is never cloned and emits no load script. When one line trips
several errors, the last one is the one reported.

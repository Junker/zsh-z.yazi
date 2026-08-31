# zsh-z.yazi

Jump to your most frequently and recently visited directories, straight from
[Yazi](https://github.com/sxyazi/yazi), using your existing
[zsh-z](https://github.com/agkozak/zsh-z) database.

The plugin reads the zsh-z datafile (`~/.z` by default), sorts it by zsh-z
priority (most recent first), presents it through [fzf](https://github.com/junegunn/fzf)
for fuzzy searching, and `cd`s to whatever you pick.

```text
> zsh-z
┌──────────────────────────────────────────────────────────────────┐
│ zsh-z> yazi                                                      │
│   /projects/zsh-z.yazi                                           │
│   /home/.config/yazi                                             │
│   ...                                     (bottom 30% preview)   │
└──────────────────────────────────────────────────────────────────┘
```

## Requirements

- [Yazi](https://github.com/sxyazi/yazi) (latest)
- [fzf](https://github.com/junegunn/fzf) (v0.48.0+ recommended)
- A working [zsh-z](https://github.com/agkozak/zsh-z) setup, i.e. an existing
  `~/.z` datafile.

## Installation

```sh
ya pkg add Junker/zsh-z.yazi
```

## Usage

Add a keybinding in `~/.config/yazi/keymap.toml`:

```toml
[[mgr.prepend_keymap]]
on  = "Z"
run  = "plugin zsh-z"
desc = "zsh-z to most recent dirs"
```

## Options

Optional configuration in `~/.config/yazi/init.lua`:

```lua
require("zsh-z"):setup {
	db_file  = "~/.z",   -- zsh-z datafile
	sort     = "time",   -- priority order: "time", "rank" or "frecency"
	no_sort  = true,     -- keep zsh-z priority on top in fzf
	fzf_opts = {},       -- extra fzf arguments (appended last)
}
```

## Preview

fzf shows the contents of the highlighted directory in a bottom pane via `ls`.
Override it yourself with:

```lua
require("zsh-z"):setup {
	fzf_opts = { [[--preview=\eza -T -L 2 --icons {}]] },
}
```

# vim-xeyes

A tiny [xeyes](https://en.wikipedia.org/wiki/Xeyes) clone for Vim. Two eyes
live in a popup window and follow your cursor around the screen, rendered as a
real RGBA image, not text art.

https://github.com/user-attachments/assets/eccff25e-4524-48e8-b00f-5c877f80787c

## Requirements

Vim built with the popup `image` attribute (patch 9.2.0612 or later) and one of
the supported image backends:

- sixel (`+image_sixel`) on a sixel-capable terminal
- kitty graphics (`+image_kitty`) on kitty, ghostty, WezTerm, Konsole, ...
- GDI (`+image_gdi`) on the MS-Windows GUI
- Cairo (`+image_cairo`) on the GTK GUI

## Usage

```vim
:XeyesStart    " show the eyes
:XeyesStop     " hide them
:XeyesToggle   " toggle
```

The pupils chase the cursor and keep tracking correctly even when you move
between split windows, because the gaze is computed from absolute screen
coordinates (`screenrow()` / `screencol()`).

The eyes are shown automatically on startup by default. To disable that and
start them manually with `:XeyesStart`, set this before the plugin loads:

```vim
let g:xeyes_autostart = 0
```

## Installation

With [vim-plug](https://github.com/junegunn/vim-plug):

```vim
Plug 'mattn/vim-xeyes'
```

Or just drop the files into your `~/.vim` (or runtimepath).

## License

MIT

## Author

Yasuhiro Matsumoto (a.k.a. mattn)

<div align="center">

# Hyprland Dotfiles

**An Arch Linux desktop whose colours follow the wallpaper.**

[Features](#features) · [Installation](#installation) · [Settings](#settings) · [First steps](#first-steps) · [Keybindings](#keybindings) · [Graphics cards](#graphics-cards) · [Theming](#theming) · [Going back](#going-back) · [Licence](#licence)

![The colours following the wallpaper](screenshots/demo.gif)

</div>

| Desktop | Overview: every window at once |
| --- | --- |
| ![Desktop with a terminal](screenshots/desktop.png) | ![Overview](screenshots/overview.png) |
| **Launcher** | **Theme switcher** |
| ![Launcher](screenshots/launcher.png) | ![Theme switcher](screenshots/themes.png) |
| **Clock and calendar** | **The same desktop, another wallpaper** |
| ![Clock and calendar](screenshots/clock.png) | ![Another theme](screenshots/other.png) |
| **File manager** | **Look inside a photo, and make it your theme** |
| ![File manager](screenshots/files.png) | ![A photo opened with Space](screenshots/peek.png) |

## Features

- **One wallpaper, one theme.** Choosing a wallpaper builds a palette from it and recolours the bar, launcher, terminal, notifications, file manager and more, without logging out.
- **Over 220 wallpapers, ready to use.** Each one already has its theme, sorted by colour in the theme switcher.
- **A Settings app made for it.** `Super` + `I`: drag the gap between two windows and your real windows move with it. Everything has an undo, and holding one button shows how it was before. [More](#settings)
- **Look inside any file.** Press `Space` in the file manager: photos open large, films play, code is coloured, and a folder shows what fills it. One more key turns the photo into your theme. [More](#files)
- **Shortcuts you can change by clicking.** Press `Super` + `/`, click a shortcut and press the new keys. Add your own for any program, website or command.
- **See every window at once.** `Super` + `O` or three fingers up shows all workspaces. Type to find a window, or drag it to another workspace.
- **Notifications that take you there.** `Super` + `N` lists what you missed. Click one, even hours later, and you are in that chat, browser tab or terminal.
- **Everyday tools on a key.** Film the screen, copy the text out of any picture, search emojis, pick a colour, reuse something you copied earlier.
- **Custom Quickshell panels.** Control panel, Wi-Fi, clock and calendar with a timer, wallpaper picker, film library, volume and brightness display, lock screen and screensaver.
- **Safe when you walk away.** It locks when idle and before sleep, and warns when the battery is low.
- **Claude Code from your phone.** With [away mode](#away-mode), the computer stays awake while you are out, and you carry on from the Claude app.
- **Easy to leave again.** One command updates it, one command removes it and brings your old files back.
- **Easy to read.** Hyprland is set up in Lua, one short file per part, and `Super` + `/` lists every shortcut.

| Part | Used here |
| --- | --- |
| Compositor | [Hyprland](https://hypr.land), Lua config |
| Bar | Waybar |
| Panels, lock screen, screensaver | [Quickshell](https://quickshell.org) |
| Launcher | Rofi |
| Notifications | Quickshell, with Dunst as a spare |
| Terminal and prompt | Kitty, Starship |
| File manager | Dolphin, with its own look and Peek |
| Video | mpv |
| Wallpaper | awww |
| Idle handling, night light | hypridle, hyprsunset |
| Clipboard history, screenshots | cliphist, grim, slurp |
| Filming, text from the screen, emojis | wf-recorder, tesseract, rofi-emoji |
| Editor, optional | Neovim ([LazyVim](https://www.lazyvim.org)) |

## Installation

You need Arch Linux, or a distribution based on it, and a Hyprland version that reads `hyprland.lua`. It was made on Hyprland 0.57.

```sh
sudo pacman -Syu --needed git      # a minimal Arch does not have git yet; this also updates the system
git clone --depth 1 https://github.com/Kaleab-Mezgebu/dotfiles.git ~/dotfiles
cd ~/dotfiles
./install.sh --dry-run      # only shows what would change
./install.sh                # installs; asks before each step
```

Then log out (or restart, if the installer says so) and choose **Hyprland (uwsm-managed)** on the login screen. Without a login screen, run `uwsm start hyprland-uwsm.desktop` from a text console.

| Option | Effect |
| --- | --- |
| `--dry-run` | Show which files would change, and stop |
| `--files` | Skip the packages |
| `--nvim` | Also install the Neovim setup |
| `--update` | First get the newest version |
| `--yes` | Don't ask |

What the installer does:

1. Installs the missing packages from [`packages/pacman.txt`](packages/pacman.txt) with `pacman -Syu`, which also updates the system, and the driver packages for your [graphics card](#graphics-cards). The [cursor theme](packages/aur.txt) comes from the AUR and is optional.
2. Copies `config/` to `~/.config` and `local/` to `~/.local`. **Files it replaces are kept** in `~/dotfiles-backup-<date>`.
3. Adds the wallpapers to `~/Pictures/Wallpapers` and makes a theme for each. This takes a minute or two.
4. Builds a few small plugins that let Dolphin and other KDE apps follow the theme.
5. Turns on four user services: idle handling, the battery warning, notifications and password prompts.

Apart from the packages, nothing outside your home folder is touched. Running it again is safe, and what you chose in the Settings app stays.

**To update later,** run `~/dotfiles/install.sh --update`. It shows what is new and keeps a copy of every file it replaces. **To remove everything,** see [Going back](#going-back).

> [!NOTE]
> The network and Bluetooth buttons need their system services. If they are not running yet:
> `sudo systemctl enable --now NetworkManager bluetooth`. Use only one network manager at a time.

> [!WARNING]
> So far this has only been used on one laptop with Intel graphics. The installer, the update and the removal were tested on a fresh Arch in a virtual machine. The steps for AMD and NVIDIA cards have not been tried on real ones yet. If something goes wrong on yours, please open an issue.

## Settings

![Settings, with the gaps being changed](screenshots/settings.png)

Press `Super` + `I`, or open *Settings* from the app launcher. Changes show at once, and typing searches everything.

- **Windows, theme and motion:** gaps, corners, borders, blur, tiling, how springy windows are, or a new theme every day.
- **Screens:** drag them to where they stand. A new resolution goes back by itself after 15 seconds, unless you keep it.
- **Night light** at your own times or with the sun, worked out on your computer without looking anything up online.
- **Idle and lock:** drag each step along a line of time, and try all 20 idle screens.
- **Sound, keyboard languages, mouse, clock and default apps.**

`Ctrl` + `Z` undoes, and *This computer* lists all you changed, with a way back for each. Your choices are kept in `~/.config/hypr/settings.json`, which the installer never touches.

## Files

`Super` + `E` opens the file manager. It is Dolphin, so copying, undo and the trash work as you know them, with a new face and a few extras:

| Do this | And |
| --- | --- |
| `Space` on a file | Look inside without opening it: photos, films, music, PDFs, code, notes, fonts, archives |
| `Space` on a folder | See how big it is and what fills it |
| Arrow keys | The next file; `Page Down` turns the pages of a PDF |
| `T` on a photo | Make it your wallpaper and theme. The dots show the colours you will get; `T` again puts the old one back |
| `Enter` / `Esc` | Open it / close the look inside |
| Right-click a folder | Give it a colour. The colours belong to the theme and change with it |
| Right-click in the sidebar | Show or hide places, such as the network and recent files |

## First steps

- **Your own changes** go in `~/.config/hypr/user.lua`. The installer never touches it, and only what you choose in Settings wins over it. For example:

  ```lua
  hl.bind("SUPER + F12", hl.dsp.exec_cmd("kitty btop"))
  hl.window_rule({ match = { class = "^steam$" }, workspace = "9" })
  ```
- **More wallpapers** go in `~/Pictures/Wallpapers`. Press `Super` + `W` to choose one.
- **The prompt and welcome picture** are up to you. To use them, add these lines to the end of `~/.bashrc`:

  ```sh
  eval "$(starship init bash)"
  fastfetch
  ```
- **Films** are found in `~/Movies`, `~/Videos` and `~/Downloads`. The list is at the top of [`library.py`](config/quickshell/movies/library.py).
- **Ask Claude** (`Super` + `A`) only works with [Claude Code](https://claude.com/claude-code) installed and signed in. Without it, the shortcut just says so.
- **Out of the house?** Claude Code users can keep working from their phone, see [Away mode](#away-mode).

## Keybindings

`Super` is the Windows key. These are the keys you start with. **To change them, press `Super` + `/`**, or open *Shortcuts* from the app launcher:

- Click a shortcut and press the new keys. It works at once.
- If the keys are taken, you can swap the two or turn the other one off.
- **Add your own** opens any program, website or command.
- **Undo** and **Reset all** bring the old keys back.

![Changing a shortcut](screenshots/shortcuts.png)

Your changes are kept in `~/.config/hypr/shortcuts.conf`, which the installer never touches. The keys you start with are set in [`keys.lua`](config/hypr/keys.lua) and [`panels.lua`](config/hypr/panels.lua).

| Keys | Action |
| --- | --- |
| `Super` + `/` | **See and change all shortcuts** |
| `Super` + `I` | **Settings** |
| `Super` + `Return` | Terminal |
| `Super` + `D` | App launcher |
| `Super` + `E` | File manager |
| `Super` + `V` | Browser |
| `Super` + `M` | Control panel |
| `Super` + `W` | Theme switcher |
| `Super` + `T` | Wallpaper picker |
| `Super` + `O` | Overview of all windows |
| `Super` + `N` | Notifications you missed |
| `Super` + `F` | Films |
| `Super` + `L` | Lock the screen |
| `Super` + `Shift` + `L` | Log out, after asking |
| `Print` or `Super` + `Shift` + `S` | Screenshot of an area, saved and copied |
| `Shift` + `Print` | Screenshot of the whole screen |
| `Super` + `Shift` + `V` | Clipboard history |
| `Super` + `.` | Emojis: `Enter` types it, `Shift` + `Enter` adds several |
| `Super` + `Shift` + `T` | Copy the text in an area of the screen |
| `Super` + `Shift` + `R` | Film an area; again to stop |
| `Super` + `Ctrl` + `R` | Film the whole screen; again to stop |
| `Super` + `Shift` + `C` | Pick a colour |

<details>
<summary><b>Windows and workspaces</b></summary>

| Keys | Action |
| --- | --- |
| `Super` + `C` | Close window |
| `Super` + `Q` | Toggle floating |
| `Super` + `P` | Toggle pseudo-tiling |
| `Super` + `J` | Toggle split direction |
| `Super` + arrow keys | Move focus |
| `Super` + `Shift` + arrow keys | Move window |
| `Super` + `Ctrl` + arrow keys | Resize window |
| `Super` + left / right mouse drag | Move / resize window |
| `Super` + `Shift` + `F` | Fullscreen |
| `Super` + `Ctrl` + `F` | Maximize, keeping the bar |
| `Alt` + `Tab` | Next window |
| `Super` + `G`, then `Super` + `Tab` | Group windows as tabs, next tab |
| `Super` + `1`–`0` | Go to workspace 1–10 |
| `Super` + `Shift` + `1`–`0` | Move window to workspace 1–10 |
| `Super` + scroll, or three fingers sideways | Previous / next workspace |
| Three fingers up | Overview of all windows |
| `Super` + `S` | Toggle scratchpad |
| `Super` + `Shift` + `M` | Move window to scratchpad |

</details>

Left alone, the computer shows a screensaver after 5 minutes, locks after 10, turns the screen off after 11 and sleeps after 30. Change this in Settings, under *Idle and lock*.

There are 20 screensavers, all in the colours of your wallpaper. Try them in Settings, or see them full screen and pick one with `Enter`: `~/.config/quickshell/idle/show.sh`.

## Graphics cards

The installer finds your card and adds what it needs:

| Card | What happens |
| --- | --- |
| Intel, AMD | Works as it is; the Vulkan and video packages are added |
| NVIDIA GTX 16, RTX 20 or newer | Offers NVIDIA's own driver. It always asks first, and you restart afterwards |
| Older NVIDIA | Uses the open driver that comes with Linux. For others, see the [Arch wiki](https://wiki.archlinux.org/title/NVIDIA) |
| Virtual machine | Blur, shadows and animations are turned off. Turn on 3D acceleration in the machine's settings |

**Two cards in one laptop?** Hyprland picks one itself. If it picks the wrong one, see [Multi-GPU](https://wiki.hypr.land/Configuring/Extra/Multi-GPU/) in its wiki.

**Slow computer?** Turn off blur, shadow and animations in Settings, or add this to `~/.config/hypr/user.lua`:

```lua
hl.config({
	decoration = { blur = { enabled = false }, shadow = { enabled = false } },
	animations = { enabled = false },
})
```

## Away mode

For [Claude Code](https://claude.com/claude-code) users: keep working on this computer from your phone. It uses Claude's own [Remote Control](https://code.claude.com/docs/en/remote-control), so you need a Claude plan that includes it; an API key does not work. Everything here is optional, and nothing runs until you switch it on.

1. Sign in once with `claude auth login`, and install the Claude app on your phone with the same account.
2. Choose the projects your phone may reach. Claude asks whether you trust the folder:

   ```sh
   ~/.local/bin/away add ~/projects/my-app
   ```
3. Before you leave, plug in the charger and open **Away Mode** from the launcher (`Super` + `D`). Open it again to switch it off.
4. On your phone, open the Claude app, then **Code**.

While it is on, the computer doesn't sleep, not even with the lid closed, and Claude comes back by itself after a crash or a lost connection. The screen still locks. After a restart, log in once, or closing the lid puts it to sleep.

| Command | What it does |
| --- | --- |
| `~/.local/bin/away on`, `off` | Switch it on or off |
| `~/.local/bin/away status` | What your phone can reach now |
| `~/.local/bin/away remove FOLDER` | Take a folder off the list |

> [!NOTE]
> Anyone who can use your Claude account can reach these folders while away mode is on. It starts Claude in the mode that asks before risky steps, and it refuses your whole home folder. For alerts on your phone, run `/config` in Claude Code and turn on the push options.

## Theming

```sh
cd ~/.config/theme
python3 theme.py apply ~/Pictures/Wallpapers/example.png
python3 theme.py random            # any wallpaper
python3 theme.py random blue       # one from a colour category
```

`palette.py` samples the wallpaper and builds the colours in OKLCH, so text stays readable whatever the hue. `apps.py` has one function per app; remove an app from the `ALL` list at the end to leave its colours alone.

> [!IMPORTANT]
> A theme change also writes to settings outside this repository: the GTK theme and `~/.config/gtk-4.0/gtk.css`, the colours in Code - OSS's `settings.json`, and one preference in Firefox's `user.js`. The installer keeps a copy of the originals in the same backup folder.

These files are generated, so edits to them are lost at the next theme change: `hypr/theme-colors.lua`, `waybar/colors.css`, `rofi/colors.rasi`, `kitty/theme.conf` and `dunst/dunstrc.d/90-theme.conf`.

## Going back

```sh
cd ~/dotfiles
./uninstall.sh --dry-run    # only shows what would happen
./uninstall.sh              # asks first
```

This removes the desktop's files and puts back the ones you had before, including your GTK theme. Nothing is thrown away: what it removes goes to `~/dotfiles-removed-<date>`. Your own `user.lua`, `shortcuts.conf` and `settings.json` stay in `~/.config/hypr`, and so do pictures you added.

The packages stay too, because other programs may need them by now. It lists the ones that were installed for this desktop, so you can remove what you don't want.

## Credits

- The wallpapers were collected from around the web and belong to their makers. If one is yours and you want it credited or removed, open an issue.
- [LazyVim](https://github.com/LazyVim/LazyVim) for the Neovim starter, under [its own licence](extras/nvim/LICENSE).
- [Material Design Icons](https://pictogrammers.com/library/mdi/) for the symbols in the file manager, under the [Apache License 2.0](https://www.apache.org/licenses/LICENSE-2.0).
- [Outfit](https://github.com/Outfitio/Outfit-Fonts), the bundled font, under the [Open Font License](local/share/fonts/outfit/OFL.txt).

## Licence

The code is under the [MIT licence](LICENSE). It does not cover the wallpapers, the Neovim starter or the Outfit font; see [Credits](#credits).

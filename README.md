<div align="center">

<img src="screenshots/hero.webp" alt="One desktop under six wallpapers, each with its own colours" width="100%">

# Hyprland Dotfiles

**Pick a wallpaper. The whole desktop wears it.**

A calm Arch Linux desktop with its own panels, its own small apps, and 219 wallpapers that are already themes.

[Tour](#tour) · [Installation](#installation) · [Settings](#settings) · [Files](#files) · [Apps](#apps) · [Keybindings](#keybindings) · [Theming](#theming) · [Going back](#going-back) · [Support](#support)

</div>

## Tour

Press `Space` to look at a photo. Press `T`, and it becomes your wallpaper, your colours, your desktop. Press `T` again to go back.

![Looking at photos in the file manager and turning them into the theme with one key](screenshots/demo.webp)

<table>
<tr>
<td width="50%" valign="top">
<img src="screenshots/themes.webp" alt="Theme switcher">
<p><b>Themes, sorted by colour</b> · <kbd>Super</kbd> <kbd>W</kbd><br>
The screen takes on each wallpaper's colours while you browse. Nothing to configure, no logging out.</p>
</td>
<td width="50%" valign="top">
<img src="screenshots/overview.webp" alt="Overview of all windows">
<p><b>Every window at once</b> · <kbd>Super</kbd> <kbd>O</kbd><br>
Type to find one, or drag it to another workspace. Three fingers up does the same.</p>
</td>
</tr>
<tr>
<td valign="top">
<img src="screenshots/files.webp" alt="File manager with coloured folders">
<p><b>Files, calm and clear</b> · <kbd>Super</kbd> <kbd>E</kbd><br>
Give a folder a colour with a right-click. The colours belong to the theme and change with it. <a href="#files">More</a></p>
</td>
<td valign="top">
<img src="screenshots/peek.webp" alt="A photo opened with Space">
<p><b>Look inside anything</b> · <kbd>Space</kbd><br>
Films play, code is coloured, PDFs turn their pages, and a folder shows what fills it.</p>
</td>
</tr>
<tr>
<td valign="top">
<img src="screenshots/settings.webp" alt="Settings app">
<p><b>A real Settings app</b> · <kbd>Super</kbd> <kbd>I</kbd><br>
Drag the gap between two windows, and your real windows move with it. Everything has an undo. <a href="#settings">More</a></p>
</td>
<td valign="top">
<img src="screenshots/notifications.webp" alt="List of notifications">
<p><b>Nothing gets lost</b> · <kbd>Super</kbd> <kbd>N</kbd><br>
Click a notification, even hours later, and you are in that chat, browser tab or terminal.</p>
</td>
</tr>
<tr>
<td valign="top">
<img src="screenshots/launcher.webp" alt="App launcher">
<p><b>Launcher</b> · <kbd>Super</kbd> <kbd>D</kbd><br>
Apps, commands and open windows in one place, beside your wallpaper.</p>
</td>
<td valign="top">
<img src="screenshots/clock.webp" alt="Clock, calendar and timer">
<p><b>Clock, calendar, timer</b><br>
Click the clock. In the bar, the seconds run around its border instead of taking up space.</p>
</td>
</tr>
</table>

### Eight small apps, each with one idea to play with

![Clock with a burning candle, Weather, Photos and Calendar](screenshots/apps.webp)

A timer is a candle you can blow out. Breathe on the window in Weather and write in it. Find your photos by colour. [All eight](#apps)

### Screen time, poured into glasses

![A row of glasses, one for each app, filled as high as the time you spent](screenshots/screentime.webp)

Each app has a glass, and it fills up with your time. When the time you gave an app is up, nothing is blocked: the colour slowly leaves the screen. [More](#settings)

### 20 idle screens, drawn live in your colours

![Six of the idle screens: dunes, an eclipse, an aurora, an orbit clock, silk and star trails](screenshots/idle.webp)

### And the small things

- **Copy text out of any picture** with `Super` + `Shift` + `T`, even from a paused video.
- **Continue any film where you stopped.** `Super` + `F` shows you the exact moment.
- **Change any shortcut by clicking it.** `Super` + `/`, then press the new keys. [More](#keybindings)
- **Pack and unpack** in the file manager with one key, with nothing extra to install.
- **Film the screen, search emojis, pick a colour,** or reuse something you copied earlier, each on one key.
- **Windows move like cloth,** and any of them can become tabs with `Super` + `G`.
- **Claude Code from your phone.** The computer stays awake while you are out. [More](#away-mode)
- **Safe when you walk away.** It locks when idle and before sleep, and warns when the battery is low.
- **Easy to leave.** One command updates it. One command removes it and brings your old files back.

<details>
<summary><b>What it is made of</b></summary>

| Part | Used here |
| --- | --- |
| Compositor | [Hyprland](https://hypr.land), Lua config |
| Bar | Waybar |
| Panels, small apps, lock screen, screensaver | [Quickshell](https://quickshell.org) |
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

Hyprland is set up in Lua, one short file per part.

</details>

## Installation

You need Arch Linux, or a distribution based on it, and a Hyprland version that reads `hyprland.lua`. It was made on Hyprland 0.57.

```sh
sudo pacman -Syu --needed git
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
5. Turns on a few user services: idle handling, the battery warning, notifications, password prompts, screen time and alarms.

Apart from the packages, nothing outside your home folder is touched. Running it again is safe, and what you chose in the Settings app stays.

**To update later,** run `~/dotfiles/install.sh --update`. It shows what is new and keeps a copy of every file it replaces. **To remove everything,** see [Going back](#going-back).

> [!NOTE]
> The network and Bluetooth buttons need their system services. If they are not running yet:
> `sudo systemctl enable --now NetworkManager bluetooth`. Use only one network manager at a time.

> [!WARNING]
> So far this has only been used on one laptop with Intel graphics. The installer, the update and the removal were tested on a fresh Arch in a virtual machine. The steps for AMD and NVIDIA cards have not been tried on real ones yet. If something goes wrong on yours, please open an issue.

## Settings

Press `Super` + `I`, or open *Settings* from the app launcher. Changes show at once, and typing searches everything.

- **Windows, theme and motion:** gaps, corners, borders, blur, tiling, how windows bend (like cloth, rubber, jelly, water, honey or paper), or a new theme every day.
- **Screens:** drag them to where they stand. A new resolution goes back by itself after 15 seconds, unless you keep it.
- **Night light** at your own times or with the sun, worked out on your computer without looking anything up online.
- **Idle and lock:** drag each step along a line of time, and try all 20 idle screens.
- **Sound, keyboard languages, mouse, clock and default apps.**

*Screen time* shows your day as a row of glasses, one for each app: the longer you use it, the fuller it gets. The week is seven glasses with your apps in layers. Nothing is ever blocked: when the time you gave an app is up, the colour slowly leaves the screen. It is counted only on your computer (`~/.local/state/screen-time`), window titles are never kept, and one switch turns it off.

`Ctrl` + `Z` undoes, and *This computer* lists all you changed, with a way back for each. Your choices are kept in `~/.config/hypr/settings.json`, which the installer never touches.

## Files

`Super` + `E` opens the file manager. It is Dolphin, so copying, undo and the trash work as you know them, with a new face and a few extras:

| Do this | And |
| --- | --- |
| `Space` on a file | Look inside without opening it: photos, films, music, PDFs, code, notes, fonts, archives |
| `Space` on a folder | See how big it is and what fills it |
| Arrow keys | The next file; `Page Down` turns the pages of a PDF |
| `T` on a photo | Make it your wallpaper and theme. The dots show the colours you will get; `T` again puts the old one back |
| `U` on an archive | Unpack it, next to where it is. Or right-click and *Unpack*. Works with zip, rar, 7z, tar and more, also with several at once |
| `Z` on a folder or several files | Pack them into one zip. Or right-click and *Pack*, or *Pack with Password* |
| `Enter` / `Esc` | Open it / close the look inside |
| Right-click a folder | Give it a colour. The colours belong to the theme and change with it |
| Right-click in the sidebar | Show or hide places, such as the network and recent files |

## Apps

Open them from the launcher. They take the colours of your theme, and what you throw away comes back with *Undo*. `F1` shows the keys of the app you are in.

| App | What it does |
| --- | --- |
| **Calculator** · `Super` + `K` | Sums on a sheet of paper. Pull any number sideways and every answer follows. Units, percentages and dates work, and a line with `x` becomes a curve |
| **Clock** | Pull the daylight across the world map. Alarms for today, any date or every weekday you choose. The timer is a candle, for seconds or for days: click it to blow it out |
| **Weather** | A window with the real sky behind it. Hold the mouse on the glass to breathe on it, write in it, and pull the week to see the sky change |
| **Notes** · `Super` + `Shift` + `N` | Plain text files in `~/Documents/Notes`. Lists you can tick, and lines that work themselves out |
| **Calendar** | Write *Lunch with Sara friday 13:00*, or fill in the form beside it. Colours, repeats, reminders and search. Scroll to go from the year into a day |
| **Photos** | Your pictures by month, album or colour. `C` lets a picture's colours drop out, `T` makes it your theme, `E` corrects it and keeps a copy |
| **Recorder** | Every recording is drawn by its own sound, and you turn it like a record. Marks, cutting, cleaning away the hiss, and recording what the computer plays |
| **Camera** | Photos, films, and a strip of four like from a photo booth, also in the colours of your theme |

Your plans, alarms and settings stay in `~/.local/share/desktop-apps`. Only Weather goes online: it asks [Open-Meteo](https://open-meteo.com) about the town you type, and never looks up where you are. Alarms and reminders ring while the computer is on, not while it sleeps.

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

![All shortcuts, ready to be changed](screenshots/shortcuts.webp)

Your changes are kept in `~/.config/hypr/shortcuts.conf`, which the installer never touches. The keys you start with are set in [`keys.lua`](config/hypr/keys.lua) and [`panels.lua`](config/hypr/panels.lua).

| Keys | Action |
| --- | --- |
| `Super` + `/` | **See and change all shortcuts** |
| `Super` + `I` | **Settings** |
| `Super` + `Return` | Terminal |
| `Super` + `D` | App launcher |
| `Super` + `E` | File manager |
| `Super` + `K` | Calculator |
| `Super` + `Shift` + `N` | Write a note |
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
| `Super` + `G`, then `Super` + `Tab` | Group windows as tabs, next tab. With `Shift`: the one before |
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

This removes the desktop's files and puts back the ones you had before, including your GTK theme. Nothing is thrown away: what it removes goes to `~/dotfiles-removed-<date>`. Your own `user.lua`, `shortcuts.conf` and `settings.json` stay in `~/.config/hypr`, and so do your notes, plans, recordings and pictures.

The packages stay too, because other programs may need them by now. It lists the ones that were installed for this desktop, so you can remove what you don't want.

## Support

This desktop is free, and it stays free. If it makes your day a little nicer, you can help me keep working on it. My Ethereum address:

```
0xEb0A5406Efa13a562A9114fd88B61647A048C34b
```

A star or a kind word helps too. Thank you.

## Credits

- The wallpapers were collected from around the web and belong to their makers. [The ones known so far](CREDITS.md) are credited by name. If one is yours, open an issue and it will be credited or removed.
- The green Porsche in the pictures is by [Singer Vehicle Design](https://singervehicledesign.com).
- [LazyVim](https://github.com/LazyVim/LazyVim) for the Neovim starter, under [its own licence](extras/nvim/LICENSE).
- Weather data by [Open-Meteo](https://open-meteo.com), under [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/). The world map in Clock is drawn from [Natural Earth](https://www.naturalearthdata.com), which is in the public domain.
- [Material Design Icons](https://pictogrammers.com/library/mdi/) for the symbols in the file manager, under the [Apache License 2.0](https://www.apache.org/licenses/LICENSE-2.0).
- [Outfit](https://github.com/Outfitio/Outfit-Fonts), the bundled font, under the [Open Font License](local/share/fonts/outfit/OFL.txt).

## Licence

The code is under the [MIT licence](LICENSE). It does not cover the wallpapers, the Neovim starter or the Outfit font; see [Credits](#credits).

# App window rules reference

Rules collected from niri and Hyprland configs and docs, kept in their original syntax. They are not converted to
Umbriel and they are not applied by the image. Convert one to a `[[window_rule]]` in
`includes.container/etc/xdg/umbriel/config.toml` when you need it.

## Steam

Steam opens its client, dialogs, notifications and games as separate windows. The patterns below recur in several
configs.

### niri

Float every Steam window except the main one (the main window title is `Steam` or `steam`):

```kdl
window-rule {
    match app-id="steam"
    exclude title=r#"^[Ss]team$"#
    open-floating true
}
```

Move notification toasts to a corner and keep them from taking focus. The niri docs list the position rule; the
`open-focused false` line comes from a user config:

```kdl
window-rule {
    match app-id="steam" title=r#"^notificationtoasts_\d+_desktop$"#
    default-floating-position x=10 y=10 relative-to="bottom-right"
    open-focused false
}
```

Float the settings window:

```kdl
window-rule {
    match app-id="steam" title=r#"^(Steam Settings)$"#
    open-floating true
}
```

Tile games and keep them out of floating and fullscreen states:

```kdl
window-rule {
    match app-id=r#"^steam_app_.*$"#
    match app-id="cs2"
    match app-id="tf_linux64"
    open-floating false
    open-fullscreen false
}
```

Source: `https://niri-wm.github.io/niri/Application-Issues.html` (notifications) and the `PandorasFox/dots` niri config.

### Hyprland

```ini
windowrule = float true, match:title Friends List, match:class steam
windowrule = rounding 10, match:class steam
windowrule = immediate true, match:class steam_app_[0-9]+     # allow tearing in games
windowrule = idle_inhibit always, match:class steam_app_[0-9]+ # no idle while playing
```

Older syntax from forum posts:

```ini
windowrulev2 = float,class:^(steam)$,title:^(?!Steam$).*
windowrulev2 = float,class:^(steam)$,title:^(Friends List)$
windowrulev2 = minsize 280 635, class:^(steam)$
windowrule = fullscreen, content:game
windowrule = immediate, content:game
```

Source: `caelestia-dots/caelestia` `hypr/hyprland/rules.conf`, `forum.hypr.land/t/window-rule-for-games/988` and
`github.com/hyprwm/Hyprland/issues/4976`.

### Known Steam problems

- Context menus close at once under niri when the client window is forced to float (`niri-wm/niri` issue 4532).
- A black Steam window: turn off GPU accelerated rendering in web views under Settings, Interface, or start Steam with
  `-system-composer`.
- Fullscreen games: run them through `gamescope -f -w W -h H -W W -H H --force-grab-cursor --backend sdl -- <game>`.

## Picture in picture

niri:

```kdl
window-rule {
    match app-id=r#"firefox$"# title="^Picture-in-Picture$"
    open-floating true
}
```

Hyprland:

```ini
windowrule = float true, match:title Picture(-| )in(-| )[Pp]icture
windowrule = pin true, match:title Picture(-| )in(-| )[Pp]icture
windowrule = keep_aspect_ratio true, match:title Picture(-| )in(-| )[Pp]icture
windowrule = move 100%-w-2% 100%-w-3%, match:title Picture(-| )in(-| )[Pp]icture
```

## Password managers and screen capture

niri hides these windows from screen capture. The first rule is the commented example of the niri default config.

```kdl
window-rule {
    match app-id=r#"^org\.keepassxc\.KeePassXC$"#
    match app-id=r#"^org\.gnome\.World\.Secrets$"#
    block-out-from "screen-capture"
}

window-rule {
    match app-id="Bitwarden"
    block-out-from "screencast"
}
```

## Floating utilities

Hyprland, from `caelestia-dots/caelestia`:

```ini
windowrule = float true, match:class blueman-manager
windowrule = float true, match:class org\.pulseaudio\.pavucontrol
windowrule = float true, match:class nwg-look
windowrule = float true, match:class org\.gnome\.Settings
windowrule = float true, match:class yad
windowrule = float true, match:class zenity
windowrule = float true, match:class org\.gnome\.FileRoller
windowrule = float true, match:class imv
windowrule = float true, match:class feh
windowrule = float true, match:class wev
windowrule = float true, match:title (Select|Open)( a)? (File|Folder)(s)?
windowrule = float true, match:title File (Operation|Upload)( Progress)?
windowrule = float true, match:title .* Properties
windowrule = float true, match:title Save As
```

## Workspace placement

niri, from `PandorasFox/dots`:

```kdl
window-rule {
    match app-id=r#"^org\.telegram\.desktop$"#
    match app-id="discord"
    exclude title="^Media viewer$"
    open-on-workspace "<workspace name>"
}
```

Hyprland:

```ini
windowrule = workspace special:communication, match:class discord|equibop|vesktop|whatsapp
windowrule = workspace special:music, match:class feishin|Spotify|Supersonic|Cider|com.github.th_ch.youtube_music
```

## Fixed-size apps

niri:

```kdl
window-rule {
    match app-id="org.gnome.Calculator"
    max-width 690
    default-column-width { fixed 560; }
    default-window-height { fixed 700; }
}

window-rule {
    match app-id="obsidian"
    default-column-width { fixed 1080; }
}
```

## Toolkit workarounds

- WezTerm, when its window never shows up under a scrolling layout:

  ```kdl
  window-rule {
      match app-id=r#"^org\.wezfurlong\.wezterm$"#
      default-column-width {}
  }
  ```

- Rounded corners with black pixels on GTK 3 surfaces: set the surface opacity to `0.99`.
- Electron 39 and later: pass `--ozone-platform=wayland` when the app does not default to Wayland.
- JetBrains IDEs: add `-Dawt.toolkit.name=WLToolkit` to the custom VM options.
- Java apps that show blank under xwayland-satellite: set `_JAVA_AWT_WM_NONREPARENTING=1`.
- Zen Browser screencasts: set `widget.dmabuf.force-enabled` to `true` in `about:config`.

## Xwayland popups

Hyprland, from `caelestia-dots/caelestia`:

```ini
windowrule = no_dim true, match:xwayland 1, match:title win[0-9]+
windowrule = no_shadow true, match:xwayland 1, match:title win[0-9]+
windowrule = rounding 10, match:xwayland 1, match:title win[0-9]+
```

## 1Password

Hyprland: float the main window and Quick Access, and let it ignore size limits.

```ini
windowrulev2 = float,class:(1password)
windowrulev2 = nomaxsize,class:(1password)
windowrulev2 = float,title:^(Quick Access — 1Password)$
windowrulev2 = nomaxsize,title:^(Quick Access — 1Password)$
windowrulev2 = stayfocused, setprop, allowsinput [1], class:^(1Password)$, title:^(Quick Access — 1Password)$
```

niri:

```kdl
window-rule {
    match app-id="1password"
    open-floating true
    block-out-from "screen-capture"
}
```

Quick Access needs a keybind that runs `1password --quick-access`; its own shortcut does not work on Wayland.

## Firefox and forks

niri, LibreWolf (the `Library` and `About` windows float with Picture-in-Picture):

```kdl
window-rule {
    match app-id=r#"librewolf$"# title="^Picture-in-Picture$"
    match app-id=r#"librewolf$"# title="^Library$"
    match app-id=r#"librewolf$"# title="About LibreWolf"
    open-floating true
}
```

Hyprland:

```ini
windowrule = float, class:^(firefox)$,title:^(Library)$
windowrule = float, class:^(LibreWolf)$,title:^(Picture-in-Picture)$
windowrule = pin,class:^(LibreWolf)$,title:^(Picture-in-Picture)$
```

## Zed

niri: Zed uses the app ID `dev.zed.Zed` (`dev.zed.Zed-Dev` for the dev channel).

```kdl
window-rule {
    match app-id=r#"^(zen-beta|dev\.zed\.Zed)$"#
    opacity 0.98
    default-column-width { proportion 0.75; }
}
```

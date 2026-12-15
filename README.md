# herdr-agent-logos

Vendor logos in front of agent names in the [herdr](https://herdr.dev) sidebar, so you can tell Claude from Codex at a glance.

![Claude, Codex, Antigravity and Pi in the herdr sidebar, each with its logo](assets/sidebar.png)

It is one bash script. It runs no background process and does not edit your `config.toml`.

## What you get

The logos are Nerd Font glyphs, as in the screenshot above. GitHub cannot display those glyphs, so the table names them. The last column is what you see instead when no installed Nerd Font has the glyph.

| Agent (herdr id) | Logo | Without a Nerd Font |
|---|---|---|
| `claude` | Claude logo (`cod-claude`, U+EC82) | 🟠 |
| `codex` | OpenAI logo (`cod-openai`, U+EC81) | 🟢 |
| `cursor` | Cursor logo (`cod-cursor`, U+EC5C) | 🔷 |
| `copilot` | Copilot logo (`cod-copilot`, U+EC1E) | 🐙 |
| `gemini`, `agy` | Google "G" (`md-google`, U+F02AD) | 🔵 |
| `pi` | π (`md-pi`, U+F03FF) | 🟣 |
| `opencode` | the letter `O` | `O` |
| every other agent | robot (`md-robot`, U+F06A9) | 🤖 |

Nerd Fonts has no logo for Gemini, Antigravity, OpenCode or Pi, so those use the closest glyph.

## Requirements

- herdr 0.9.0 or newer
- `bash` and `jq`
- Optional, for logos instead of emoji:
  - a Nerd Font as your terminal font. The Claude, OpenAI and Cursor logos need a recent release: 3.5.1 has them, 3.4.0 does not.
  - `fc-list` (fontconfig), which the plugin uses to check your fonts. macOS does not ship it: `brew install fontconfig`.

Without a Nerd Font, or without `fc-list`, you get the emoji column. Nothing is installed for you.

## Install

```sh
herdr plugin install teiyou416/herdr-agent-logos
herdr plugin action invoke herdr-agent-logos.refresh
```

The second command tags the agents that are already running. Agents you start later are tagged when herdr detects them, and every running agent is tagged again when herdr starts.

The logo is part of the agent's display name, so it shows wherever your sidebar rows use the `agent` token. herdr's default rows do.

## Configure

Configuration is optional. Create `icons.conf` in the plugin's config directory:

```sh
cp icons.conf.example "$(herdr plugin config-dir herdr-agent-logos)/icons.conf"
```

```ini
# auto (default): Nerd Font logo when an installed Nerd Font has it, else emoji
# nerd: always Nerd Font logos    emoji: always emoji
mode=auto

# Any text as the icon for one agent. The key is herdr's agent id.
icon.claude=C

# Icon for agents without an entry of their own.
icon.other=*
```

Run `herdr plugin action invoke herdr-agent-logos.refresh` after you change the file or your fonts.

## Actions

| Action | What it does |
|---|---|
| `herdr-agent-logos.refresh` | Checks your fonts again, tags every running agent, and prints which icon each agent gets. |
| `herdr-agent-logos.clear` | Removes every logo this plugin set. Names set by other plugins are left alone. |

The output of an action is in `herdr plugin log list --plugin herdr-agent-logos`.

## Troubleshooting

**A logo shows as a box or a question mark.** The terminal has not loaded the new font. Quit the terminal and open it again; closing the window is not enough on macOS.

**A logo shows as a random CJK character.** Another font claims the same Private Use Area codepoint, and your terminal picked that font. This happens when the Nerd Font is installed but is not your terminal font. Use the Nerd Font as the terminal font, or set `mode=emoji`.

**You get emoji although your Nerd Font is new.** The plugin could not find the glyph with `fc-list`. Install fontconfig, or set `mode=nerd` to skip the check.

**A new agent gets no logo.** Look at `herdr plugin log list --plugin herdr-agent-logos`. Each run prints the pane it tagged.

## Uninstall

Run these in order. The `clear` action only works while the plugin is installed.

```sh
herdr plugin action invoke herdr-agent-logos.clear
herdr plugin uninstall herdr-agent-logos
```

herdr keeps the plugin's config and state directories. Delete them by hand if you want nothing left.

## Limits

- Tested on macOS with Terminal.app and JetBrainsMono Nerd Font. Linux is untested.
- The plugin checks whether a Nerd Font with the glyph is installed. It cannot see which font your terminal uses.
- The logo replaces the agent's display name. If another plugin sets the display name too, the two will overwrite each other.
- Logos are single-color glyphs. They take the color your sidebar gives the `agent` token.

## License

MIT

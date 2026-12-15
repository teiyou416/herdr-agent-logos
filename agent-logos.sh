#!/usr/bin/env bash
# herdr-agent-logos: put a vendor logo in front of each agent's name in the
# herdr sidebar.
#
# herdr has no per-agent icon token, but it keeps a display-only agent name
# per pane. This script sets that name to "<icon> <agent>" with
#   herdr pane report-metadata <pane> --source herdr-agent-logos --display-agent ...
# The value is stored under this plugin's own source id, so "clear" removes
# only what this plugin wrote.
#
# Icons are Nerd Font glyphs when an installed Nerd Font has them, and emoji
# otherwise. See README.md for the config file.
#
# Usage: agent-logos.sh startup   re-detect fonts, tag every running agent, warn once if logos are missing
#        agent-logos.sh pane      tag the pane in $HERDR_PANE_ID (pane.agent_detected event)
#        agent-logos.sh refresh   re-detect fonts, tag every running agent, print what is used
#        agent-logos.sh clear     remove every logo this plugin set
set -u

H="${HERDR_BIN_PATH:-herdr}"
SRC="herdr-agent-logos"
HERE="$(cd "$(dirname "$0")" && pwd)"
CONF_DIR="${HERDR_PLUGIN_CONFIG_DIR:-$HERE}"
STATE_DIR="${HERDR_PLUGIN_STATE_DIR:-$HERE/.state}"
CONF="$CONF_DIR/icons.conf"
CACHE="$STATE_DIR/glyphs"     # one line per codepoint: "<HEX> <1|0>"
mkdir -p "$STATE_DIR" 2>/dev/null

if ! command -v jq >/dev/null 2>&1; then
  echo "herdr-agent-logos: jq is required but was not found in PATH" >&2
  exit 0
fi

# ---- built-in icons: agent id -> "<codepoint>|<UTF-8 bytes of the Nerd Font glyph>|<emoji fallback>"
# An empty codepoint means there is no glyph: the last field is used in every mode.
# The Claude, OpenAI and Cursor glyphs need a recent Nerd Fonts release
# (3.5.1 has them, 3.4.0 does not).
table_for() {
  case "$1" in
    claude)   echo 'EC82|\xee\xb2\x82|🟠' ;;          # cod-claude
    codex)    echo 'EC81|\xee\xb2\x81|🟢' ;;          # cod-openai
    cursor)   echo 'EC5C|\xee\xb1\x9c|🔷' ;;          # cod-cursor
    copilot)  echo 'EC1E|\xee\xb0\x9e|🐙' ;;          # cod-copilot
    gemini)   echo 'F02AD|\xf3\xb0\x8a\xad|🔵' ;;     # md-google
    agy)      echo 'F02AD|\xf3\xb0\x8a\xad|🔵' ;;     # Antigravity CLI is Google's: md-google
    pi)       echo 'F03FF|\xf3\xb0\x8f\xbf|🟣' ;;     # md-pi
    opencode) echo '|O|O' ;;                          # no glyph: a plain letter
    *)        echo 'F06A9|\xf3\xb0\x9a\xa9|🤖' ;;     # every other agent: md-robot
  esac
}
# Agents whose glyph is checked against the installed fonts. "other" stands
# for the generic robot.
CHECKED="claude codex cursor copilot gemini agy pi other"

conf_get() {  # $1 = key; prints the last value set for it
  [ -f "$CONF" ] || return 0
  sed -n "s/^[[:space:]]*$1[[:space:]]*=[[:space:]]*//p" "$CONF" | tail -n 1
}

HAVE_FC=0
command -v fc-list >/dev/null 2>&1 && HAVE_FC=1

# Does an installed Nerd Font contain this codepoint? Returns 2 when it cannot
# be checked (no fc-list).
# Only Nerd Font families count. Other fonts use the same Private Use Area
# codepoints for unrelated glyphs: on macOS, Hannotate, HanziPen and LastResort
# all claim U+EC82.
glyph_installed() {
  [ "$HAVE_FC" = 1 ] || return 2
  fc-list ":charset=$(printf '%s' "$1" | tr 'A-Z' 'a-z')" family 2>/dev/null \
    | grep -q -i -E 'nerd font|symbols nerd|(^|[ ,])NFM?([ ,]|$)'
}

refresh_cache() {
  local a cp v
  : > "$CACHE.tmp"
  for a in $CHECKED; do
    cp=$(table_for "$a" | cut -d'|' -f1)
    [ -n "$cp" ] || continue
    # When fonts cannot be checked, treat the glyph as missing: emoji always shows.
    if glyph_installed "$cp"; then v=1; else v=0; fi
    printf '%s %s\n' "$cp" "$v" >> "$CACHE.tmp"
  done
  mv "$CACHE.tmp" "$CACHE"
}

glyph_ok() {  # $1 = codepoint; reads the cache, building it first if needed
  [ -f "$CACHE" ] || refresh_cache
  awk -v c="$1" '$1 == c { print $2 }' "$CACHE" | grep -q 1
}

is_builtin() {
  case "$1" in claude|codex|cursor|copilot|gemini|agy|pi|opencode) return 0 ;; esac
  return 1
}

icon_for() {  # $1 = agent id
  local over mode row cp nerd emoji
  over=$(conf_get "icon.$1")
  if [ -z "$over" ] && ! is_builtin "$1"; then over=$(conf_get "icon.other"); fi
  if [ -n "$over" ]; then printf '%s' "$over"; return; fi
  row=$(table_for "$1")
  cp=$(printf '%s' "$row" | cut -d'|' -f1)
  nerd=$(printf '%s' "$row" | cut -d'|' -f2)
  emoji=$(printf '%s' "$row" | cut -d'|' -f3)
  if [ -z "$cp" ]; then printf '%s' "$emoji"; return; fi
  mode=$(conf_get mode)
  case "${mode:-auto}" in
    nerd)  printf "$nerd" ;;
    emoji) printf '%s' "$emoji" ;;
    *)     if glyph_ok "$cp"; then printf "$nerd"; else printf '%s' "$emoji"; fi ;;
  esac
}

apply() {  # $1 = pane id, $2 = agent id
  local icon
  icon=$(icon_for "$2")
  [ -n "$icon" ] || return 0
  if "$H" pane report-metadata "$1" --source "$SRC" --display-agent "$icon $2" >/dev/null 2>&1; then
    echo "tagged $1 ($2)"
  else
    echo "herdr-agent-logos: could not tag $1 ($2)" >&2
  fi
}

apply_all() {
  "$H" pane list 2>/dev/null \
    | jq -r '.result.panes[] | select(.agent != null) | "\(.pane_id) \(.agent)"' \
    | while read -r pid agent; do apply "$pid" "$agent"; done
}

missing_list() {
  local out="" a cp
  for a in $CHECKED; do
    cp=$(table_for "$a" | cut -d'|' -f1)
    [ -n "$cp" ] || continue
    glyph_ok "$cp" || out="$out $a"
  done
  printf '%s' "${out# }"
}

# Tell the user once when logos are missing. The same set of missing logos is
# reported only once.
maybe_notify() {
  local mode miss mark body
  mode=$(conf_get mode)
  [ "${mode:-auto}" = auto ] || return 0
  miss=$(missing_list)
  if [ -z "$miss" ]; then rm -f "$STATE_DIR/notified"; return 0; fi
  mark="$miss|fc=$HAVE_FC"
  [ -f "$STATE_DIR/notified" ] && [ "$(cat "$STATE_DIR/notified")" = "$mark" ] && return 0
  printf '%s' "$mark" > "$STATE_DIR/notified"
  if [ "$HAVE_FC" = 1 ]; then
    body="No installed Nerd Font has logos for: $miss. Using emoji instead. Update your Nerd Font to 3.5.1 or newer, restart the terminal, then run the refresh action."
  else
    body="fc-list (fontconfig) was not found, so fonts cannot be checked. Using emoji. Install fontconfig, or set mode=nerd in icons.conf if your terminal font is a recent Nerd Font."
  fi
  "$H" notification show "Agent Logos" --body "$body" --position bottom-left --sound none >/dev/null 2>&1
}

case "${1:-pane}" in
  startup)
    refresh_cache
    maybe_notify
    apply_all
    ;;
  pane)
    pid="${HERDR_PANE_ID:-}"
    if [ -z "$pid" ] && [ -n "${HERDR_PLUGIN_CONTEXT_JSON:-}" ]; then
      pid=$(printf '%s' "$HERDR_PLUGIN_CONTEXT_JSON" | jq -r '[.. | .pane_id? | strings] | first // empty' 2>/dev/null)
    fi
    if [ -z "$pid" ]; then echo "herdr-agent-logos: no pane id in the event" >&2; exit 0; fi
    agent=$("$H" pane get "$pid" 2>/dev/null | jq -r '.result.pane.agent // empty')
    if [ -n "$agent" ]; then apply "$pid" "$agent"; else echo "no agent in $pid"; fi
    ;;
  refresh)
    refresh_cache
    apply_all
    mode=$(conf_get mode)
    echo "mode: ${mode:-auto}   fc-list: $([ "$HAVE_FC" = 1 ] && echo found || echo "not found")"
    for a in claude codex cursor copilot gemini agy pi opencode other; do
      printf '%-9s %s\n' "$a" "$(icon_for "$a")"
    done
    miss=$(missing_list)
    echo "logos missing from installed Nerd Fonts: ${miss:-none}"
    ;;
  clear)
    n=0
    for pid in $("$H" pane list 2>/dev/null | jq -r '.result.panes[].pane_id'); do
      if "$H" pane report-metadata "$pid" --source "$SRC" --clear-display-agent >/dev/null 2>&1; then
        n=$((n + 1))
      fi
    done
    rm -f "$STATE_DIR/notified" "$CACHE"
    echo "Cleared logos on $n pane(s). The plugin is still enabled, so new agents get a logo again. To remove it: herdr plugin uninstall herdr-agent-logos"
    ;;
  *)
    echo "usage: agent-logos.sh startup|pane|refresh|clear" >&2
    exit 2
    ;;
esac
exit 0

#!/usr/bin/env bash
# SessionStart hook: Claude Code's Bash commands run in the flake's dev shell
# (flake.nix), without paying `nix develop`'s ~4 s on each command.
#
# The shell's variables are cached in .direnv/ (ignored), as what `nix
# develop` adds or changes; a variable that extends its value outside the
# shell (PATH, ...) is kept as the extension. The cache is redone when
# flake.nix or flake.lock is newer. Each session's CLAUDE_ENV_FILE then
# sources it before every command. Without Nix it does nothing.
set -euo pipefail

root=${CLAUDE_PROJECT_DIR:-$(git rev-parse --show-toplevel)}
cache=$root/.direnv/claude-devenv.sh

command -v nix >/dev/null || exit 0

if [ ! -s "$cache" ] || [ "$root/flake.nix" -nt "$cache" ] ||
  [ "$root/flake.lock" -nt "$cache" ]; then
  mkdir -p "$root/.direnv"
  # From a bare environment: the session's may hold an older shell (from
  # direnv), and the cache must not lean on what it has.
  # Nix reads the flake's tree with git.
  path=$(dirname -- "$(command -v nix)")
  if command -v git >/dev/null; then path=$path:$(dirname -- "$(command -v git)"); fi
  bare=(HOME="$HOME" USER="${USER:-}" PATH="$path")
  declare -A outer inner
  while IFS= read -r -d '' kv; do outer[${kv%%=*}]=${kv#*=}; done < <(
    env -i "${bare[@]}" env -0
  )
  while IFS= read -r -d '' kv; do inner[${kv%%=*}]=${kv#*=}; done < <(
    env -i "${bare[@]}" nix develop "$root" --command env -0
  )
  tmp=$(mktemp "$cache.XXXXXX")
  {
    echo "# Written by .claude/hooks/devenv.sh from flake.nix; redone when it changes."
    for name in "${!inner[@]}"; do
      case $name in
        # The shell's own and the session's: not the tools'.
        PWD | OLDPWD | SHLVL | _ | TMP | TEMP | TMPDIR | TEMPDIR | NIX_BUILD_TOP | \
          CLAUDE* | DIRENV_* | TERM | SHELL | HOME | USER | LOGNAME) continue ;;
      esac
      value=${inner[$name]}
      if [ "${outer[$name]+set}" ]; then
        old=${outer[$name]}
        [ "$value" = "$old" ] && continue
        if [ -n "$old" ] && [[ $value == *"$old"* ]]; then
          before=${value%%"$old"*}
          after=${value#*"$old"}
          # shellcheck disable=SC2016 # the ${NAME} is for the cache's reader
          printf 'export %s=%s"${%s}"%s\n' "$name" "$(printf %q "$before")" \
            "$name" "$(printf %q "$after")"
          continue
        fi
      fi
      printf 'export %s=%q\n' "$name" "$value"
    done
  } >"$tmp"
  mv "$tmp" "$cache"
fi

if [ -n "${CLAUDE_ENV_FILE:-}" ]; then
  printf '. %q\n' "$cache" >>"$CLAUDE_ENV_FILE"
fi

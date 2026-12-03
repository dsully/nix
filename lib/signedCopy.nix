# signedCopy — home activation script that installs a stable copy of `src` at
# `dst` and signs it with $XCODE_SIGN_IDENTITY. TCC keys Full Disk Access grants
# to the code signature, so a signed stable copy keeps them across rebuilds.
#
# Signature: { lib, src, dst, identifier } -> string (bash)
{
  lib,
  src,
  dst,
  identifier,
}:
# bash
''
  src=${src}
  dst=${lib.escapeShellArg dst}
  want="$src ''${XCODE_SIGN_IDENTITY:-}"

  if [[ ! -x "$dst" || "$(cat "$dst.stamp" 2>/dev/null)" != "$want" ]]; then
    run mkdir -p "$(dirname "$dst")"
    run install -m 755 "$src" "$dst"

    if [[ -z "''${XCODE_SIGN_IDENTITY:-}" ]]; then
      warnEcho "XCODE_SIGN_IDENTITY unset: $dst stays ad-hoc signed; Full Disk Access will reset on rebuild"
    elif run /usr/bin/codesign --force --sign "$XCODE_SIGN_IDENTITY" --identifier ${identifier} "$dst"; then
      [[ -v DRY_RUN ]] || printf '%s' "$want" > "$dst.stamp"
    else
      warnEcho "codesign failed for $dst (keychain locked?)"
    fi
  fi
''

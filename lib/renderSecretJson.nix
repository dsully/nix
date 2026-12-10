{
  lib,
  pkgs,
}: {
  name,
  template,
  merge,
}: let
  managed = (pkgs.formats.json {}).generate "${name}.json" template;
in
  pkgs.writeShellApplication {
    inherit name;
    runtimeInputs = [pkgs.coreutils pkgs.jq];
    text = ''
      target=$1

      umask 077
      mkdir -p -- "$(dirname -- "$target")"

      input=/dev/stdin

      if [[ -e "$target" || -L "$target" ]]; then
        [[ -f "$target" ]] || { echo "Not a regular config file: $target" >&2; exit 1; }
        input=$target
      fi

      tmp=$(mktemp "$target.XXXXXX")

      trap 'rm -f -- "$tmp"' EXIT

      ${lib.getExe pkgs.jq} -ne --slurpfile current "$input" --slurpfile managed ${managed} --rawfile key "$2" ${lib.escapeShellArg ''
        if ($key | test("\\A[-A-Za-z0-9._~+/]+=*\\z") | not) then error("Invalid Magnitude bearer token")
        elif ($current | length != 1 or (.[0] | type != "object")) then error("Expected one config object")
        else $current[0] end
        | ${merge}
      ''} <<< '{}' > "$tmp"

      mv -T -- "$tmp" "$target"
    '';
  }

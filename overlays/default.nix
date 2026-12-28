# Overlays applied to this flake's perSystem package set (see flake.nix), which
# flows to home-manager, nix-darwin, system-manager, and the packages/ builds.
{inputs}: [
  inputs.llm-agents.overlays.shared-nixpkgs

  # Not final.lixPackageSet.<tool>: that set takes these tools from final and would recurse.
  (final: prev: let
    nix = final.lixPackageSet.lix;
  in {
    lixPackageSet = prev.lixPackageSets.lix_2_96;
    nix-direnv = prev.nix-direnv.override {inherit nix;};
    nix-init = prev.nix-init.override {inherit nix;};
    nixos-option = prev.nixos-option.override {inherit nix;};
    nurl = prev.nurl.override {inherit nix;};
  })

  # cargo-setup-hook's cargoUseSystemLibs forces system C libs these packages don't declare.
  (_: prev:
    prev.lib.genAttrs ["cargo-clone" "samply" "syswatch" "ttl"] (name:
      prev.${name}.overrideAttrs {dontCargoUseSystemLibs = true;}))

  # rea's build scripts need stripTypeScriptTypes' transform mode, which Node 26 removed.
  (final: prev: {rea = prev.rea.override {nodejs = final.nodejs_24;};})

  # Rex titles tabs from the kernel's process path, which can resolve to any hard link of fish.
  (_: prev:
    prev.lib.optionalAttrs prev.stdenv.hostPlatform.isDarwin {
      fish = prev.fish.overrideAttrs (old: {
        postFixup = (old.postFixup or "") + "\nrm $out/bin/fish_key_reader\n";
      });
    })

  # Cargo 1.100 nests OUT_DIR one level deeper, so build.rs writes assets inside the release directory.
  (_: prev: {
    git-ignore = prev.git-ignore.overrideAttrs (old: {
      postInstall = prev.lib.replaceStrings ["$releaseDir/../assets"] ["$releaseDir/assets"] old.postInstall;
    });
  })
]

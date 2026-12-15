{
  mkUserModule,
  config,
  my,
  pkgs,
  ...
}:
mkUserModule {
  name = "dev-tools";

  home = {
    home = {
      file = {
        # Live-symlinked so Neovim's `zg` can add words without a rebuild.
        ".typos.toml".source = config.lib.file.mkOutOfStoreSymlink "${config.dotfiles.dir}/typos/typos.toml";
      };

      packages = with pkgs;
        [
          ast-grep
          gibo
          gnused
          hyperfine
          jq
          resvg
          scc
          sqlite
          typos
          xq-xml
        ]
        ++ (with my.pkgs; [
          debtmap
          lini
        ]);
    };

    programs.uv.tool.packages = [
      "big-code-analysis-cli"
    ];
  };
}

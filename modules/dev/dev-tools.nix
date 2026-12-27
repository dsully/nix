{
  mkUserModule,
  my,
  pkgs,
  ...
}:
mkUserModule {
  name = "dev-tools";

  home = {
    home = {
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

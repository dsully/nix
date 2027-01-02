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
          gnused
          hyperfine
          jq
          scc # aliased to "loc"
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

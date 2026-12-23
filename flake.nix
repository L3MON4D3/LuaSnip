{
  description = "A nix flake for developing LuaSnip.";

  inputs.nixpkgs.url = "github:nixos/nixpkgs/nixpkgs-unstable";

  inputs.luals-mdgen.url = "github:L3MON4D3/luals-mdgen";
  inputs.emmylua-analyzer-rust.url = "github:EmmyLuaLs/emmylua-analyzer-rust";
  inputs.panvimdoc.url = "github:L3MON4D3/panvimdoc";

  outputs = {
    self,
    nixpkgs,
    luals-mdgen,
    emmylua-analyzer-rust,
    panvimdoc
  }:
    let
      supportedSystems = [ "x86_64-linux" "aarch64-linux" "x86_64-darwin" "aarch64-darwin" ];
      forEachSupportedSystem = f: nixpkgs.lib.genAttrs supportedSystems (system: f {
        pkgs = import nixpkgs { inherit system; };
        pkg-luals-mdgen = luals-mdgen.outputs.packages.${system}.default;
        pkg-emmylua-doc = emmylua-analyzer-rust.outputs.packages.${system}.emmylua_doc_cli;
        pkg-panvimdoc = panvimdoc.outputs.packages.${system}.default;
      });
    in
    {
      devShells = forEachSupportedSystem ({
        pkgs,
        pkg-luals-mdgen,
        pkg-emmylua-doc,
        pkg-panvimdoc
      }: {
        default = pkgs.mkShell {
          # use any nixpkgs here.
          packages = [
            (pkgs.aspellWithDicts (dicts: with dicts; [en]))
            pkgs.gnumake

            pkgs.git
            pkgs.which
            pkgs.gnugrep
            pkgs.gcc
            pkg-luals-mdgen
            pkg-emmylua-doc
            pkg-panvimdoc
            pkgs.neovim
          ];
        };
      });
    };
}

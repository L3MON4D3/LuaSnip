{
  description = "A nix flake for developing LuaSnip.";

  inputs.nixpkgs.url = "github:nixos/nixpkgs/nixpkgs-unstable";

  # this only has to be updated sporadically, basically whenever the source in
  # worktree_master no longer builds.
  inputs.nvim_master.url = "github:nix-community/neovim-nightly-overlay";
  inputs.luals-mdgen.url = "github:L3MON4D3/luals-mdgen";
  inputs.emmylua-analyzer-rust.url = "github:EmmyLuaLs/emmylua-analyzer-rust";
  inputs.panvimdoc.url = "github:L3MON4D3/panvimdoc";

  outputs = {
    self,
    nixpkgs,
    nvim_master,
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
      }: let
        true_bin = "${pkgs.coreutils}/bin/true";
        false_bin = "${pkgs.coreutils}/bin/false";
      in {
        default = pkgs.mkShell {
          # use any nixpkgs here.
          packages = [
            (pkgs.aspellWithDicts (dicts: with dicts; [en]))
            pkgs.gnumake

            pkgs.git
            pkgs.nix
            pkgs.which
            pkgs.gnugrep
            pkgs.gcc
            pkg-luals-mdgen
            pkg-emmylua-doc
            pkg-panvimdoc
            pkgs.neovim
          ];
        };

        test_nvim_013 = nvim_master.outputs.devShells.${pkgs.system}.default.overrideAttrs(attrs: {
          TEST_013=true_bin;
          TEST_MASTER=false_bin;

          # when using bundled dependencies, there are issues with luarocks :/
          # With USE_BUNDLED=OFF, DEPS_CMAKE_FLAGS is not even evaluated!
          # so, set it off only in there :)
          # only build parsers!
          DEPS_CMAKE_FLAGS="-D USE_BUNDLED=OFF -D USE_BUNDLED_TS_PARSERS=ON";

          # unset lua-path here, to make sure the global env does not leak, and
          # prevent unset later, s.t. the lua env imported by this flake
          # exists.
          LUA_PATH="";
          LUA_CPATH="";
          PREVENT_LUA_PATH_LEAK=false_bin;

          # clear shellHook, it doesn't do anything we really need.
          shellHook = "";
        });

        test_nvim_master = nvim_master.outputs.devShells.${pkgs.system}.default.overrideAttrs(attrs: {
          TEST_013=false_bin;
          TEST_MASTER=true_bin;

          # same reasoning as in test_nvim_013
          DEPS_CMAKE_FLAGS="-D USE_BUNDLED=OFF -D USE_BUNDLED_TS_PARSERS=ON";

          # unset lua-path here, to make sure the global env does not leak, and
          # prevent unset later, s.t. the lua env imported by this flake
          # exists.
          LUA_PATH="";
          LUA_CPATH="";
          PREVENT_LUA_PATH_LEAK=false_bin;

          # clear shellHook, it doesn't do anything we really need.
          shellHook = "";
        });
      });
    };
}

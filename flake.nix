{
  description = "Kakoune plugin for automatic dark/light theme switching";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixpkgs-unstable";
    flake-utils.url = "github:numtide/flake-utils";
  };

  outputs = { self, nixpkgs, flake-utils }:
    flake-utils.lib.eachDefaultSystem (system:
      let
        pkgs = nixpkgs.legacyPackages.${system};
        isDarwin = pkgs.stdenv.isDarwin;
      in {
        packages.default = pkgs.stdenv.mkDerivation {
          pname = "kakoune-autothemes";
          version = "0.1.0";
          src = ./.;

          nativeBuildInputs = pkgs.lib.optionals isDarwin [
            pkgs.swift
          ];

          buildInputs = pkgs.lib.optionals isDarwin [
            pkgs.darwin.apple_sdk.frameworks.AppKit
          ];

          buildPhase = if isDarwin then ''
            swiftc -O -o dark-mode-watcher src/dark-mode-watcher.swift
          '' else ''
            echo "No build step needed on Linux"
          '';

          installPhase = ''
            plugin_dir="$out/share/kak/autoload/plugins/autothemes"
            mkdir -p "$plugin_dir/rc"
            cp rc/autothemes.kak "$plugin_dir/rc/"
          '' + pkgs.lib.optionalString isDarwin ''
            mkdir -p "$plugin_dir/bin"
            cp dark-mode-watcher "$plugin_dir/bin/"
          '';

          meta = with pkgs.lib; {
            description = "Auto-switch Kakoune colorscheme based on OS dark/light mode";
            license = licenses.mit;
            platforms = platforms.unix;
          };
        };

        devShells.default = pkgs.mkShell {
          packages = [
            pkgs.kakoune
          ] ++ pkgs.lib.optionals isDarwin [
            pkgs.swift
          ] ++ pkgs.lib.optionals (!isDarwin) [
            pkgs.darkman
            pkgs.dbus
          ];
        };
      }
    );
}

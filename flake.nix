{
  description = "Usenet Uploader Automation";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
    flake-utils.url = "github:numtide/flake-utils";
  };

  outputs = {
    self,
    nixpkgs,
    flake-utils,
  }:
    flake-utils.lib.eachDefaultSystem (
      system: let
        pkgs = import nixpkgs {
          inherit system;
          config.allowUnfree = true;
        };

        nyuu = pkgs.stdenv.mkDerivation rec {
          pname = "nyuu";
          version = "0.4.2";

          src = pkgs.fetchurl {
            url = "https://github.com/animetosho/Nyuu/releases/download/v${version}/nyuu-v${version}-linux-amd64.tar.xz";
            sha256 = "1zrxm30cg2zbg54500r7vsx3hypy88w7w59mb53d73hxmzznksmv";
          };

          # The tarball has no top-level directory, so we set sourceRoot to "."
          sourceRoot = ".";

          nativeBuildInputs = [pkgs.autoPatchelfHook];

          installPhase = ''
            install -m755 -D nyuu $out/bin/nyuu
          '';
        };
      in {
        packages.default = nyuu;

        devShells.default = pkgs.mkShell {
          buildInputs = with pkgs; [
            nyuu
            rar
            par2cmdline
            mediainfo
            openssl
            jq # Useful for parsing generic config if needed, or debugging
            git
          ];

          shellHook = ''
            echo "Usenet Uploader Environment Loaded"
            echo "Dependencies: nyuu, rar, par2, mediainfo, openssl"

            # Ensure bin script is executable
            chmod +x bin/upload.sh 2>/dev/null || true
          '';
        };
      }
    );
}

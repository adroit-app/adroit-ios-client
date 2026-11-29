{
  description = "Adroit for iOS: drive the agents an Adroit server runs from an iPhone";

  inputs = {
    nixpkgs.url = "https://channels.nixos.org/nixos-unstable/nixexprs.tar.xz";
    rust-overlay = {
      url = "git+https://github.com/oxalica/rust-overlay?shallow=1";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  # Xcode itself cannot come from Nix: the shell adds Rust and just, and
  # leaves the compiler, the SDKs and xcodebuild to the installed Xcode.
  outputs =
    {
      nixpkgs,
      rust-overlay,
      ...
    }:
    let
      systems = [ "aarch64-darwin" ];
      forAllSystems = f: nixpkgs.lib.genAttrs systems (system: f system);
      pkgsFor =
        system:
        import nixpkgs {
          inherit system;
          overlays = [ (import rust-overlay) ];
        };
    in
    {
      devShells = forAllSystems (
        system:
        let
          pkgs = pkgsFor system;
          rust = pkgs.rust-bin.fromRustupToolchainFile ./rust-toolchain.toml;
          # The toolchain propagates Nix's clang wrapper, whose `cc` and SDK
          # variables would shadow Xcode's, which every Apple target links
          # with. Only its programs are taken.
          rustPrograms = pkgs.runCommandLocal "rust-programs" { } ''
            mkdir -p $out/bin
            ln -s ${rust}/bin/* $out/bin/
          '';
        in
        {
          default = pkgs.mkShellNoCC {
            packages = [
              rustPrograms
              pkgs.just
            ];
          };
        }
      );

      formatter = forAllSystems (system: nixpkgs.legacyPackages.${system}.nixfmt);
    };
}

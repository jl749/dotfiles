{
  description = "rust template (nix provides the toolchain, cargo manages crates)";

  inputs = {
    nixpkgs.url = "github:nixos/nixpkgs/nixos-26.05";
    rust-overlay = {
      url = "github:oxalica/rust-overlay";
      inputs.nixpkgs.follows = "nixpkgs"; # reuse our nixpkgs instead of locking a second one
    };
  };

  outputs =
    { nixpkgs, rust-overlay, ... }:
    let
      system = "x86_64-linux";
      pkgs = import nixpkgs {
        inherit system;
        overlays = [ (import rust-overlay) ];
      };

      # Project pins its toolchain in rust-toolchain.toml (git add it!); otherwise latest stable.
      rustToolchain =
        if builtins.pathExists ./rust-toolchain.toml then
          pkgs.rust-bin.fromRustupToolchainFile ./rust-toolchain.toml
        else
          pkgs.rust-bin.stable.latest.default.override {
            extensions = [
              "rust-src"
              "rust-analyzer"
            ]; # default profile already has clippy + rustfmt
          };

      envVars = {
        RUST_BACKTRACE = "1";
        RUST_SRC_PATH = "${rustToolchain}/lib/rustlib/src/rust/library";
      };

      shellHook = ''
        export PRJ_ROOT="$PWD"
        echo "$(rustc --version) | $(cargo --version)"
      '';
    in
    {
      # mkShell (not NoCC): rustc needs a C compiler/linker
      devShells.${system}.default = pkgs.mkShell {
        packages = [ rustToolchain ];
        env = envVars;
        inherit shellHook;
      };
    };
}

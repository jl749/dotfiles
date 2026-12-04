# NIXOS RUST Template

nix provides the rust toolchain (rust-overlay), cargo manages crates (`Cargo.toml` + `Cargo.lock`).

## New project
```
cp ~/GIT/dotfiles/__nix_templates/rust/flake.nix .
git init && git add flake.nix       # flakes only see git-tracked files

nix develop                         # latest stable rustc / cargo / clippy / rustfmt / rust-analyzer
cargo init                          # creates Cargo.toml, src/main.rs, .gitignore (/target)
cargo run
```
Commit `Cargo.lock` (binaries and libraries alike).

## Pin the toolchain (optional, recommended)
```
cat > rust-toolchain.toml <<'TOML'
[toolchain]
channel = "1.100.0"                 # or "nightly-2026-12-01"
components = ["rust-src", "rust-analyzer", "clippy", "rustfmt"]
TOML
git add rust-toolchain.toml && exit && nix develop
```

## cargo
```
Build:             cargo build        (--release for optimized)
Build & run:       cargo run
Check (no binary): cargo check
Lint / format:     cargo clippy / cargo fmt
Test:              cargo test
Add dependency:    cargo add <crate>
Update deps:       cargo update
```

## NIX
To update flake: `nix flake update` (never with sudo, it writes flake.lock)

To start bash shell: `nix develop`

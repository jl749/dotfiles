{
  description = "python template (nix provides python + uv, uv manages packages)";

  inputs.nixpkgs.url = "github:nixos/nixpkgs/nixos-26.05";

  outputs =
    { nixpkgs, ... }:
    let
      system = "x86_64-linux";
      pkgs = import nixpkgs { inherit system; };
      # bump to python315 once every dependency ships cp315 wheels
      python = pkgs.python314;

      envVars = {
        # manylinux wheels (numpy, torch, ...) need libstdc++ / zlib at runtime on NixOS
        LD_LIBRARY_PATH = pkgs.lib.makeLibraryPath [
          pkgs.stdenv.cc.cc.lib
          pkgs.zlib
        ];
        PYTHONNOUSERSITE = "1";
        UV_PYTHON_DOWNLOADS = "never"; # always use the nix python, never a uv-downloaded one
      };

      shellHook = ''
        export PRJ_ROOT="$PWD"
        export UV_CACHE_DIR="$PRJ_ROOT/.cache/uv"
        unset PYTHONPATH UV_PYTHON

        if [ -f pyproject.toml ]; then
          uv sync --locked --python ${python}/bin/python || return 1
          source .venv/bin/activate
        else
          echo "no pyproject.toml yet -> uv init --bare --python ${python.pythonVersion}"
        fi
      '';
    in
    {
      devShells.${system}.default = pkgs.mkShellNoCC {
        packages = [
          python
          pkgs.uv
          pkgs.pyright
        ];
        env = envVars;
        inherit shellHook;
      };
    };
}

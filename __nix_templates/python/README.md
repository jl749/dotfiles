# NIXOS PYTHON Template

nix provides python + uv, uv manages packages (`pyproject.toml` + `uv.lock`).

## New project
```
cp ~/GIT/dotfiles/__nix_templates/python/flake.nix .
git init && git add flake.nix       # flakes only see git-tracked files
printf '.venv/\n/.cache/\n__pycache__/\n' > .gitignore

nix develop                         # no pyproject.toml yet -> just python + uv
uv init --bare --python 3.14        # creates pyproject.toml only
uv add numpy                        # add deps (writes uv.lock)
exit && nix develop                 # re-enter: uv sync --locked + .venv activated
```

## CPU-only torch
```
uv add torch --index pytorch-cpu=https://download.pytorch.org/whl/cpu
```
then add `explicit = true` under `[[tool.uv.index]]` in pyproject.toml (only torch comes from that index).

## uv
```
Add dependency:    uv add <pkg>
Remove dependency: uv remove <pkg>
Edited pyproject:  uv lock            (otherwise nix develop fails on --locked)
Upgrade all:       uv lock --upgrade
Upgrade one:       uv lock --upgrade-package <pkg>
Run script:        python main.py     (inside nix develop)
```

## NIX
To update flake: `nix flake update` (never with sudo, it writes flake.lock)

To start bash shell: `nix develop`

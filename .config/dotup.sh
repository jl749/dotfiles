# Dotup utilities
# Source this file from ~/.bashrc.
#
# dotup status [scope...]  Show changes and unpushed commits
# dotup commit <scope...>  Create one commit per scope
# dotup push               Push commits to the remote
# dotup help               Show available commands
#
# Commits follow "<scope>: update #N", numbered per scope.
# Supported scopes: nix, nvim, vim, tmux, bashrc, code, template, precommit

: "${DOTFILES:=$HOME/GIT/dotfiles}"

# ============================================================
# Scope configuration
# ============================================================

_dotup_scope_paths() {
	case "$1" in
	nix) echo etc/nixos ;;
	nvim) echo .config/nvim ;;
	vim) echo .vimrc ;;
	tmux) echo .tmux.conf ;;
	bashrc) printf '%s\n' .bashrc ':(top,glob).config/*.sh' ;;
	code) echo .config/Code ;;
	template) echo __nix_templates ;;
	precommit) echo .pre-commit-config.yaml ;;
	*)
		echo "Unknown scope: '$1'" >&2
		return 1
		;;
	esac
}

# ============================================================
# Status
# ============================================================

_dotup_status() {
	local scope scope_paths
	local changes unpushed_commits
	local paths=()

	# No arguments means the entire repository.
	for scope in "$@"; do
		scope_paths=$(_dotup_scope_paths "$scope") || return
		mapfile -t -O "${#paths[@]}" paths <<<"$scope_paths"
	done

	if [[ ${#paths[@]} -gt 0 ]]; then
		paths=(-- "${paths[@]}")
	fi

	changes=$(git -C "$DOTFILES" status --short "${paths[@]}") || return

	echo "== Changes"
	echo "${changes:-(none)}"

	echo
	echo "== Unpushed commits"

	if git -C "$DOTFILES" rev-parse --verify '@{u}' >/dev/null 2>&1; then
		unpushed_commits=$(
			git -C "$DOTFILES" log --oneline '@{u}..HEAD' "${paths[@]}"
		) || return

		echo "${unpushed_commits:-(none)}"
	else
		echo "(no upstream branch available)"
	fi
}

# ============================================================
# Commit numbering
# ============================================================

_dotup_next_update_number() {
	local scope=$1
	local scope_pattern commit_messages last_update_number

	# Preserve numbering from previous scope names.
	case "$scope" in
	vim) scope_pattern='vim|vimrc' ;;
	code) scope_pattern='code|vscode' ;;
	*) scope_pattern=$scope ;;
	esac

	commit_messages=$(git -C "$DOTFILES" log --format=%s) || return

	last_update_number=$(
		printf '%s\n' "$commit_messages" |
			sed -nE "s/^($scope_pattern): ?update ?#([0-9]+)$/\2/p" |
			sort -n |
			tail -1
	)

	echo "$((10#${last_update_number:-0} + 1))"
}

# ============================================================
# Commit
# ============================================================

_dotup_commit() {
	local scope scope_paths next_update_number
	local diff_status
	local paths=()
	local exit_status=0

	if [[ $# -eq 0 ]]; then
		echo "Usage: dotup commit <scope...>" >&2
		return 1
	fi

	# Validate every scope before making changes.
	for scope in "$@"; do
		_dotup_scope_paths "$scope" >/dev/null || return
	done

	for scope in "$@"; do
		scope_paths=$(_dotup_scope_paths "$scope") || return
		mapfile -t paths <<<"$scope_paths"

		if ! git -C "$DOTFILES" add -A -- "${paths[@]}"; then
			exit_status=1
			continue
		fi

		if git -C "$DOTFILES" diff --cached --quiet -- "${paths[@]}"; then
			echo "$scope: no changes, skipped"
			continue
		else
			diff_status=$?

			if [[ $diff_status -ne 1 ]]; then
				echo "$scope: failed to check changes" >&2
				exit_status=1
				continue
			fi
		fi

		if ! next_update_number=$(_dotup_next_update_number "$scope"); then
			exit_status=1
			continue
		fi

		# Explicit paths exclude unrelated staged files.
		git -C "$DOTFILES" commit \
			-m "$scope: update #$next_update_number" \
			-- "${paths[@]}" || exit_status=1
	done

	return "$exit_status"
}

# ============================================================
# Help
# ============================================================

_dotup_help() {
	cat <<'EOF'
Usage:
  dotup status [scope...]
  dotup commit <scope...>
  dotup push
  dotup help

Scopes:
  nix        etc/nixos
  nvim       .config/nvim
  vim        .vimrc
  tmux       .tmux.conf
  bashrc     .bashrc and .config/*.sh
  code       .config/Code
  template   __nix_templates
  precommit  .pre-commit-config.yaml

Examples:
  dotup status
  dotup status bashrc nix
  dotup commit bashrc
  dotup commit nix nvim tmux
  dotup push
EOF
}

# ============================================================
# Public command
# ============================================================

dotup() {
	local subcommand=${1:-help}

	if [[ $# -gt 0 ]]; then
		shift
	fi

	case "$subcommand" in
	status)
		_dotup_status "$@"
		;;
	commit)
		_dotup_commit "$@"
		;;
	push)
		if [[ $# -ne 0 ]]; then
			echo "Usage: dotup push" >&2
			return 1
		fi

		git -C "$DOTFILES" push
		;;
	help | -h | --help)
		_dotup_help
		;;
	*)
		echo "Unknown command: '$subcommand'" >&2
		_dotup_help
		return 1
		;;
	esac
}

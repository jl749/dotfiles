# Coding agents utilities
# Source this file from ~/.bashrc.
# Requires Bash, Nix, GNU coreutils and flock.
#
# my_agents install [agent...]  Install coding agents
# my_agents update  [agent...]  Update to the latest versions
# my_agents delete  [agent...]  Uninstall coding agents
# my_agents help               Show available commands
#
# my-codex  [args...]           Launch Codex CLI
# my-claude [args...]           Launch Claude Code
#
# Supported agents: codex, claude
# Omitting agent names applies the operation to all supported agents.

: "${CODING_AGENTS_DIR:=$HOME/latest_coding_agents}"
: "${CODING_AGENTS_NODE:=nixpkgs#nodejs}"

_CODING_AGENTS=(codex claude)

# ============================================================
# Configuration
# ============================================================

_coding_agents_package_name() {
	case "$1" in
	codex) echo '@openai/codex' ;;
	claude) echo '@anthropic-ai/claude-code' ;;
	*)
		echo "Unknown agent: $1" >&2
		return 1
		;;
	esac
}

_coding_agents_base_directory() {
	local base_directory home_directory

	base_directory=$(realpath -m -- "$CODING_AGENTS_DIR") || return
	home_directory=$(realpath -m -- "$HOME") || return

	if [[ $base_directory == / || $base_directory == "$home_directory" ]]; then
		echo 'CODING_AGENTS_DIR must not be / or $HOME' >&2
		return 1
	fi

	printf '%s\n' "$base_directory"
}

# ============================================================
# Launchers
# ============================================================

_coding_agents_launch() {
	local agent_name=$1
	local base_directory executable
	shift

	base_directory=$(_coding_agents_base_directory) || return
	executable="$base_directory/$agent_name/node_modules/.bin/$agent_name"

	if [[ ! -x $executable ]]; then
		echo "$agent_name: run my_agents install $agent_name first" >&2
		return 1
	fi

	case "$agent_name" in
	codex)
		nix shell "$CODING_AGENTS_NODE" -c "$executable" -c check_for_update_on_startup=false "$@"
		;;
	claude)
		# NOTE: native binary without nodejs
		DISABLE_UPDATES=1 "$executable" "$@"
		;;
	esac
}

unalias my-codex my-claude 2>/dev/null || true

my-codex() { _coding_agents_launch codex "$@"; }
my-claude() { _coding_agents_launch claude "$@"; }

# ============================================================
# Installation
# ============================================================

# Patch Claude's ELF interpreter for NixOS.
# Keep glibc as a GC root to survive garbage collection.
_coding_agents_patch_claude() {
	local agent_directory=$1
	local executable interpreter

	executable=$(readlink -f "$agent_directory/node_modules/.bin/claude") || return

	interpreter=$(nix shell nixpkgs#patchelf -c patchelf --print-interpreter "$executable") || return

	nix build nixpkgs#glibc^out --out-link "$agent_directory/.glibc" || return

	nix shell nixpkgs#patchelf -c patchelf --set-interpreter "$agent_directory/.glibc/lib/${interpreter##*/}" "$executable"
}

_coding_agents_install_latest() {
	local agent_name=$1
	local agent_directory=$2
	local package_name=$3

	echo "Installing $package_name@latest"

	(
		cd -- "$agent_directory" || return

		nix shell "$CODING_AGENTS_NODE" -c npm install \
			--prefix "$agent_directory" \
			--cache "$agent_directory/.npm-cache" \
			--registry=https://registry.npmjs.org/ \
			--@openai:registry=https://registry.npmjs.org/ \
			--@anthropic-ai:registry=https://registry.npmjs.org/ \
			--global=false \
			--save-exact \
			--package-lock=true \
			--include=optional \
			"$package_name@latest"
	) || return

	if [[ $agent_name == claude ]]; then
		_coding_agents_patch_claude "$agent_directory" || return
	fi

	# Verify the installation and print the installed version.
	_coding_agents_launch "$agent_name" --version || return
	rm -rf -- "$agent_directory/.npm-cache"
}

# ============================================================
# Management
# ============================================================

_coding_agents_manage_one() (
	local action=$1
	local agent_name=$2
	local base_directory=$3

	local agent_directory="$base_directory/$agent_name"
	local executable="$agent_directory/node_modules/.bin/$agent_name"
	local package_name

	package_name=$(_coding_agents_package_name "$agent_name") || return

	if [[ $action == delete && ! -d $agent_directory ]]; then
		echo "$agent_name: nothing to delete"
		return 0
	fi

	mkdir -p -- "$agent_directory" || return

	# Prevent simultaneous management operations.
	exec 9>>"$agent_directory/.lock" || return

	flock -n 9 || {
		echo "$agent_name: another operation is running" >&2
		return 1
	}

	case "$action" in
	install)
		if [[ -x $executable ]]; then
			echo "$agent_name: already installed"
			return 0
		fi

		_coding_agents_install_latest \
			"$agent_name" "$agent_directory" "$package_name" || {
				echo "$agent_name: install failed, cleaning up" >&2
				rm -rf -- \
					"$agent_directory/node_modules" \
					"$agent_directory/package.json" \
					"$agent_directory/package-lock.json" \
					"$agent_directory/.glibc"
				return 1
			}
		;;

	update)
		if [[ ! -x $executable ]]; then
			echo "$agent_name: run my_agents install $agent_name first" >&2
			return 1
		fi

		_coding_agents_install_latest \
			"$agent_name" "$agent_directory" "$package_name"
		;;

	delete)
		rm -rf -- \
			"$agent_directory/node_modules" \
			"$agent_directory/package.json" \
			"$agent_directory/package-lock.json" \
			"$agent_directory/.npm-cache" \
			"$agent_directory/.glibc" &&
			echo "$agent_name: deleted"
		;;

	*)
		return 1
		;;
	esac
)

_coding_agents_manage() {
	local action=$1
	local base_directory agent_name
	local exit_status=0
	shift

	base_directory=$(_coding_agents_base_directory) || return

	# No arguments means all agents.
	[[ $# -gt 0 ]] || set -- "${_CODING_AGENTS[@]}"

	# Validate every agent name before making changes.
	for agent_name in "$@"; do
		_coding_agents_package_name "$agent_name" >/dev/null || return
	done

	for agent_name in "$@"; do
		_coding_agents_manage_one \
			"$action" "$agent_name" "$base_directory" || exit_status=1
	done

	return "$exit_status"
}

# ============================================================
# Help
# ============================================================

_coding_agents_help() {
	cat <<'EOF'
Usage:
  my_agents install [agent...]
  my_agents update  [agent...]
  my_agents delete  [agent...]
  my_agents help

Agents:
  codex    OpenAI Codex CLI
  claude   Anthropic Claude Code

Launchers:
  my-codex  [args...]
  my-claude [args...]

Omitting agent names applies the operation to all agents.

Examples:
  my_agents install
  my_agents install codex
  my_agents update claude
  my_agents update codex claude
  my_agents delete codex
EOF
}

# ============================================================
# Public command
# ============================================================

my_agents() {
	local subcommand=${1:-help}

	if [[ $# -gt 0 ]]; then
		shift
	fi

	case "$subcommand" in
	install | update | delete)
		_coding_agents_manage "$subcommand" "$@"
		;;
	help | -h | --help)
		_coding_agents_help
		;;
	*)
		echo "Unknown command: '$subcommand'" >&2
		_coding_agents_help
		return 1
		;;
	esac
}

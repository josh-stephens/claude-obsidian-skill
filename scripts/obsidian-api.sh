#!/bin/bash
# obsidian-api.sh - Obsidian Local REST API wrapper
#
# A CLI tool to interact with Obsidian vaults via the Local REST API plugin.
# Designed for automation and integration with AI assistants like Claude Code.
#
# Repository: https://github.com/coddingtonbear/obsidian-local-rest-api
# License: MIT
#
# Usage: obsidian-api.sh [options] <command> [arguments]

set -euo pipefail

VERSION="1.0.0"
SCRIPT_NAME=$(basename "$0")

# ============================================================================
# CONFIGURATION
# ============================================================================
# These can be overridden via environment variables or command-line options.
# Order of precedence: CLI args > Environment > Defaults

# Connection settings
OBSIDIAN_API_HOST="${OBSIDIAN_API_HOST:-localhost}"
OBSIDIAN_API_PORT="${OBSIDIAN_API_PORT:-27124}"
OBSIDIAN_API_KEY="${OBSIDIAN_API_KEY:-}"

# SSH tunnel settings (for remote vaults)
OBSIDIAN_SSH_HOST="${OBSIDIAN_SSH_HOST:-}"
OBSIDIAN_SSH_TUNNEL_PORT="${OBSIDIAN_SSH_TUNNEL_PORT:-27124}"

# Display settings
NO_COLOR="${NO_COLOR:-}"
QUIET="${QUIET:-}"

# ============================================================================
# HELPER FUNCTIONS
# ============================================================================

# Color output (disabled if NO_COLOR set or not a terminal)
if [[ -z "$NO_COLOR" && -t 1 ]]; then
    RED='\033[0;31m'
    GREEN='\033[0;32m'
    YELLOW='\033[1;33m'
    BLUE='\033[0;34m'
    BOLD='\033[1m'
    NC='\033[0m'
else
    RED='' GREEN='' YELLOW='' BLUE='' BOLD='' NC=''
fi

info()  { [[ -n "$QUIET" ]] || echo -e "${BLUE}$*${NC}" >&2; }
ok()    { [[ -n "$QUIET" ]] || echo -e "${GREEN}$*${NC}" >&2; }
warn()  { echo -e "${YELLOW}Warning: $*${NC}" >&2; }
error() { echo -e "${RED}Error: $*${NC}" >&2; }
die()   { error "$*"; exit 1; }

# Load API key from various sources
load_api_key() {
    # Already set via environment
    [[ -n "$OBSIDIAN_API_KEY" ]] && return 0

    # Try secrets command (if available)
    if command -v secrets &>/dev/null; then
        OBSIDIAN_API_KEY=$(secrets OBSIDIAN_LOCAL_REST_API_KEY 2>/dev/null || echo "")
        [[ -n "$OBSIDIAN_API_KEY" ]] && return 0
    fi

    # Try keyfile (useful for Docker/CI)
    if [[ -f "${OBSIDIAN_API_KEY_FILE:-}" ]]; then
        OBSIDIAN_API_KEY=$(cat "$OBSIDIAN_API_KEY_FILE")
        [[ -n "$OBSIDIAN_API_KEY" ]] && return 0
    fi

    return 1
}

# Ensure SSH tunnel is established for remote vaults
ensure_tunnel() {
    [[ -z "$OBSIDIAN_SSH_HOST" ]] && return 0

    local tunnel_port="$OBSIDIAN_SSH_TUNNEL_PORT"

    # Check if tunnel already exists
    if nc -z 127.0.0.1 "$tunnel_port" 2>/dev/null; then
        return 0
    fi

    info "Establishing SSH tunnel to $OBSIDIAN_SSH_HOST..."
    ssh -o ConnectTimeout=10 \
        -L "${tunnel_port}:127.0.0.1:${OBSIDIAN_API_PORT}" \
        "$OBSIDIAN_SSH_HOST" -fN 2>/dev/null || {
        die "Failed to establish SSH tunnel to $OBSIDIAN_SSH_HOST"
    }
    sleep 0.5
}

# Make API request
# Usage: api_request METHOD ENDPOINT [DATA]
api_request() {
    local method="$1"
    local endpoint="$2"
    local data="${3:-}"

    [[ -z "$OBSIDIAN_API_KEY" ]] && die "API key not configured"

    ensure_tunnel

    # Determine target URL
    local host="${OBSIDIAN_API_HOST}"
    local port="${OBSIDIAN_API_PORT}"

    # If using SSH tunnel, connect to local tunnel port
    if [[ -n "$OBSIDIAN_SSH_HOST" ]]; then
        host="127.0.0.1"
        port="$OBSIDIAN_SSH_TUNNEL_PORT"
    fi

    local url="https://${host}:${port}${endpoint}"

    local curl_opts=(
        -s
        -k  # Allow self-signed certs (Local REST API uses HTTPS)
        -X "$method"
        -H "Authorization: Bearer $OBSIDIAN_API_KEY"
        -H "Content-Type: application/json"
    )

    if [[ -n "$data" ]]; then
        curl_opts+=(-d "$data")
    fi

    curl "${curl_opts[@]}" "$url" || die "API request failed"
}

# URL encode a string
urlencode() {
    printf '%s' "$1" | jq -sRr @uri
}

# ============================================================================
# COMMANDS
# ============================================================================

cmd_version() {
    echo "$SCRIPT_NAME version $VERSION"
}

cmd_help() {
    cat <<EOF
${BOLD}$SCRIPT_NAME${NC} - Obsidian Local REST API wrapper

${BOLD}USAGE:${NC}
    $SCRIPT_NAME [options] <command> [arguments]

${BOLD}COMMANDS:${NC}
    status              Check API connectivity and vault status
    list [path]         List files/folders in vault
    read <path>         Read a note's content
    write <path>        Write content to a note (reads from stdin)
    create <path>       Create a new note (reads from stdin)
    append <path>       Append content to a note (reads from stdin)
    delete <path>       Delete a note
    search <query>      Search notes by content
    searchjson <query>  Search and return JSON results
    open <path>         Open a note in Obsidian
    launch              Launch Obsidian app on remote host (requires --ssh-host)
    commands            List available Obsidian commands
    command <id>        Execute an Obsidian command
    version             Show version
    help                Show this help

${BOLD}OPTIONS:${NC}
    --host HOST         API host (default: localhost)
    --port PORT         API port (default: 27124)
    --key KEY           API key (or use OBSIDIAN_API_KEY env)
    --ssh-host HOST     SSH host for tunnel (enables remote access)
    --quiet, -q         Suppress info messages
    --no-color          Disable colored output

${BOLD}ENVIRONMENT VARIABLES:${NC}
    OBSIDIAN_API_HOST       API host
    OBSIDIAN_API_PORT       API port
    OBSIDIAN_API_KEY        API key (required)
    OBSIDIAN_API_KEY_FILE   Path to file containing API key
    OBSIDIAN_SSH_HOST       SSH host for tunneling to remote vault
    OBSIDIAN_SSH_TUNNEL_PORT  Local port for SSH tunnel (default: 27124)
    NO_COLOR                Disable colored output
    QUIET                   Suppress info messages

${BOLD}EXAMPLES:${NC}
    # Check connectivity
    $SCRIPT_NAME status

    # List vault root
    $SCRIPT_NAME list

    # Read a note
    $SCRIPT_NAME read "Daily/2026-01-14.md"

    # Create a note
    echo "# New Note" | $SCRIPT_NAME create "Inbox/test.md"

    # Remote vault via SSH tunnel
    $SCRIPT_NAME --ssh-host myserver list

${BOLD}SETUP:${NC}
    1. Install "Local REST API" plugin in Obsidian
    2. Enable the plugin and copy the API key
    3. Set OBSIDIAN_API_KEY environment variable
    4. Ensure Obsidian is running

EOF
    exit 0
}

cmd_status() {
    load_api_key || die "API key not configured"
    info "Checking Obsidian API..."

    local response
    response=$(api_request GET "/")

    if echo "$response" | jq -e '.status == "OK"' &>/dev/null; then
        ok "Connected!"
        echo "$response" | jq -r '"Vault: \(.authenticated | if . then "authenticated" else "not authenticated" end)"'
        echo "$response" | jq -r '"Obsidian version: \(.versions.obsidian)"'
        echo "$response" | jq -r '"Plugin version: \(.versions.self)"'
    else
        die "Unexpected response: $response"
    fi
}

cmd_list() {
    load_api_key || die "API key not configured"
    local path="${1:-}"
    local encoded_path
    encoded_path=$(urlencode "$path")

    api_request GET "/vault/${encoded_path}" | jq -r '.files[]'
}

cmd_read() {
    load_api_key || die "API key not configured"
    local path="$1"
    [[ -z "$path" ]] && die "Usage: $SCRIPT_NAME read <path>"

    local encoded_path
    encoded_path=$(urlencode "$path")

    api_request GET "/vault/${encoded_path}"
}

cmd_write() {
    load_api_key || die "API key not configured"
    local path="$1"
    [[ -z "$path" ]] && die "Usage: echo 'content' | $SCRIPT_NAME write <path>"

    local content
    content=$(cat)

    local encoded_path
    encoded_path=$(urlencode "$path")

    api_request PUT "/vault/${encoded_path}" "$(jq -n --arg c "$content" '{content: $c}')"
    ok "Written: $path"
}

cmd_create() {
    load_api_key || die "API key not configured"
    local path="$1"
    [[ -z "$path" ]] && die "Usage: echo 'content' | $SCRIPT_NAME create <path>"

    local content
    content=$(cat)

    local encoded_path
    encoded_path=$(urlencode "$path")

    api_request POST "/vault/${encoded_path}" "$(jq -n --arg c "$content" '{content: $c}')"
    ok "Created: $path"
}

cmd_append() {
    load_api_key || die "API key not configured"
    local path="$1"
    [[ -z "$path" ]] && die "Usage: echo 'content' | $SCRIPT_NAME append <path>"

    local content
    content=$(cat)

    local encoded_path
    encoded_path=$(urlencode "$path")

    api_request PATCH "/vault/${encoded_path}" "$(jq -n --arg c "$content" '{content: $c}')"
    ok "Appended to: $path"
}

cmd_delete() {
    load_api_key || die "API key not configured"
    local path="$1"
    [[ -z "$path" ]] && die "Usage: $SCRIPT_NAME delete <path>"

    local encoded_path
    encoded_path=$(urlencode "$path")

    api_request DELETE "/vault/${encoded_path}"
    warn "Deleted: $path"
}

cmd_search() {
    load_api_key || die "API key not configured"
    local query="$1"
    [[ -z "$query" ]] && die "Usage: $SCRIPT_NAME search <query>"

    api_request POST "/search/simple/" "$(jq -n --arg q "$query" '{query: $q}')" | \
        jq -r '.[] | "\(.filename): \(.matches[0].match // "...")"'
}

cmd_searchjson() {
    load_api_key || die "API key not configured"
    local query="$1"
    [[ -z "$query" ]] && die "Usage: $SCRIPT_NAME searchjson <query>"

    api_request POST "/search/simple/" "$(jq -n --arg q "$query" '{query: $q}')"
}

cmd_open() {
    load_api_key || die "API key not configured"
    local path="$1"
    [[ -z "$path" ]] && die "Usage: $SCRIPT_NAME open <path>"

    local encoded_path
    encoded_path=$(urlencode "$path")

    api_request POST "/open/${encoded_path}"
    ok "Opened: $path"
}

cmd_commands() {
    load_api_key || die "API key not configured"
    api_request GET "/commands/" | jq -r '.commands[] | "\(.id): \(.name)"'
}

cmd_command() {
    load_api_key || die "API key not configured"
    local cmd_id="$1"
    [[ -z "$cmd_id" ]] && die "Usage: $SCRIPT_NAME command <command-id>\nRun '$SCRIPT_NAME commands' to see available commands"

    api_request POST "/commands/${cmd_id}"
    ok "Executed: $cmd_id"
}

cmd_launch() {
    # Launch Obsidian on remote host
    if [[ -z "$SSH_HOST" ]]; then
        die "launch requires --ssh-host option\nExample: $SCRIPT_NAME --ssh-host bishop launch"
    fi

    echo "Launching Obsidian on $SSH_HOST..."

    # Detect OS and launch appropriately
    local os_check
    os_check=$(ssh "$SSH_HOST" "uname -s 2>/dev/null || echo Windows" 2>/dev/null)

    case "$os_check" in
        Windows|MINGW*|CYGWIN*)
            # Windows - use Start-Process
            ssh "$SSH_HOST" 'powershell -Command "Start-Process \"obsidian://open\"" ' 2>/dev/null
            ;;
        Darwin)
            # macOS
            ssh "$SSH_HOST" 'open "obsidian://open"' 2>/dev/null
            ;;
        Linux)
            # Linux with xdg-open
            ssh "$SSH_HOST" 'xdg-open "obsidian://open" 2>/dev/null &' 2>/dev/null
            ;;
        *)
            die "Unknown OS: $os_check"
            ;;
    esac

    ok "Obsidian launch command sent to $SSH_HOST"
    echo "Note: It may take a few seconds for Obsidian to start."
    echo "Run '$SCRIPT_NAME --ssh-host $SSH_HOST status' to verify the API is available."
}

# ============================================================================
# MAIN
# ============================================================================

main() {
    # Parse options
    while [[ $# -gt 0 ]]; do
        case "$1" in
            --host)
                OBSIDIAN_API_HOST="$2"
                shift 2
                ;;
            --port)
                OBSIDIAN_API_PORT="$2"
                shift 2
                ;;
            --key)
                OBSIDIAN_API_KEY="$2"
                shift 2
                ;;
            --ssh-host)
                OBSIDIAN_SSH_HOST="$2"
                shift 2
                ;;
            --quiet|-q)
                QUIET=1
                shift
                ;;
            --no-color)
                NO_COLOR=1
                RED='' GREEN='' YELLOW='' BLUE='' BOLD='' NC=''
                shift
                ;;
            --help|-h)
                cmd_help
                ;;
            --version|-v)
                cmd_version
                exit 0
                ;;
            -*)
                die "Unknown option: $1"
                ;;
            *)
                break
                ;;
        esac
    done

    # Get command
    local cmd="${1:-help}"
    shift || true

    # Dispatch command
    case "$cmd" in
        status)     cmd_status "$@" ;;
        list)       cmd_list "$@" ;;
        read)       cmd_read "$@" ;;
        write)      cmd_write "$@" ;;
        create)     cmd_create "$@" ;;
        append)     cmd_append "$@" ;;
        delete)     cmd_delete "$@" ;;
        search)     cmd_search "$@" ;;
        searchjson) cmd_searchjson "$@" ;;
        open)       cmd_open "$@" ;;
        launch)     cmd_launch "$@" ;;
        commands)   cmd_commands "$@" ;;
        command)    cmd_command "$@" ;;
        version)    cmd_version ;;
        help)       cmd_help ;;
        *)          die "Unknown command: $cmd\nRun '$SCRIPT_NAME help' for usage." ;;
    esac
}

main "$@"

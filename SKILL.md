---
name: obsidian
description: "Manage Obsidian vaults via Local REST API. Read, write, search, and manipulate notes programmatically. Use when working with Datasphere, Family-Hub, or any Obsidian vault."
license: MIT
allowed-tools: Read, Write, Edit, Bash, Grep, Glob
---

# Obsidian - Vault Management via Local REST API

## Purpose

Programmatic access to Obsidian vaults running on the Tailscale fleet (primarily bishop). Enables Claude Code to:
- Read and write notes
- Search vault contents
- Create structured notes from templates
- Append to daily notes
- Trigger Obsidian commands

## Prerequisites

### On the Target Machine (bishop)

1. **Install Obsidian** (if not already)
2. **Install Local REST API plugin**:
   - Open Obsidian
   - Settings > Community Plugins > Browse
   - Search "Local REST API"
   - Install and Enable
3. **Copy the API key** from plugin settings
4. **Store in secrets**:
   ```bash
   ~/.claude/skills/secrets-management/scripts/secrets.sh set OBSIDIAN_LOCAL_REST_API_KEY "your-key"
   ```

### On skippy (Claude Code host)

The `obsidian-api.sh` script handles SSH tunneling automatically.

## Quick Reference

```bash
# For remote vault via SSH tunnel (standard usage)
export OBSIDIAN_SSH_HOST=bishop

# Check connectivity
~/.claude/skills/obsidian/scripts/obsidian-api.sh --ssh-host bishop status

# List vault contents
~/.claude/skills/obsidian/scripts/obsidian-api.sh list Daily/

# Read a note
~/.claude/skills/obsidian/scripts/obsidian-api.sh read "Daily/2026-01-14.md"

# Create a note
echo "# New Note" | ~/.claude/skills/obsidian/scripts/obsidian-api.sh create "Inbox/test.md"

# Append to daily note
echo "- New capture" | ~/.claude/skills/obsidian/scripts/obsidian-api.sh append "Daily/2026-01-14.md"

# Search vault
~/.claude/skills/obsidian/scripts/obsidian-api.sh search "family wall"

# Open note in Obsidian
~/.claude/skills/obsidian/scripts/obsidian-api.sh open "Projects/Family-Wall.md"
```

## Commands

| Command | Description | Example |
|---------|-------------|---------|
| `status` | Check API connectivity | `obsidian-api.sh status` |
| `list [path]` | List files in vault | `obsidian-api.sh list Daily/` |
| `read <path>` | Read note content | `obsidian-api.sh read "note.md"` |
| `write <path>` | Overwrite note (stdin) | `echo "content" \| obsidian-api.sh write "note.md"` |
| `create <path>` | Create new note (stdin) | `echo "# Title" \| obsidian-api.sh create "new.md"` |
| `append <path>` | Append to note (stdin) | `echo "- item" \| obsidian-api.sh append "note.md"` |
| `delete <path>` | Delete a note | `obsidian-api.sh delete "note.md"` |
| `search <query>` | Search notes | `obsidian-api.sh search "keyword"` |
| `searchjson <query>` | Search (JSON output) | `obsidian-api.sh searchjson "keyword"` |
| `open <path>` | Open in Obsidian | `obsidian-api.sh open "note.md"` |
| `commands` | List Obsidian commands | `obsidian-api.sh commands` |
| `command <id>` | Execute command | `obsidian-api.sh command "daily-notes"` |

## Configuration

| Variable | Default | Description |
|----------|---------|-------------|
| `OBSIDIAN_API_HOST` | `bishop` | Host running Obsidian |
| `OBSIDIAN_API_PORT` | `27123` | Local REST API port |
| `OBSIDIAN_API_KEY` | (from secrets) | API key from plugin |

## Vaults

### Datasphere (Primary - To Be Created)
- **Location**: `C:\Users\josh\Documents\Datasphere`
- **Purpose**: Shared human-AI knowledge base
- **Structure**: Daily/, Projects/, Goals/, Inbox/

### Family-Hub (Local on skippy)
- **Location**: `~/Obsidian/Family-Hub`
- **Purpose**: Family task and event management
- **Access**: Direct file access (no API needed)

### SylVault (Existing on bishop)
- **Location**: `C:\Users\josh\Obsidian\SylVault`
- **Purpose**: Personal vault
- **Status**: Exists but needs plugin setup

## Integration Patterns

### Daily Capture

```bash
# Add item to today's daily note
TODAY=$(date +%Y-%m-%d)
echo "- $(date +%H:%M) Captured: $ITEM" | \
    obsidian-api.sh append "Daily/${TODAY}.md"
```

### Commitment Tracking

```bash
# Create commitment note
cat <<EOF | obsidian-api.sh create "Commitments/family-wall.md"
---
type: commitment
status: active
due: 2026-02-28
priority: high
---

# Complete Family Wall MVP

## Progress
- [ ] Phase 1: Foundation Skills
- [ ] Phase 2: Commitment Tracking
- [ ] Phase 3: Family Interface
EOF
```

### Search and Collect

```bash
# Find all pending commitments
obsidian-api.sh search "status: active" | \
    grep "Commitments/" | \
    while read line; do
        obsidian-api.sh read "$line"
    done
```

## Troubleshooting

### Can't Connect

1. **Check Obsidian is running** on bishop
2. **Check plugin is enabled**: Settings > Community Plugins > Local REST API
3. **Verify API key**: Compare stored key with plugin settings
4. **Check SSH tunnel**: `ssh bishop 'curl -k https://localhost:27123'`

### 403 Forbidden

- API key mismatch - regenerate in plugin settings and update secrets

### 404 Not Found

- Note path doesn't exist - use `list` to verify paths
- Missing `.md` extension - add it

### Connection Refused

- Obsidian not running on target host
- Plugin disabled
- Port changed (check plugin settings)

## Related Skills

- **secrets-management**: Stores API key
- **tailscale-fleet**: SSH access to bishop
- **skippy-core**: State persistence, commitment tracking

## Future Enhancements

- [ ] Batch operations (create multiple notes)
- [ ] Template expansion
- [ ] Dataview query integration
- [ ] Canvas manipulation
- [ ] Sync status checking

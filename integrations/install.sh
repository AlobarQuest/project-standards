#!/usr/bin/env bash
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
mkdir -p "$HOME/.claude/skills/backlog" "$HOME/Library/LaunchAgents"
cp "$HERE/backlog.skill.md" "$HOME/.claude/skills/backlog/SKILL.md"
chmod 0755 "$HERE/portfolio-scan.sh" "$HERE/portfolio-triage.sh" "$HERE/portfolio-init.sh"
cp "$HERE/com.devon.portfolio-scan.plist" "$HOME/Library/LaunchAgents/com.devon.portfolio-scan.plist"
launchctl unload "$HOME/Library/LaunchAgents/com.devon.portfolio-scan.plist" 2>/dev/null || true
launchctl load "$HOME/Library/LaunchAgents/com.devon.portfolio-scan.plist"
echo "Installed backlog skill and daily 03:00 portfolio-scan LaunchAgent."

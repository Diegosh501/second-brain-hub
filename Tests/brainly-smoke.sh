#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
tmp="$(/usr/bin/mktemp -d)"
trap '/bin/rm -rf "$tmp"' EXIT
/usr/bin/sed 's/^@main struct HubApp/struct HubApp/' Hub.swift > "$tmp/HubCore.swift"
/usr/bin/xcrun swiftc -parse-as-library "$tmp/HubCore.swift" Today.swift Usage.swift Launcher.swift Workspace.swift Agents.swift SystemAI.swift ReleasePanel.swift Published.swift HubHelp.swift Repository.swift PhonePortal.swift SystemOverview.swift Connectors.swift Extensions.swift Tests/BrainlySmoke.swift -o "$tmp/regression"
"$tmp/regression" "$@"

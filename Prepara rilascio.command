#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
exec ./Scripts/prepare-release.sh --local-test --output "$HOME/Desktop/Second Brain Hub - Pacchetti"

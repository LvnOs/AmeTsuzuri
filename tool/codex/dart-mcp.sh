#!/usr/bin/env bash
set -euo pipefail

repo_root=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/../.." && pwd -P)
cd -- "$repo_root"
export DART_SUPPRESS_ANALYTICS=true
export FLUTTER_SUPPRESS_ANALYTICS=true

if [[ -d .fvm/cloud/sdks ]]; then
  source "$repo_root/tool/cloud/run.sh"
  select_sdk app
  verify_sdk
  export PATH="$cloud_sdk/bin:$PATH"
elif [[ -x .fvm/flutter_sdk/bin/dart ]]; then
  export PATH="$repo_root/.fvm/flutter_sdk/bin:$PATH"
fi

if ! command -v dart >/dev/null; then
  echo "Dart SDK not found. Set up this project's Flutter SDK as described in README.md." >&2
  exit 1
fi

exec dart mcp-server "$@"

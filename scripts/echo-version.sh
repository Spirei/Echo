#!/usr/bin/env bash
# Read Echo's version metadata from the XcodeGen specification.
set -euo pipefail
case ${1:-version} in
  version) key=MARKETING_VERSION; pattern='^[0-9]+\.[0-9]+\.[0-9]+$' ;;
  build) key=CURRENT_PROJECT_VERSION; pattern='^[1-9][0-9]*$' ;;
  *) echo "usage: scripts/echo-version.sh [version|build] [project.yml|-]" >&2; exit 64 ;;
esac
source=${2:-"$(dirname "$0")/../project.yml"}
value=$(awk -v key="$key:" '$1 == key { gsub(/"/, "", $2); print $2; exit }' "$source")
[[ $value =~ $pattern ]] || { echo "Invalid Echo $key in $source" >&2; exit 65; }
printf '%s\n' "$value"

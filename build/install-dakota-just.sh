#!/usr/bin/env bash
set -euo pipefail

local_source="$1"
destination="$2"

# The profile installer already selected the recipes that may replace base files.
for recipe in 60-custom.just 60-dudley.just update.just; do
    if [[ ! -f "${destination}/${recipe}" ]]; then
        echo "Missing Dakota recipe: ${recipe}" >&2
        exit 1
    fi
done

if [[ -d "${local_source}" ]]; then
    find "${local_source}" -type f -name '*.just' -print0 \
        | sort -z \
        | xargs -0r cat >> "${destination}/60-custom.just"
fi

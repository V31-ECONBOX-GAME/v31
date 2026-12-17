#!/bin/sh
set -eu

# Compose reads env_file before prepare has run on a fresh volume.
while IFS= read -r line || [ -n "$line" ]; do
    case "$line" in
        *=*) export "$line" ;;
    esac
done < /run/harbor.env
exec "$@"

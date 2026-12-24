#!/bin/bash
#
# Copyright 2026-present the original author or authors.
#
# Licensed under the Apache License, Version 2.0 (the "License");
# you may not use this file except in compliance with the License.
# You may obtain a copy of the License at
#
#      https://www.apache.org/licenses/LICENSE-2.0
#
# Unless required by applicable law or agreed to in writing, software
# distributed under the License is distributed on an "AS IS" BASIS,
# WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
# See the License for the specific language governing permissions and
# limitations under the License.
#

# Installs the cert-manager CLI.
set -euo pipefail

usage() {
  cat <<EOF
Usage: $(basename "$0") <command>

Commands:
  status     show the installed cmctl version
  install    brew install cmctl
  uninstall  brew uninstall cmctl
EOF
}

status() {
  local version
  version=$(cmctl version --client --short 2>/dev/null) || version=missing
  printf '%-15s %s\n' cmctl "$version"
}

install() {
  brew install cmctl
  echo "installed"
}

uninstall() {
  brew uninstall cmctl
  echo "uninstalled"
}

main() {
  case ${1:-} in
    status) status ;;
    install) install ;;
    uninstall) uninstall ;;
    -h | --help) usage ;;
    *)
      usage >&2
      return 2
      ;;
  esac
}

main "$@"

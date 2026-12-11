#!/usr/bin/env bash

# shellcheck source=lib/install-flow.sh
source "${BASH_SOURCE[0]%/*}/lib/install-flow.sh"

run_installer "$@"

#!/bin/bash
# The project generator must work on a clean Crow Xcode agent, not only this Mac.
set -euo pipefail
if ! ruby -e 'gem "xcodeproj", "1.19.0"; require "xcodeproj"' >/dev/null 2>&1; then
    gem install xcodeproj --version 1.19.0 --user-install --no-document
fi

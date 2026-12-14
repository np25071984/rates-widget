#!/bin/sh
# Install the widget for the current user, or upgrade it if it is already installed.
set -e
cd "$(dirname "$0")"
kpackagetool6 --type Plasma/Applet --upgrade package >/dev/null 2>&1 \
    || kpackagetool6 --type Plasma/Applet --install package
echo "Done. Add it with: right-click the desktop > Add or Manage Widgets > Exchange Rates"
echo "If an old version is still on screen, restart Plasma: systemctl --user restart plasma-plasmashell"

#!/bin/bash
# Bastions : générer le projet, l'ouvrir dans Xcode, compiler et lancer dans le simulateur.
# Usage : ./lancer.sh ["Nom du simulateur"]
set -e
cd "$(dirname "$0")"

APPAREIL="${1:-iPhone 18 Pro Max}"

xcodegen generate
open Bastions.xcodeproj

xcodebuild -project Bastions.xcodeproj -scheme Bastions \
  -destination "platform=iOS Simulator,name=$APPAREIL" \
  -derivedDataPath build CODE_SIGNING_ALLOWED=NO build | grep -E "error|BUILD" || true

xcrun simctl boot "$APPAREIL" 2>/dev/null || true
# L'app Simulator est rangée dans Xcode : on l'ouvre par son chemin, qui suit l'Xcode actif.
# Si elle reste introuvable, le jeu s'installe et se lance quand même dans le simulateur démarré.
open -a "$(xcode-select -p)/Applications/Simulator.app" 2>/dev/null || open -a Simulator 2>/dev/null ||
  echo "Simulator introuvable : ouvre-le depuis Xcode (Xcode > Open Developer Tool > Simulator)."
xcrun simctl install "$APPAREIL" build/Build/Products/Debug-iphonesimulator/Bastions.app
xcrun simctl launch "$APPAREIL" com.bastions2026.app

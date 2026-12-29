#!/bin/zsh
# Builds NotchUser.app (Apple Silicon + Intel, macOS 14+). Needs only the Xcode Command Line Tools.
#   ./build.sh           build and install into /Applications, then open it
#   ./build.sh release   build dist/NotchUser.zip to share (does not install)
set -e
cd "$(dirname "$0")"
VERSION=1.12.0
BUNDLE_ID=io.github.notchuser
MIN_MACOS=14.0

# Documents syncs with iCloud, which re-adds attributes codesign rejects,
# so the bundle is built and signed in a temp folder and copied out at the end.
TMP=$(mktemp -d)
APP=$TMP/NotchUser.app
mkdir -p $APP/Contents/MacOS $APP/Contents/Resources

# One binary per architecture, glued together with lipo.
for ARCH in arm64 x86_64; do
  swiftc -O -swift-version 5 -parse-as-library -target $ARCH-apple-macos$MIN_MACOS \
    -o $TMP/NotchUser-$ARCH main.swift SettingsComponents.swift SettingsAlive.swift SettingsView.swift NusySettings.swift MacHealth.swift NusyExpression.swift NusyMotion.swift NusyBubbleLayout.swift NusyActions.swift NusyThoughtBubble.swift NusyCommandIntent.swift NusyCommandActions.swift NusyMusic.swift NusyCalculator.swift NusyReplyLayout.swift NusyHearing.swift NusySound.swift NusyUtilities.swift NusyAIPlan.swift NusyAppleAI.swift NusyOllamaAI.swift NusyAI.swift NusyEverydayIntent.swift NusyEverydayActions.swift NusyWeather.swift NusyAudioDSP.swift NusyAudioPreprocessor.swift NusyAudioCapture.swift NusyWakeWordEngine.swift NusyVoiceLearning.swift NusyMic.swift NusyFollowUp.swift NusyCallLearning.swift NusyPower.swift NusySimpleWake.swift NusyWakePermissions.swift NusyFileIntent.swift NusyFileMatch.swift NusyMeaning.swift NusyRoutineIntent.swift NusyRoutines.swift NusyAgendaIntent.swift NusyDeviceIntent.swift NusyAgenda.swift NusyFiles.swift NusyCloudWire.swift NusyCloudStream.swift NusyVault.swift NusyPermissions.swift NusyCloudAI.swift NusyOrganizer.swift NusyTidy.swift NusyDuplicates.swift SpotifyAccount.swift NusyRecall.swift NusyLastReply.swift NusyDiscovery.swift NotchMeeting.swift NotchContrast.swift PlayerLayoutModel.swift PlayerLayouts.swift
done
lipo -create $TMP/NotchUser-arm64 $TMP/NotchUser-x86_64 -output $APP/Contents/MacOS/NotchUser

cp Assets/NusyWakePT.plist "$APP/Contents/Resources/"
cp -R Assets/NusySounds $APP/Contents/Resources/NusySounds

# Now Playing helper, loaded into /usr/bin/perl at runtime (see helper.m).
clang -O2 -dynamiclib -fobjc-arc -framework Foundation -arch arm64 -arch x86_64 -mmacosx-version-min=$MIN_MACOS \
  -o $APP/Contents/Resources/helper.dylib helper.m
codesign --force --sign - $APP/Contents/Resources/helper.dylib

# The notch command (notch run, notch notify...), linked into the PATH from Settings → Add-ons.
cp Tools/notch $APP/Contents/Resources/notch
chmod +x $APP/Contents/Resources/notch

# Icon: Assets/AppIcon.png (made from Assets/logo.png by Tools/make_icon.swift) -> AppIcon.icns.
[ -f Assets/AppIcon.png ] || swift Tools/make_icon.swift Assets/logo.png Assets/AppIcon.png
ICONSET=$TMP/AppIcon.iconset
mkdir -p $ICONSET
for S in 16 32 128 256 512; do
  sips -z $S $S Assets/AppIcon.png --out $ICONSET/icon_${S}x${S}.png >/dev/null
  sips -z $((S * 2)) $((S * 2)) Assets/AppIcon.png --out $ICONSET/icon_${S}x${S}@2x.png >/dev/null
done
iconutil -c icns $ICONSET -o $APP/Contents/Resources/AppIcon.icns

cat > $APP/Contents/Info.plist <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleIdentifier</key><string>$BUNDLE_ID</string>
  <key>CFBundleName</key><string>NotchUser</string>
  <key>CFBundleDisplayName</key><string>NotchUser</string>
  <key>CFBundleExecutable</key><string>NotchUser</string>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>$VERSION</string>
  <key>CFBundleVersion</key><string>$VERSION</string>
  <key>LSMinimumSystemVersion</key><string>$MIN_MACOS</string>
  <key>LSApplicationCategoryType</key><string>public.app-category.utilities</string>
  <key>LSUIElement</key><true/>
  <key>CFBundleDevelopmentRegion</key><string>en</string>
  <key>CFBundleLocalizations</key><array><string>en</string><string>pt</string><string>es</string></array>
  <key>NSAppleEventsUsageDescription</key><string>To show and control the music playing in Spotify and Apple Music, and to send your quick note to Notes.</string>
  <key>NSCameraUsageDescription</key><string>The notch mirror shows your camera so you can check yourself before a call. Nothing is recorded.</string>
  <key>NSMicrophoneUsageDescription</key><string>To hear voice commands and learn how you say Nusy. When listening for Nusy is enabled, the microphone stays on.</string>
  <key>NSDownloadsFolderUsageDescription</key><string>So Nusy can find, bring and tidy files when you ask.</string>
  <key>NSDesktopFolderUsageDescription</key><string>So Nusy can find, bring and tidy files when you ask.</string>
  <key>NSDocumentsFolderUsageDescription</key><string>So Nusy can find, bring and tidy files when you ask.</string>
  <key>NSRemindersFullAccessUsageDescription</key><string>So Nusy can add and show reminders when you ask. NotchUser sends them nowhere.</string>
  <key>NSCalendarsFullAccessUsageDescription</key><string>So Nusy can add, change and show events when you ask. NotchUser sends them nowhere.</string>
  <key>NSSpeechRecognitionUsageDescription</key><string>To understand voice commands. Listening for Nusy and teaching its name use only on-device recognition.</string>
  <key>CFBundleURLTypes</key><array><dict>
    <key>CFBundleURLName</key><string>$BUNDLE_ID</string>
    <key>CFBundleURLSchemes</key><array><string>notchuser</string></array>
  </dict></array>
</dict></plist>
EOF
# The macOS permission prompt in each language.
typeset -A PERM_TEXT
PERM_TEXT=(
  en "To show and control the music playing in Spotify and Apple Music, and to send your quick note to Notes."
  pt "Para mostrar e controlar a música do Spotify e do Apple Music, e para mandar sua nota rápida para o Notas."
  es "Para mostrar y controlar la música de Spotify y Apple Music, y para enviar tu nota rápida a Notas."
)
typeset -A CAM_TEXT
CAM_TEXT=(
  en "The notch mirror shows your camera so you can check yourself before a call. Nothing is recorded."
  pt "O espelho do notch mostra sua câmera para você se conferir antes de uma chamada. Nada é gravado."
  es "El espejo del notch muestra tu cámara para que te veas antes de una llamada. No se graba nada."
)
typeset -A MIC_TEXT
MIC_TEXT=(
  en "To hear voice commands and learn how you say Nusy. When listening for Nusy is enabled, the microphone stays on."
  pt "Para ouvir comandos de voz e aprender como você diz Nusy. Ao ativar a escuta por Nusy, o microfone fica ligado."
  es "Para oír órdenes de voz y aprender cómo dices Nusy. Al activar la escucha de Nusy, el micrófono queda encendido."
)
typeset -A SPEECH_TEXT
SPEECH_TEXT=(
  en "To understand voice commands. Listening for Nusy and teaching its name use only on-device recognition."
  pt "Para entender comandos de voz. A escuta por Nusy e o aprendizado do nome usam apenas o reconhecimento no Mac."
  es "Para entender órdenes de voz. La escucha de Nusy y el aprendizaje del nombre usan solo el reconocimiento en el Mac."
)
typeset -A FILES_TEXT
FILES_TEXT=(
  en "So Nusy can find, bring and tidy files when you ask."
  pt "Para a Nusy achar, trazer e organizar arquivos quando você pedir."
  es "Para que Nusy busque, traiga y ordene archivos cuando lo pidas."
)
typeset -A REMIND_TEXT
REMIND_TEXT=(
  en "So Nusy can add and show reminders when you ask. NotchUser sends them nowhere."
  pt "Para a Nusy criar e mostrar lembretes quando você pedir. O NotchUser não envia nada disso."
  es "Para que Nusy cree y muestre recordatorios cuando lo pidas. NotchUser no envía nada de eso."
)
typeset -A CAL_TEXT
CAL_TEXT=(
  en "So Nusy can add, change and show events when you ask. NotchUser sends them nowhere."
  pt "Para a Nusy criar, mudar e mostrar compromissos quando você pedir. O NotchUser não envia nada disso."
  es "Para que Nusy cree, cambie y muestre eventos cuando lo pidas. NotchUser no envía nada de eso."
)
for LANG_CODE in en pt es; do
  mkdir -p $APP/Contents/Resources/$LANG_CODE.lproj
  echo "\"NSAppleEventsUsageDescription\" = \"$PERM_TEXT[$LANG_CODE]\";" > $APP/Contents/Resources/$LANG_CODE.lproj/InfoPlist.strings
  echo "\"NSCameraUsageDescription\" = \"$CAM_TEXT[$LANG_CODE]\";" >> $APP/Contents/Resources/$LANG_CODE.lproj/InfoPlist.strings
  echo "\"NSMicrophoneUsageDescription\" = \"$MIC_TEXT[$LANG_CODE]\";" >> $APP/Contents/Resources/$LANG_CODE.lproj/InfoPlist.strings
  echo "\"NSSpeechRecognitionUsageDescription\" = \"$SPEECH_TEXT[$LANG_CODE]\";" >> $APP/Contents/Resources/$LANG_CODE.lproj/InfoPlist.strings
  echo "\"NSRemindersFullAccessUsageDescription\" = \"$REMIND_TEXT[$LANG_CODE]\";" >> $APP/Contents/Resources/$LANG_CODE.lproj/InfoPlist.strings
  echo "\"NSCalendarsFullAccessUsageDescription\" = \"$CAL_TEXT[$LANG_CODE]\";" >> $APP/Contents/Resources/$LANG_CODE.lproj/InfoPlist.strings
  for DIR_KEY in Downloads Desktop Documents; do
    echo "\"NS${DIR_KEY}FolderUsageDescription\" = \"$FILES_TEXT[$LANG_CODE]\";" >> $APP/Contents/Resources/$LANG_CODE.lproj/InfoPlist.strings
  done
done
# Ad-hoc signatures are identified by their hash, which changes with every build, so macOS
# would forget the privacy permissions (Screen Recording, Camera, Automation) after each update.
# Identify the app by its bundle ID instead, so permissions carry over between versions.
codesign --force --sign - -r="designated => identifier \"$BUNDLE_ID\"" $APP

if [ "${1:-}" = "release" ]; then
  mkdir -p dist
  rm -f dist/NotchUser.zip
  ditto -c -k --norsrc --keepParent $APP dist/NotchUser.zip
  rm -rf $TMP
  echo "ok: $(pwd)/dist/NotchUser.zip"
  exit 0
fi

# Installs straight into /Applications so there is only ever one copy running.
pkill -x NotchUser || true
pkill -x NotchPlayer || true  # the app's old name
rm -rf NotchUser.app /Applications/NotchUser.app
ditto --norsrc $APP /Applications/NotchUser.app
rm -rf $TMP
open /Applications/NotchUser.app
echo "ok: /Applications/NotchUser.app"

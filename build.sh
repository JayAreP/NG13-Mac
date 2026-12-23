#!/bin/zsh
# build, bundle, sign. lands in dist/
set -euo pipefail
cd "${0:A:h}"

# same identity every build or accessibility forgets us
ident="${SIGN_ID:-Apple Development}"
app=dist/NG13.app

swift build -c release --arch arm64
bin=$(swift build -c release --arch arm64 --show-bin-path)

rm -rf $app
mkdir -p $app/Contents/MacOS $app/Contents/Resources
cp $bin/NG13 $app/Contents/MacOS/NG13
cp Resources/Info.plist $app/Contents/Info.plist
if [[ -f Resources/NG13.icns ]]; then
    cp Resources/NG13.icns $app/Contents/Resources/
fi
# the board picture the settings window draws on
cp Resources/g13-board.png $app/Contents/Resources/

codesign --force --sign "$ident" --timestamp=none $app
codesign --verify $app

rm -f dist/NG13.zip
ditto -c -k --keepParent $app dist/NG13.zip
echo "built $app"

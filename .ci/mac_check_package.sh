#!/bin/bash
# mac_check_package.sh <dmg> <arm64|x86_64> <output dir>
# Checks a macOS package the way a player gets it: every library is in the
# bundle or part of macOS, the architecture and the signature are right, and
# the program starts. Everything it finds is in the output dir.
DMG="$1"; ARCH="$2"; OUT="$3"
mkdir -p "$OUT"; OUT="$(cd "$OUT" && pwd)"
W="$(mktemp -d)"; bad=0
err() { echo "::error::$*"; bad=1; }

yes | PAGER=cat hdiutil attach -nobrowse -readonly -mountpoint "$W/dmg" "$DMG" > "$OUT/hdiutil.txt" || { err "$DMG doesn't open"; exit 1; }
APP="$(find "$W/dmg" -maxdepth 3 -type d -name '*.app' | head -n 1)"
[ -n "$APP" ] || { err "no app in $DMG"; exit 1; }
ditto "$(dirname "$APP")" "$W/game"; hdiutil detach "$W/dmg" -quiet
APP="$W/game/$(basename "$APP")"; EXE="$APP/Contents/MacOS/Etterna"
echo "$(basename "$DMG"): $(lipo -archs "$EXE")"

# 1. libraries and architecture
find "$W/game" -type f -print0 | while IFS= read -r -d '' f; do
	case "$(file -b "$f")" in Mach-O*) echo "$f" ;; ELF*) echo "$f" >> "$OUT/elf.txt" ;; esac
done > "$OUT/programs.txt"
[ -s "$OUT/elf.txt" ] && err "Linux files in the package: $(cat "$OUT/elf.txt")"
grep -qx "$EXE" "$OUT/programs.txt" || err "no program at $EXE"
while IFS= read -r f; do
	echo "== ${f#"$W/game/"}: $(lipo -archs "$f")"
	lipo -archs "$f" | grep -qw "$ARCH" || err "${f#"$W/game/"} has no $ARCH"
	while IFS= read -r lib; do
		echo "   $lib"
		case "$lib" in
		/usr/lib/*|/System/*) ;;
		@rpath/*|@executable_path/../Frameworks/*)
			[ -f "$APP/Contents/Frameworks/${lib##*/}" ] || err "${f##*/} needs $lib, which isn't in the bundle" ;;
		*) err "${f##*/} needs $lib, which players don't have" ;;
		esac
	done < <(otool -arch "$ARCH" -L "$f" | tail -n +2 | sed 's/^[[:space:]]*//; s/ (compat.*//')
done < "$OUT/programs.txt" > "$OUT/libraries.txt"
cat "$OUT/libraries.txt"
grep '^::error' "$OUT/libraries.txt" > /dev/null && bad=1
otool -arch "$ARCH" -l "$EXE" | grep -A2 LC_RPATH | sed -n 's/^ *path \(.*\) (offset.*/\1/p' > "$OUT/rpaths.txt"
[ "$(cat "$OUT/rpaths.txt")" = "@executable_path/../Frameworks" ] || err "library search paths: $(tr '\n' ' ' < "$OUT/rpaths.txt")"

# 2. signature
codesign --verify --deep --strict --verbose=2 "$APP" 2>&1 | tee "$OUT/codesign.txt"
[ "${PIPESTATUS[0]}" = 0 ] || err "the signature isn't valid"

# 3. start: --version goes through all the libraries and exits
perl -e 'alarm 120; exec @ARGV' "$EXE" --version > "$OUT/version.txt" 2>&1; rc=$?
echo "--version: exit code $rc"; tail -n 20 "$OUT/version.txt"
[ "$rc" = 0 ] || err "the program doesn't start (exit code $rc)"

# 4. a normal start for 60 s. The runner has no real graphics card, so only a
# program that macOS itself refuses fails the job; the rest is for reading.
mkdir -p "$W/game/Save"
printf '[Options]\nAutoConnectMultiplayer=0\nEnableDiscord=0\nWindowed=1\nDisplayWidth=1280\nDisplayHeight=720\n' > "$W/game/Save/Preferences.ini"
"$EXE" > "$OUT/start.txt" 2>&1 & pid=$!
for t in 15 30 45 60; do
	sleep 15; kill -0 $pid 2>/dev/null || break
	screencapture -x "$OUT/start-$t.png" 2>/dev/null
done
if kill -0 $pid 2>/dev/null; then
	echo "still running after 60 s"; kill $pid; sleep 5; kill -9 $pid 2>/dev/null
else
	wait $pid; echo "::warning::the program ended by itself, exit code $?"
fi
grep -E 'dyld|Library not loaded|code signature' "$OUT/start.txt" && err "macOS didn't load the program"
cp -R "$W/game/Logs" "$OUT/" 2>/dev/null
tail -n 25 "$OUT/start.txt"
exit $bad

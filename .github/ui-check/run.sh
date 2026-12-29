#!/bin/bash
set -x
root="$RUNNER_TEMP/ui"; mkdir -p "$root/out" "$root/books"
swift .github/ui-check/book.swift "$root/books/Sample Book.pdf"
export BOOKSIDE_DATA_DIR="$root/data"
app=dist/Bookside.app/Contents/MacOS
"$app/bookside-cli" import "$root/books/Sample Book.pdf"
sqlite3 "$root/data/library.sqlite3" "INSERT INTO settings(key,value) VALUES('pageLayout','twoPages') ON CONFLICT(key) DO UPDATE SET value=excluded.value;"
"$app/Bookside" --open "$root/books/Sample Book.pdf" > "$root/app.log" 2>&1 &
pid=$!
shot() { sleep "${2:-3}"; screencapture -x "$root/out/$1.png"; }
ui() { osascript -e "tell application \"System Events\" to tell (first process whose unix id is $pid)" -e "$1" -e "end tell"; }
sleep 12; ui 'set frontmost to true'
ui 'set position of window 1 to {0, 25}'; ui 'set size of window 1 to {1500, 900}'
shot 1-cover
ui 'click menu item "Next Page" of menu 1 of menu bar item "Go" of menu bar 1'; shot 2-pages-2-3
ui 'click menu item "Next Page" of menu 1 of menu bar item "Go" of menu bar 1'; shot 3-pages-4-5
ui 'click menu item "Previous Page" of menu 1 of menu bar item "Go" of menu bar 1'; shot 4-back-to-2-3
ui 'click menu item "Notes" of menu 1 of menu bar item "View" of menu bar 1'; shot 5-notes
ui 'click menu item "Quotes" of menu 1 of menu bar item "View" of menu bar 1'; shot 6-quotes
ui 'click menu bar item "Book" of menu bar 1'; shot 7-book-menu 2; ui 'key code 53'
ui 'click menu item "Back to Library" of menu 1 of menu bar item "Go" of menu bar 1'; shot 8-library
ui 'keystroke "," using command down'; shot 9-settings
sqlite3 "$root/data/library.sqlite3" "SELECT id,last_page FROM books; SELECT key,value FROM settings;" || sqlite3 "$root/data/library.sqlite3" ".schema books"
kill -0 $pid && echo APP_STILL_RUNNING; tail -20 "$root/app.log"; kill $pid
set +x
for f in "$root"/out/*.png; do
  sips -Z 1300 -s format jpeg -s formatOptions 55 "$f" --out "${f%.png}.jpg" >/dev/null
  echo "BEGIN_IMAGE $(basename "${f%.png}")"; base64 -b 3000 -i "${f%.png}.jpg"; echo "END_IMAGE"
done
exit 0

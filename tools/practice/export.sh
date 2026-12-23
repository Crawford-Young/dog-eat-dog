#!/bin/sh
# just export-practice-windows: builds the practice download (issue #11) into build/<folder>.
# usage: export.sh [preset] [folder] [program]
set -eu

preset="${1:-Practice Windows}"
folder="${2:-dog-eat-dog-practice-windows}"
program="${3:-DogEatDogPractice.exe}"
godot="${GODOT:-godot}"

cd "$(dirname "$0")/../.."
out="build/$folder"
log="build/$folder.log"
mkdir -p "$out"
touch build/.gdignore  # or Godot imports its own output
rm -f "${out:?}"/*

status=0
"$godot" --headless --verbose --path . --export-release "$preset" "$out/$program" >"$log" 2>&1 ||
	status=$?
"$godot" --headless --path . -s res://tools/practice/write_texts.gd -- "$out" >>"$log" 2>&1 ||
	status=$?

# An export can exit 0 and be broken, so the log and the files are read too.
if grep -E "ERROR:|WARNING:|Failed to load" "$log"; then status=1; fi
if ! grep -q "Storing File:.*scenes/practice/practice\.tscn" "$log"; then
	echo "error: the practice list is not in the program" >&2
	status=1
fi
if grep -E "Storing File: *(res://)?(addons/gut/|tests/|node_modules/|scenes/dev/|scripts/dev/|tools/|package\.json|\.gutconfig\.json)" "$log"; then
	echo "error: dev or test files are in the program (lines above)" >&2
	status=1
fi
for file in "$program" "READ ME.txt" "GODOT LICENCE.txt"; do
	if [ ! -s "$out/$file" ]; then echo "error: no $out/$file" >&2; status=1; fi
done
if [ "$status" -ne 0 ]; then
	echo "error: the export failed; the whole log is $log" >&2
	exit 1
fi
ls -l "$out"

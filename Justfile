# GODOT overrides; else the winget 4.7.1 console exe on Windows and `godot` on PATH elsewhere (cloud sessions, CI)
godot := env_var_or_default("GODOT", if os() == "windows" { "C:/Users/young/AppData/Local/Microsoft/WinGet/Packages/GodotEngine.GodotEngine_Microsoft.Winget.Source_8wekyb3d8bbwe/Godot_v4.7.1-stable_win64_console.exe" } else { "godot" })

# run the game
run:
    "{{godot}}" --path .

# open the editor
edit:
    "{{godot}}" --path . -e

# playtest lab — run one activity in isolation
lab:
    "{{godot}}" --path . res://scenes/dev/lab.tscn

# playtest lab for the evening's activities (#20), riding on its own evening clock
evening-lab:
    "{{godot}}" --path . res://scenes/dev/evening_lab.tscn

# headless unit tests
test:
    "{{godot}}" --headless --path . -s addons/gut/gut_cmdln.gd -gconfig=.gutconfig.json

# headless unit tests for one script — just test-one tests/unit/test_day_clock.gd
test-one file:
    "{{godot}}" --headless --path . -s addons/gut/gut_cmdln.gd -gtest=res://{{file}} -gexit

# headless autoplay bot — just autoplay days=30 seed=1 profile=sharp [out=report.json]
autoplay *args:
    "{{godot}}" --headless --fixed-fps 60 --path . -s res://scripts/dev/autoplay.gd -- {{args}}

# dev lab for the lose-face microgames (#27): each one, fun night, overlays, obituary
face-lab:
    "{{godot}}" --path . res://scenes/dev/face_lab.tscn

# the practice list, for judging one part of the game alone (scenes/practice)
practice:
    "{{godot}}" --path . res://scenes/practice/practice.tscn

# import assets headlessly (after adding/editing scenes or assets); node_modules is kept out of the scan
import:
    if [ -d node_modules ]; then touch node_modules/.gdignore; fi
    "{{godot}}" --headless --path . --import

# make every sound in assets/sfx (tools/make_sfx.gd), then import them
sfx: && import
    "{{godot}}" --headless --path . -s res://tools/make_sfx.gd

# rebuild global script-class cache (after adding any class_name script)
cache:
    "{{godot}}" --headless --editor --quit --path .

# export web build (needs the 4.7.1 web nothreads template; CI installs it). Extra flags pass through: just export-web --verbose
export-web *flags:
    mkdir -p build/web
    touch build/.gdignore
    "{{godot}}" --headless --path . {{flags}} --export-release "Web" build/web/index.html

# export the practice build: the same game, opening on the practice list. Flags pass through as in export-web
export-practice *flags:
    mkdir -p build/practice
    touch build/.gdignore
    "{{godot}}" --headless --path . {{flags}} --export-release "Practice" build/practice/index.html

# fold the practice build into one .html that plays by double click, with no network (needs just export-practice, Node)
export-practice-file:
    mkdir -p build/practice-file
    "{{godot}}" --headless --path . -s res://tools/practice/write_texts.gd -- build/practice-file
    node tools/practice/one_file.mjs build/practice "build/practice-file/GODOT LICENCE.txt" build/practice-file/dog-eat-dog-practice.html

# fold the web build, the whole game, into one .html that plays by double click (needs just export-web, Node)
export-game-file:
    mkdir -p build/game-file
    "{{godot}}" --headless --path . -s res://tools/practice/write_texts.gd -- build/game-file
    rm "build/game-file/READ ME.txt" # it explains the practice build
    node tools/practice/one_file.mjs build/web "build/game-file/GODOT LICENCE.txt" build/game-file/dog-eat-dog.html

# export the practice build as one Windows program with its texts (needs the 4.7.1 Windows template; CI installs it)
export-practice-windows:
    GODOT="{{godot}}" sh tools/practice/export.sh

# serve the web build locally
serve:
    npx serve build/web -p 8060

# serve the practice build locally
serve-practice:
    npx serve build/practice -p 8060

# play the web build in Chrome: ordinary days, a fun night, a sick day, a career and a restart in the one file, or just the ones named (needs just export-web, just export-game-file, pnpm install, Google Chrome)
web-day *scenarios:
    GODOT="{{godot}}" node tests/web/web_day.mjs {{scenarios}}

# open every entry of the practice build in Chrome (needs just export-practice, pnpm install, Google Chrome)
web-practice *entries:
    node tests/web/practice.mjs {{entries}}

# play one entry of every kind in the one-file practice build, opened from disk (needs just export-practice-file, pnpm install, Google Chrome)
web-practice-file:
    node tests/web/practice_file.mjs

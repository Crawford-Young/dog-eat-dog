# Dog Eat Dog

A cute chibi dog climbs the corporate ladder in a pastel all-animal office. The world says it's dog-eat-dog; the truth is everyone wants to help you — if you take care of yourself and show up for others. Every daily task is a tactile minigame whose difficulty reflects your self-care. Retire when your savings hit the target. You are never fired and never die — the worst case is the mailroom and a sick day.

## Stack

| Concern | Tool |
|---|---|
| Engine | Godot 4.7.1 |
| Language | GDScript |
| Testing | GUT 9.7.1 (headless) |
| Task runner | Just |
| Commits | Conventional Commits (commitlint + husky) |

## Commands

| Command | What |
|---|---|
| `just run` | Run the game |
| `just edit` | Open the Godot editor |
| `just lab` | Open the dev lab — day presets and single-activity launchers |
| `just evening-lab` | Open the dev lab for the evening's activities |
| `just face-lab` | Open the dev lab for the microgames — each one alone, a fun night, a hazard, the boss, the obituary |
| `just test` | Headless GUT unit tests |
| `just sfx` | Remake every sound in `assets/sfx/` and import it |
| `just import` | Headless asset/scene reimport |
| `just cache` | Rebuild script-class cache (after new `class_name`) |
| `just practice` | Open the practice list: one part of the game at a time, without playing up to it |
| `just export-web` | Export the web build to `build/web/` |
| `just export-practice` | Export the practice build to `build/practice/` |
| `just export-practice-file` | Fold that build into one page that plays by double click, `build/practice-file/dog-eat-dog-practice.html` (needs `just export-practice` and Node) |
| `just export-game-file` | Fold the web build, the whole game, into one page the same way, `build/game-file/dog-eat-dog.html` (needs `just export-web` and Node) |
| `just export-practice-windows` | Export the practice build as one Windows program to `build/dog-eat-dog-practice-windows/` |
| `just serve-practice` | Serve the practice build on http://localhost:8060 |
| `just serve` | Serve the web build on `:8060` |
| `just web-day` | Play the web build in headless Chrome, with real mouse and keys: `days` (day 1, takeout on day 2, a coffee on day 3), `fun_night` and `sick`, then in the one-file game opened from disk `career` (five days in a row, one of them closed halfway and carried on) and `restart` (the same file from a copy of the project where the first day's pay is enough to retire on), or just the ones you name (needs `just export-web`, `just export-game-file`, `pnpm install` and Google Chrome) |
| `just web-practice` | Open every practice entry in headless Chrome (needs `just export-practice`, `pnpm install` and Google Chrome) |
| `just web-practice-file` | Play one entry of every kind in the one-file build, opened from disk in headless Chrome (needs `just export-practice-file`, `pnpm install` and Google Chrome) |
| `just autoplay days=N seed=S profile=sharp\|sloppy\|middling [out=C:/fwd/slashes.json] [tune=key:value,...]` | Headless bot plays N days and prints a per-slot report |

Override the Godot binary with the `GODOT` env var.

`just autoplay` prints a markdown report: per slot, `n`, median / p90 / max seconds, median score and a `misses` column (games lost, i.e. `failed`), plus late arrivals, sick days, the final role, league seat, savings and reputation, the microgames won and lost by name, and every season end (a count by outcome and a log). For tuning it also prints the mean reputation at the league close, the mean reputation move of each game and event, the watched shifts, and what each dinner gave in energy and bedtime. `tune=` overrides numeric `BalanceConfig` values for that run only, e.g. `tune=fun_night_chance:0,hazard_chance:0`; an unknown name exits 2. `out=` also writes the same tally as JSON (`misses` is a per-slot map; wall time is omitted so runs diff byte-for-byte). A missed game's seconds include its ~1.5 s gag. Give `out=` forward slashes — backslashes get eaten and the write fails with "could not write".

## Losing a Game

Every playable slot can be lost. A game lost on its own timer or score pops a gag, then a MISS. The drives and free time have no closing gag, since the clock judges them as they end, and neither has a fun night, since each lost game in it popped its own. A loss costs a little energy and reputation (drive, drive home, work, free time and a fun night are charged through their own rules instead). The coffee cart and the dinner choice are breathers, not games: nothing there can be lost (the pan that cook opens can).

| Slot | Lost when |
|---|---|
| Wake | the bar is not full at the timeout |
| Brush / Shower | the timeout |
| Clothes | the dog is not dressed at the timeout |
| Breakfast | the timeout, or 0 of 3 hits |
| Lunch | no hits |
| Work (both shifts, burst and triage) | score below 0.5 |
| Drive | arrival past 8:00 |
| Drive home | home past 21:46 |
| Cooking | the 3rd spoiled step, or the pan's timer |
| Free time | bed in the late band |
| Mandatory fun night | half or fewer of its games won |

**Day 1 teaches every game.** The first time each one comes up, a card shows the input in a few words and a moving picture. The day stands still behind it, clock included, and nothing is charged. Do the input once, press ENTER or click, and the game starts. The drive home's card leads with the time to be home by. The pan teaches each of its verbs and free time each activity, as they first turn up. From day 2 there are none; starting over brings them back.

A MISS says what went wrong: under the word is the dumb way the dog just lost face ("Overslept the meeting about punctuality"), and the stamp stays up 1.8 seconds instead of 0.8 so it can be read. A lost microgame shows its line under its own stamp. Only a fun night's MISS has no line, because each lost game in it already had one.

The HUD stays up across slots. A **HIT / MISS / SKIP** stamp flashes mid-screen after each game, and the strip under the day label keeps a ✅ / ❌ / – per game. A bar along the bottom counts down the game's timer (for the drive, drive home, free time and a fun night it reads the clock instead). Top-right is 🦴 savings against the retire target; top-left is the dog's standing, its title, seat and the seats it moved at the last close ("mailroom · #3 of 8 +2"). The office's news (a warning, rank news, a late arrival) stamps mid-screen too, as a sentence held for its reading time. Click or `Space` moves past it, and past the sleep and sick-day lines, once half a second has gone by, so a click or mash still in flight never skips it.

## Losing Face

From the second day on, the office can go wrong in the middle of a shift. What it puts at stake is reputation, counted here out of 100 (the game never shows the number, only the league seat it earns).

| What | Can happen | Chance | At stake |
|---|---|---|---|
| Office hazard | day 2 on, in either work shift | 30% a shift | 3 if you lose it |
| The boss walks by | day 3 on, in either work shift | 20% a shift | 6 if you are caught |
| The boss watches | day 5 on, a whole work shift | 15% a shift | the shift counts double |
| Mandatory fun night | day 4 on, the evening after a work day | 15% an evening | up 16 to 24, or down 12 to 24 |

**A hazard** is one microgame of two to three seconds that lands on the work game without warning: a jammed printer, a standing desk, a reply-all storm, fish in the microwave or a fire drill. **The boss walking by** is announced: a shadow crosses the desk over a line about footsteps, then he takes 1.4 to 1.9 seconds to reach the desk, and the game has to be hidden by then. The work game and its timer stop until it is over and for a moment after, so either one costs reputation when lost, never shift time. Handling one earns nothing.

**The boss watching** is no microgame. He stands in the corner for the whole shift, words and emails give you three quarters of their usual time, emails come faster, and the shift moves reputation as much as two like it would, for better or worse.

**A mandatory fun night** takes the whole evening: no drive home, no dinner, no free time. Three or four microgames run back to back, drawn from mini golf, bowling, a trust fall, karaoke, a potluck and an escape room. Win more than half and reputation goes up; anything less and it goes down, by the most when every game went the same way. That is the biggest swing of any office event on purpose, though a badly botched work shift can still cost more: a whole work day normally passes before the league reads it, and a clean sweep is still worth about a seat by then. Each game takes 25 minutes off the evening clock on top of the time it is played, so bed is a mid night whichever way it went.

**The career obituary.** Every dumb way is remembered for the whole run, the day's own losses and the microgames alike. When the dog retires, the ending reads them out, most frequent first, with a count on the repeats, and names the first of them as the cause: "Here lies your dignity." The dog itself is fine. A new run starts with a clean record.

## Picking up where you left off

The game saves by itself each time a new day starts, and never inside a day. Close it on day 3 and the next time it opens it offers one choice: carry on from day 3, or start over, which asks once more before the old run goes. Carrying on starts that morning again, and the day rolls the same way as before. Retiring clears the save. There is one save, in the browser's own storage (or the user folder on a desktop), so another browser or a private window does not have it. With the game open twice, the last morning to start is the one that is kept.

Nothing about the save ever stops the game. When the last run is damaged, comes from another version of the game, or cannot be kept in this browser, a new one starts and one line at the bottom says so.

## Sound

Six short cues and no music: a hit, a miss, a stamp for a skip, a low-timer tick, an alarm and a phone buzz. Each one only repeats something already on screen, so the game plays the same without them. The office's news stamps are silent. Press `1` to mute or unmute, anywhere in the game; the label in the bottom-right corner shows which, and the choice is remembered. In a browser nothing sounds before the first click or key press.

| Sound | When |
|---|---|
| Hit, miss, skip stamp | With the HIT, MISS or SKIP stamp as a game ends; hit and miss also as an office interruption's or a fun night game's result card goes up |
| Low timer | Up to three ticks as the timer bar along the bottom runs low, wherever running out ends or loses the slot (so not over a fun night, and never on a microgame's own bar) |
| Alarm | Once, as the wake game starts |
| Phone buzz | Once, as a quick scroll's card comes up in free time |

The sounds are made by a script, `tools/make_sfx.gd`, not recorded or downloaded. To change one, edit its row there and run `just sfx`, which rewrites `assets/sfx/`. A test fails when the files and the script disagree.

## Web Export

CI exports the web build on every PR and push to main, and uploads it as the `web-build` artifact (kept 14 days). To play it without installing templates, download it into `build/web/` and run `just serve`:

```sh
gh run download <run-id> -n web-build -D build/web
just serve        # http://localhost:8060
```

The **Web day** workflow (`.github/workflows/web-day.yml`) exports the same preset and runs `just web-day` on it: it fails on a console error, a page error, a slot that never ends or comes out of turn, or a purchase that takes no money, and uploads the console log and screenshots as `web-day`. It plays the one-file game from disk too, with the network off: five days in a row (a day in bed counts as one), closing the page on the third or the next one at work and carrying on, then starting over; and a run that retires and starts again. Only the first of those is the file as it ships: the second is a copy where one day's pay is enough to retire on. Start it by hand from the Actions tab; a PR runs it only when it changes the checks, the packages, the Justfile, the export presets, the one-file tool or the practice build. It also runs `just web-practice`, which opens every practice entry, saves a record, and checks that a click on the list brings sound.

**As one file**, the whole game plays by double click, with no network, on any computer with Chrome or Edge, a mouse and a keyboard. Open **Actions**, then **CI**, then the newest green run on `main`, and download `dog-eat-dog.html` at the bottom of its page (signed in to GitHub; kept for 14 days, about 18 MB). There is no title screen: it opens on day 1's alarm. It opens on the choice to carry on instead, once there is a saved run.

To export locally instead, one-time setup: install the 4.7.1 export templates (`Godot_v4.7.1-stable_export_templates.tpz` from the GitHub release) — extract the `templates/web_*` files to `%APPDATA%\Godot\export_templates\4.7.1.stable\`. The committed `export_presets.cfg` uses the nothreads template (`thread_support=false`), so the build runs without COOP/COEP headers. Then:

```sh
just export-web   # build/web/ (gitignored)
just serve        # http://localhost:8060
```

## Practice Build

The same game, opening on a list of single things to try: morning typing in each role, the drive home (and two with the same cars every try, one that cannot be won and one that is hard), the pan, free time, a fun night, the lesson cards or a full day.

**As one file**, on any computer with Chrome or Edge, a mouse and a keyboard:

1. Open **Actions**, then **CI**, then the newest green run on `main`. Download `dog-eat-dog-practice.html` at the bottom of its page (you have to be signed in to GitHub; it is kept for 14 days). It is about 18 MB and not zipped.
2. Double-click it. The game and everything it needs are inside, so it plays with no network.
3. When you are done, click **save my tries**. The browser downloads the record.

CI opens that same file from disk in Chrome with the network off and plays one entry of every kind to its end, a whole day only to the end of its first game.

**On Windows**, it is also one program with nothing to install:

1. Open **Actions**, then **Practice Windows**, then the newest green run on `main`. Download `practice-windows` at the bottom of its page (you have to be signed in to GitHub; it is kept for 90 days).
2. Unpack it and run `DogEatDogPractice.exe`. Windows warns the first time because the program is not signed: click **More info**, then **Run anyway**.
3. When you are done, click **save my tries**. A folder opens with the saved file marked, ready to drag into a message.

**In a browser**, CI uploads it on every PR and push to main as the `practice-build` artifact. Download it into `build/practice/`, run `just serve-practice` and open http://localhost:8060 (from source, `just practice` needs no download):

```sh
gh run download <run-id> -n practice-build -D build/practice
just serve-practice
```

`ESC` goes back to the list; in free time the browser uses the first press to free the mouse, so press it twice there. A day played to its end stops at its summary. Every game played is recorded, even one left early, except a quick game cut off midway; in a browser **save my tries** downloads the record. Adding `?open=pan` to its address opens that entry straight away, and `&version=gentler` picks a version; the ids are in `scripts/practice/practice_table.gd`.

CI starts the Windows program on real Windows with `-- --check-practice`: it opens every version of every entry from its own list, watches its time run for a few seconds, looks for its line in the record and takes a picture. It does not play them. The pictures are the `practice-windows-check` artifact. It does not listen to the sound.

## The Morning Clock

Work starts at **8:00**. The dog wakes at 7:15, and everything from waking up to parking the car runs against that one stated deadline — the corner reads `7:42 · in by 8:00`. It ticks in real time while a morning slot is up and stops the moment the dog reaches the office; after that, time no longer matters.

The commute is about ten seconds of driving for a clean run, and it is still the traffic that makes you late.

The morning is meant to be a mad dash you can just barely make. A clean, fast one gets in early. One dawdle, one skipped chore, or a bad run of traffic does not.

The clock's colour is the warning: **calm → amber → red** as 8:00 closes in, so arriving late always begins from a visibly red clock. But red is a telegraph, not a promise — the traffic on any given morning is rolled fresh when the commute starts, and a bad roll can show you the red with nothing left to do about it. Some mornings you are late just because. Skipping a chore does not buy time back either: it costs a flat time penalty on top of its stat penalty, so ducking out is never a shortcut. However late the dog is, it is cashed out at the end of the commute — the dog slinks in and its reputation takes a capped debit. Get in with two minutes or more to spare and you were in before the boss, a small reputation bump.

**Reputation** is the one job stat. Morning work, lunch and afternoon work each pull it toward how that game went (afternoon and morning work count most, lunch a little), and the latest days count most, so a bad week is forgotten in about three good days.

**The league.** Each role is a league table: the dog against its coworkers, ranked by reputation. The mailroom seats 8 and settles every evening, junior seats 6 over a 2-day season, associate 4 over 3. The coworkers post a day of their own every day, so standing still is falling behind. At a season's end the top seats go up a role (2 from the mailroom, 1 from junior) and keep their reputation against a tougher table; everyone in between gets a longer title. Every title word is a promotion with a raise: it adds a sixth of the gap to the next role's pay (mailroom 60, senior mailroom 65, up to 85 at five words, while junior starts at 90), so a real promotion still pays more. The bottom 2 of a titled rung lose their newest word and its raise; with no word to lose, they go down a role. Plain mailroom is the floor: there the bottom 2 earn nothing, neither a title nor a loss. A dog in the bottom 2 on the morning of a junior or associate season's last day gets a "per my last email" warning. A sick day counts as a league day: the dog posts nothing while the coworkers post theirs. The season's news lands as a "per my last email" stamp right after afternoon work, never in the day summary.

**The day summary.** Each day ends on one screen: the pay that came in and the rent and kibble that went out, the table the season was played on with every seat, the dog's own row lit, and the seats it moved, then how the dog feels. The table is ranks only. Green marks the seats that go up; red marks the ones that drop, or, on a titled rung, lose a title word. A season's last day reads "final table". The last lines are the stink, if the dog skipped its shower, and an amber warning when tomorrow might be a sick day.

## The Evening Clock

The evening runs against a clock too, but it counts toward a bedtime instead of a deadline. It starts at **21:30** on the drive home (or at the door of a mandatory fun night) and ticks through cooking and free time (it waits while you pick dinner); the moment the dog logs off is its bedtime. Before **22:00** is an early night, before **23:30** a mid one, after that a late one. The corner always states the best night still available and when it runs out, and its colour drains toward that line — calm, amber, red — and stays red once the last line has passed. A dog left up all night sees the clock stop at 7:15, when the alarm goes.

Everything done in free time costs its own stretch of that clock, so "one more game" is a real trade. Each activity takes the screen for a second as a title card (the cursor and the clock wait), then the clock jumps and flashes red, and one line says how it went. A good or bad evening alone shows up in how the dog wakes; an evening with friends shows up in its reputation. The book can put the dog to sleep, which ends the night. Dinner is the other trade: cooking costs clock, so bed comes later; takeout costs $12 and no clock, and fills the dog about as much as a middling cook.

Late nights go on a sleep ledger. A bedtime that leaves less than a full night adds to the dog's sleep debt; a long night pays it back, up to a banked surplus. Debt does two things: it lowers how awake the dog can get at all, so food stops refilling it to full, and it makes the evening harder to walk away from (see Freetime below). Enough chronic lateness reaches a sick day, and the sick day sleeps the debt back down — one sick day, never a spiral. The sleep beat prints one line about it each night: *banked*, *square*, *running short* or *running on fumes*. Debt is never a gauge on screen.

## Controls

| Slot | Input |
|---|---|
| Wake | Mash `Space` to fill the get-up bar (it decays) |
| Brush | Move the mouse back and forth to scrub; Skip button available |
| Shower | Circle the mouse around each stink spot until it's clean, then the next one appears; Skip button available — the stink follows you all day |
| Clothes | Drag each item onto the dog. Shoes bounce off until the pants are on; low energy means butterfingers, and a dropped item costs clock. **Mandatory — no skip** |
| Breakfast | Click **or** press `Space` as the marker crosses the plate; a better hit is a bigger energy refill |
| Drive | `A`/`D` (or `←`/`→`) to change lane across five lanes. Traffic comes in walls, usually with one lane open — but some walls block all five, and how fast the whole road is moving is rolled fresh each morning. A car ahead pins your speed until you weave around it. Walls shear apart as they roll, so a solid one always opens eventually; reading the stagger early is the skill. Miles-to-go and your speed read out beside the progress bar. **Nothing ever crashes** — bad driving costs time, not damage |
| Work (morning) | Word burst — single words, each typed before its window closes, and a wrong key loses the word; the score is words typed over words shown |
| Work (afternoon) | Inbox triage — emails land; `A` sorts reply, `D` sorts trash, by the subject icon |
| Lunch (listening) | A coworker talks buzzwords at you; mouse gestures — nod (vertical strokes) / shake (horizontal strokes) on cue |
| Drive home | Same lane controls and top speed as the morning commute, over a shorter road; get home by 21:46 or it is a MISS, paid for in evening minutes and sleep |
| Dinner | A breather: an untimed card. Cook opens the pan, which spends evening clock, so bed comes later; takeout ($12, +8 energy) spends none, and the clock waits while you choose. Takeout is greyed out when you cannot pay |
| Cooking | One pan, four steps, each opening on what to press in plain words ("PRESS SPACE or CLICK in the green, 2 times") ahead of its flavour line: drop the ingredients in (two click-or-`Space` presses, each as the falling line meets the green landing mark), flip (one press, same mark), stir (hold-and-circle with the mouse; a gauge runs round the rim, let go in its green band, when the pan shines) and plate (hold click-or-`Space`, let go when the food reaches the green band). Green lights up exactly while a press or release counts, and a row of marks under the pan shows which steps are done, spoiled, now and next. The timing is tight, and tighter when the dog is tired, though a wrecked dog can fumble one of the two drops without spoiling it. Each spoiled step is a smaller energy refill; a third spoiled step, or the pan's ten-second timer running out, burns the dinner and counts as a MISS. A careful cook beats takeout; a sloppy one does not |
| Freetime | Mouse is captured and pulled toward five activities (games, a book, friends, an episode, a scroll). Hover one long enough and it plays: a title card holds the screen, then the clock jumps. Once you have done something, the pull leans hardest back toward it, more so the more sleep debt you carry. Click **cancel** to stop the next episode and switch the TV off until you have done something else, and **Log off** to end the night. `Esc` gives the mouse back, and a click plays on |
| Office hazard / the boss walks by | Mouse only, over the stopped work game; the line under the prompt says what to do. Printer: click as fast as you can. Standing desk: hold the button, let go at the green line. Reply-all: do not click. Fish: click while it is in the green. Fire drill: click the door under the exit sign. Boss: click before he gets to the desk |
| Mandatory fun night | Mouse only, the same kind of microgame: hold and let go, aim and click, keep the hand still, click on the note, click the right dish, click fast |
| Sleep | No input needed — the line shows whole and moves on by itself; click or `Space` moves on sooner. Bedtime is the evening clock's reading at log-off, with the night's ledger line |
| Coffee cart | A breather: an untimed card. Coffee ($5) sharpens morning work, then crashes; a snack ($3) sharpens afternoon work, no crash; both is $8; water is free, and the money you keep is the score. Whatever you can't pay for is greyed out |
| Retire offer | Choice card, first thing in the morning once savings hit the target — retire ends the run |
| Warning / rank news / late arrival | No input needed — a stamp mid-screen, held for its reading time; click or `Space` moves on sooner (the warning lands before work, a season's news right after afternoon work or a sick day's beat, a late arrival when you park past 8:00) |
| Sick day | Mash `Space` to burrow into the blanket, then its line reads like the sleep line — a sick morning replaces the whole day |

## Docs

Design specs and wave checklists live in the private planning-docs repo (`~/code/docs/games/dog-eat-dog/`).

## Status

| Wave | Scope | Status |
|---|---|---|
| 1 | Vertical slice — one playable day, placeholder art, web export | done |
| 2 | Ranks + economy — salary and living costs, rank ladder with warning-first demotion (since replaced by the #19 league), coffee cart, sick days, retirement ending, energy carryover, lab day presets | done |
| 3a | Morning clock — the whole morning races a stated 8:00 arrival with a calm/amber/red HUD, shower / clothes / breakfast / five-lane commute minigames, traffic that rolls its own luck each morning, shift-timer work typing, lateness debit at the office | done |
| 3b | Evening clock + sleep economy — a banded bedtime clock, per-game clock cost, sleep-debt ledger acting through an energy ceiling, cooked dinner, ledger lines | done |
| A | Minigame contract + losses + HUD — every playable slot can be lost (time limit or score rule, gag, HIT/MISS/SKIP stamp), day strip, savings-to-retire poster, autoplay misses | done |
| B | Reworked games — word burst, inbox triage, 10 s drive, drive-home deadline, a coffee-cart shop (coffee, snack, both or water), dinner as a choice (cook or takeout), prop art slots, a per-game day ramp that speeds play up through the day | built, ride pending |
| C (#19) | Pace and evening — text that shows whole and reads for a set time, "per my last email" office news, free-time title cards and clock jumps, one reputation stat, a league table for each of three roles, buzzword lunch talk, and a one-pan recipe rebuilt for cooking and tuned by the bot | built, ride pending |
| D (#20) | Evening activities — five things to do in free time, each with its own pull, clock cost and outcome, carried into the next morning or the league | built, ride pending |
| E (#27) | Losing face — office hazards, the boss, a mandatory fun night, a named MISS and the career obituary on the ending | built, ride pending |
| F (#11) | Picking up where you left off — a save each morning, and a choice to carry on or start over | built, first use pending |

## Credits

- Emoji glyphs: [Twemoji](https://github.com/twitter/twemoji) © Twitter, Inc and other contributors, licensed [CC-BY 4.0](https://creativecommons.org/licenses/by/4.0/); bundled as the [Twemoji Mozilla](https://github.com/mozilla/twemoji-colr) COLR font build (Apache-2.0).

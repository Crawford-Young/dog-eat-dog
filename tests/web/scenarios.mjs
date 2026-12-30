// What the web check plays: a scenario is the slots that have to end, in order.
// A slot missing from the list, or one too many, fails the run.
//
// `force` is for days too rare to wait for: BalanceConfig overrides that go into
// a second export (web_day.mjs), never into the game. A scenario without it
// plays the build as it ships.
//
// `file` plays the whole game folded into one .html (just export-game-file).
// Steps written as a function follow what the game rolls: each is asked for once
// the one before it has ended.

/** A work day up to the evening, in play order (scripts/core/day_schedule.gd). */
function atWork(day, cart) {
  return [
    { slot: 'wake', day, hand: day === 1 ? 'wake' : 'night' },
    ...['brush', 'shower', 'clothes', 'breakfast', 'drive'].map((slot) => ({ slot, day })),
    { slot: 'coffee', day, choice: cart },
    ...['work_am', 'lunch', 'work_pm'].map((slot) => ({ slot, day })),
  ]
}

const TAKEOUT = 12
/**
 * What day 2 can clear after living costs: mailroom pay with 0, 1 or 2 title
 * words (one season a day), or a new junior's (scripts/core/league.gd, pay).
 * No two are a takeout apart, so one that took no money never passes.
 */
const DAY_2_CLEARS = [15, 20, 25, 45]

/** Dinner is bought before the day's pay lands, so the next cart tells. */
function takeoutWasPaid(coffee, seen) {
  const before = seen('dinner', 2).savings
  const cleared = coffee.savings - before + TAKEOUT
  return DAY_2_CLEARS.includes(cleared) ? '' : `takeout did not cost ${TAKEOUT}: savings went ${before} to ${coffee.savings}, so day 2 cleared ${cleared}, not one of ${DAY_2_CLEARS.join(', ')}`
}

/** The game feeds the dog only once the wallet has paid. */
function takeoutWasEaten(freetime, seen) {
  const before = seen('dinner', 2).start_energy
  return freetime.start_energy > before ? '' : `takeout fed nobody: energy ${before} before it, ${freetime.start_energy} after`
}

function coffeeWasPaid(dinner, seen) {
  const before = seen('coffee', 3).savings
  return dinner.savings < before ? '' : `the coffee took no money: savings ${before} before it, ${dinner.savings} at dinner`
}

function gamesWerePlayed(night, seen) {
  const games = seen.microgames(night.day, 'fun_night')
  if (games.length < 3) return `the fun night played ${games.length} microgames, not 3 or more`
  const won = games.filter((game) => !game.failed).length / games.length
  return Math.abs(won - night.score) < 0.001 ? '' : `the fun night scored ${night.score}, but its microgames say ${won}`
}

const SICK_RECOVERY = 80

const CAREER_DAYS = 5
/** The first day at work from here on is broken off after breakfast. */
const BREAK_FROM_DAY = 3

/**
 * Days in a row, whatever they bring: a fun night, a day in bed, neither. A day
 * in bed counts as one of them. One is left halfway by closing the page, and
 * has to be that same day again in the next.
 */
function* career(seen) {
  let broken = false
  for (let day = 1; ; day += 1) {
    const [wake, ...work] = atWork(day, 'water')
    // A sick day prints no line of its own, so the next wake may be a day later.
    yield day === 1 ? { ...wake, check: soundCame } : { ...wake, or: [{ slot: 'wake', day: day + 1 }] }
    day = seen.last().day
    if (day > CAREER_DAYS) break
    if (day >= BREAK_FROM_DAY && !broken) {
      broken = true
      yield* work.slice(0, 4).map((step) => ({ ...step, day }))
      yield { slot: 'wake', day, reopen: true, hand: 'carry_on', check: isThatMorning }
    }
    yield* work.map((step) => ({ ...step, day }))
    yield { slot: 'drive_home', day, hand: 'evening', or: [{ slot: 'fun_night', day }] }
    if (seen.last().slot === 'drive_home') {
      yield { slot: 'dinner', day, choice: 'cook' }
      yield { slot: 'cooking', day }
      yield { slot: 'freetime', day }
    }
  }
  yield { slot: 'wake', day: 1, reopen: true, hand: 'start_over', check: isNewRun }
}

/** A key counts as the browser's first press, so the first game is no longer silent. */
async function soundCame(_wake, seen) {
  return (await seen.sounds()) > 0 ? '' : 'the first press brought no sound'
}

/** What a wake's line shows of the run. Its dice are test_run_round_trip's. */
function isThatMorning(wake, seen) {
  const before = seen('wake', wake.day)
  if (wake.run === before.run) return `the page never closed: still run ${wake.run}`
  const changed = ['start_energy', 'rank', 'day_progress'].filter((key) => wake[key] !== before[key])
  return changed.map((key) => `day ${wake.day} came back with ${key} ${wake[key]}, not ${before[key]}`).join(', ')
}

function isNewRun(wake, seen) {
  const first = seen('wake', 1)
  if (wake.run === first.run) return `day 1 came again, but still in run ${wake.run}`
  return wake.start_energy === first.start_energy ? '' : `the new run started on ${wake.start_energy} energy, not ${first.start_energy}`
}

export const SCENARIOS = {
  // A first day earns too little for both, so takeout is day 2's and coffee day 3's.
  days: {
    plays: 'day 1 with the pan, takeout on day 2, a coffee on day 3 up to dinner',
    steps: [
      ...atWork(1, 'water'),
      { slot: 'drive_home', day: 1 },
      { slot: 'dinner', day: 1, choice: 'cook' },
      { slot: 'cooking', day: 1 },
      { slot: 'freetime', day: 1 },
      ...atWork(2, 'water'),
      { slot: 'drive_home', day: 2 },
      { slot: 'dinner', day: 2, choice: 'takeout' },
      { slot: 'freetime', day: 2, check: takeoutWasEaten },
      ...atWork(3, 'coffee').map((step) => (step.slot === 'coffee' ? { ...step, check: takeoutWasPaid } : step)),
      { slot: 'drive_home', day: 3 },
      { slot: 'dinner', day: 3, choice: 'cook', check: coffeeWasPaid },
    ],
  },
  fun_night: {
    plays: "a mandatory fun night straight after day 1's work, then day 2's wake",
    force: {
      fun_night_first_day: 1, // the game waits until day 4
      fun_night_chance: 1.0, // and then rolls 15% an evening
    },
    steps: [
      ...atWork(1, 'water'),
      { slot: 'fun_night', day: 1, check: gamesWerePlayed },
      { slot: 'wake', day: 2, hand: 'night' },
    ],
  },
  // A sick day prints no line of its own, so any line from day 1 is a failure.
  sick: {
    plays: "a sick day 1 with no work in it, then day 2's wake",
    force: {
      sick_energy_threshold: 66.0, // a new dog has 65, so it wakes up sick
      sick_reset_min: SICK_RECOVERY, // the best recovery, however the mash goes: day 2 is well
    },
    steps: [{
      slot: 'wake', day: 2, hand: 'sick',
      check: (wake) => (wake.start_energy === SICK_RECOVERY ? '' : `day 2 woke with ${wake.start_energy} energy, not a sick day's ${SICK_RECOVERY}`),
    }],
  },
  career: {
    plays: `${CAREER_DAYS} days in a row, one of them closed halfway and carried on, then starting over`,
    file: true,
    steps: career,
  },
  // Retiring takes months of pay, so here the first day's is enough.
  restart: {
    plays: "day 1, retiring on day 2, the ending's button, then the new run's first two games, twice",
    file: true,
    force: { retirement_target: 1 },
    steps: [
      ...atWork(1, 'water'),
      { slot: 'drive_home', day: 1 },
      { slot: 'dinner', day: 1, choice: 'cook' },
      { slot: 'cooking', day: 1 },
      { slot: 'freetime', day: 1 },
      { slot: 'wake', day: 2, hand: 'night' },
      { slot: 'wake', day: 1, hand: 'retire', check: isNewRun },
      { slot: 'brush', day: 1 },
      // The ending dropped the run, or this would open on a choice and carry on.
      { slot: 'wake', day: 1, reopen: true, check: isNewRun },
      { slot: 'brush', day: 1 },
    ],
  },
}

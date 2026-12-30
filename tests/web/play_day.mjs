// Plays one scenario (scenarios.mjs) on an exported web build in Chrome, with
// real mouse and keyboard input on the canvas. Exits non-zero on a console
// error, a page error, a crash, a slot that never ends or comes out of turn, or
// a step whose own check fails. Losing a game is fine; this checks that the
// days flow. `just web-day` runs them all (web_day.mjs).
//
//   node tests/web/play_day.mjs [build dir or .html] [output dir] [scenario]
//
// A build folder is served. An .html is the whole game in one file: it is opened
// from disk, as a double click does, with the network off, and asking for
// anything outside itself is an error.
//
// It follows the day by the `[probe] {json}` line the build prints as each game
// and choice card ends (scripts/core/probe_log.gd), and never calls into it.
import { appendFileSync, mkdirSync, readdirSync, statSync, unlinkSync } from 'node:fs'
import { join, resolve } from 'node:path'
import { pathToFileURL } from 'node:url'
import { chromium } from 'playwright-core'
import { makeHands } from './hands.mjs'
import { countSounds, watchRequests } from './practice_page.mjs'
import { SCENARIOS } from './scenarios.mjs'
import { serve } from './serve.mjs'

const BUILD = process.argv[2] ?? 'build/web'
const OUT = process.argv[3] ?? 'build/web-day'
const NAME = process.argv[4] ?? 'days'
const ONE_FILE = BUILD.endsWith('.html')
const BOOT_LIMIT_MS = 90_000
/** Longer than any slot can last: the longest is a 25 s shift, plus its lesson. */
const SLOT_LIMIT_MS = 90_000
/** Into a slot: past the last game's stamp, before the shortest one is done. */
const SHOT_AFTER_MS = 1400
/** Watched after the last probe line, for errors as the next slot opens. */
const SETTLE_MS = 2000
const PROBLEMS_SHOWN = 20

const sleep = (ms) => new Promise((resolve) => setTimeout(resolve, ms))
const seconds = (from) => (Date.now() - from) / 1000

if (!SCENARIOS[NAME]) {
  console.log(`FAIL: no scenario called ${NAME}, only ${Object.keys(SCENARIOS).join(', ')}`)
  process.exit(1)
}
if (!statSync(ONE_FILE ? BUILD : join(BUILD, 'index.html'), { throwIfNoEntry: false })) {
  console.log(`FAIL: no web build in ${BUILD}, run just ${ONE_FILE ? 'export-game-file' : 'export-web'} first`)
  process.exit(1)
}
mkdirSync(OUT, { recursive: true })
for (const old of readdirSync(OUT)) {
  if (old === 'console.log' || /^\d\d_\w+\.png$/.test(old)) unlinkSync(join(OUT, old))
}
const started = Date.now()
const address = ONE_FILE
  ? pathToFileURL(resolve(BUILD)).href
  : `http://127.0.0.1:${(await serve(BUILD)).address().port}/`
const browser = await chromium.launch({ channel: 'chrome' })
const context = await browser.newContext({ viewport: { width: 1280, height: 720 }, offline: ONE_FILE })
let page
let hands

const { plays, steps } = SCENARIOS[NAME]
const probes = []
const microgames = []
const errors = []
const rows = []
let warnings = 0
let booted = false
let nowPlaying = 'boot'
let shots = 0

function log(kind, text) {
  appendFileSync(join(OUT, 'console.log'), `${seconds(started).toFixed(1)}s [${kind}] ${text}\n`)
  if (['error', 'assert', 'pageerror', 'dialog'].includes(kind)) errors.push(`during ${nowPlaying}: [${kind}] ${text.split('\n')[0]}`)
  if (kind === 'warning') warnings += 1
}

let crash
const crashed = new Promise((_, reject) => {
  crash = () => reject(new Error(`the page crashed during ${nowPlaying}`))
})

function hear(message) {
  const text = message.text()
  log(message.type(), text)
  if (text.startsWith('Godot Engine v')) booted = true
  if (text.startsWith('[probe] ')) {
    let probe
    try {
      probe = JSON.parse(text.slice('[probe] '.length))
    } catch {
      log('error', `unreadable probe line: ${text}`)
      return
    }
    // A microgame's line lands in the middle of its slot, so it ends nothing.
    if (probe.microgame) {
      microgames.push(probe)
      report(probe, `${probe.slot}: ${probe.microgame}`, '')
    } else {
      probes.push(probe)
    }
  }
}

/** A new page in the same browser, which keeps what the game saved, and closes the last one. */
async function openPage() {
  await page?.close()
  page = await context.newPage()
  await countSounds(page)
  if (ONE_FILE) watchRequests(page, address, (url) => log('error', `asked for ${url}`))
  page.on('console', hear)
  page.on('pageerror', (error) => log('pageerror', `${error.name}: ${error.message}\n${error.stack ?? ''}`))
  page.on('dialog', (dialog) => {
    log('dialog', `${dialog.type()}: ${dialog.message()}`)
    dialog.dismiss().catch(() => {})
  })
  page.on('crash', crash)
  hands = makeHands({ page, wait, picture })
}

/** Runs `work`, giving up on a crash or after `ms`, even if the page itself hangs. */
function within(ms, message, work) {
  let timer
  const late = new Promise((_, reject) => {
    timer = setTimeout(() => reject(new Error(message)), ms)
  })
  return Promise.race([work, late, crashed]).finally(() => clearTimeout(timer))
}

const shot = (name) => {
  shots += 1
  return page.screenshot({ path: join(OUT, `${String(shots).padStart(2, '0')}_${name}.png`), timeout: 10_000 })
}

const SLOT_OVER = Symbol('slot over')
let slotOver = () => false
let pictures = 0

/** Every hand waits through here, so its input stops the moment its slot ends. */
async function wait(ms) {
  await sleep(ms)
  if (slotOver()) throw SLOT_OVER
}

async function picture(name, most) {
  pictures += 1
  if (pictures <= most) await shot(name)
}

function report(probe, slot, wall) {
  const result = probe.choice && !('score' in probe) ? probe.choice
    : probe.failed ? 'MISS' : probe.skipped ? 'SKIP' : 'HIT'
  rows.push([probe.day, slot, result, probe.seconds?.toFixed(1) ?? '', wall])
  console.log(`day ${probe.day}  ${slot.padEnd(10)} ${result.padEnd(7)} ${wall && `${wall} s`}`)
}

/** What a step's check may read of the lines before its own. */
const seen = (slot, day) => probes.find((probe) => probe.slot === slot && probe.day === day)
seen.microgames = (day, slot) => microgames.filter((game) => game.day === day && game.slot === slot)
seen.last = () => probes.at(-1)
seen.sounds = () => page.evaluate(() => window.soundsStarted)

async function letGo() {
  await page.mouse.up()
  await page.keyboard.up('Space')
}

/**
 * Plays one step's hand until the next probe line, which has to be that step's,
 * or one of its `or`: what the game may roll in its place. `reopen` closes the
 * page and opens a new one first.
 */
async function play(step) {
  const { slot, day, choice, hand = slot, check, reopen, or = [] } = step
  if (reopen) await start()
  nowPlaying = `${hand} (day ${day})`
  const from = Date.now()
  const count = probes.length
  pictures = 0
  slotOver = () => probes.length > count
  const playing = (async () => {
    while (!slotOver()) await hands[hand](step)
  })().catch((error) => {
    if (error !== SLOT_OVER) throw error
  })
  const opening = sleep(SHOT_AFTER_MS).then(() => slotOver() || pictures > 0 || shot(slot)).catch(() => {})
  await within(SLOT_LIMIT_MS, `${nowPlaying} never ended: no ${slot} probe line in ${SLOT_LIMIT_MS / 1000} s`, playing)
  await opening
  await within(10_000, `the page froze as ${slot} ended`, letGo())
  const probe = probes[count]
  report(probe, probe.slot, seconds(from).toFixed(1))
  // A wrong turn ends the run, but a failed check does not: the days after it still tell.
  if (choice && probe.slot === slot && probe.choice !== choice) failures.push(`${slot} on day ${day} took ${probe.choice}, not ${choice}`)
  const ends = [{ slot, day }, ...or]
  if (!ends.some((end) => end.slot === probe.slot && end.day === probe.day)) {
    const expected = ends.map((end) => `${end.slot} on day ${end.day}`).join(' or ')
    throw new Error(`expected ${expected} to end, but ${probe.slot} on day ${probe.day} did`)
  }
  const problem = await check?.(probe, seen)
  if (problem) failures.push(problem)
}

async function boot() {
  booted = false
  await openPage()
  await page.goto(address)
  while (!booted) await sleep(50)
}

function start() {
  nowPlaying = 'boot'
  return within(BOOT_LIMIT_MS, `the build never started in ${BOOT_LIMIT_MS / 1000} s`, boot())
}

const failures = []
try {
  await start()
  let played = 0
  for (const step of typeof steps === 'function' ? steps(seen) : steps) {
    await play(step)
    played += 1
  }
  await within(SETTLE_MS * 2, 'the page froze after the last slot', sleep(SETTLE_MS).then(() => page.evaluate(() => 0)))
  if (probes.length !== played) {
    throw new Error(`${probes.length} slots reported an end, not ${played}: ${probes.map((probe) => probe.slot).join(' ')}`)
  }
} catch (error) {
  failures.push(error.message)
}
await shot('end').catch(() => {})

// The same error every frame would bury the day table, so each shows once.
const problems = [...new Set([...failures, ...errors])]
const shown = problems.slice(0, PROBLEMS_SHOWN)
if (problems.length > shown.length) shown.push(`and ${problems.length - shown.length} more, all in console.log`)
const verdict = problems.length === 0
  ? `PASS: ${plays}, in ${seconds(started).toFixed(0)} s (${warnings} console warnings)`
  : `FAIL after ${seconds(started).toFixed(0)} s: ${problems.length} different problem(s)`
console.log(verdict)
for (const problem of shown) {
  console.log(process.env.GITHUB_ACTIONS ? `::error::${NAME}: ${problem}` : `  ${problem}`)
}
if (process.env.GITHUB_STEP_SUMMARY) {
  appendFileSync(process.env.GITHUB_STEP_SUMMARY, [
    `### Web day, ${NAME}: ${verdict}`, '',
    ...shown.map((problem) => `- \`${problem}\``), '',
    '| Day | Slot | Result | Game seconds | Wall seconds |', '|---|---|---|---|---|',
    ...rows.map((row) => `| ${row.join(' | ')} |`), '',
  ].join('\n'))
}
await Promise.race([browser.close(), sleep(10_000)])
process.exit(problems.length === 0 ? 0 : 1)

// Plays one scenario (scenarios.mjs) on an exported web build in Chrome, with
// real mouse and keyboard input on the canvas. Exits non-zero on a console
// error, a page error, a crash, a slot that never ends or comes out of turn, or
// a step whose own check fails. Losing a game is fine; this checks that the
// days flow. `just web-day` runs them all (web_day.mjs).
//
//   node tests/web/play_day.mjs [build dir] [output dir] [scenario]
//
// It follows the day by the `[probe] {json}` line the build prints as each game
// and choice card ends (scripts/core/probe_log.gd), and never calls into it.
import { appendFileSync, createReadStream, mkdirSync, readdirSync, statSync, unlinkSync } from 'node:fs'
import { createServer } from 'node:http'
import { extname, join, normalize } from 'node:path'
import { chromium } from 'playwright-core'
import { makeHands } from './hands.mjs'
import { SCENARIOS } from './scenarios.mjs'

const BUILD = process.argv[2] ?? 'build/web'
const OUT = process.argv[3] ?? 'build/web-day'
const NAME = process.argv[4] ?? 'days'
const BOOT_LIMIT_MS = 90_000
/** Longer than any slot can last: the longest is a 25 s shift, plus its lesson. */
const SLOT_LIMIT_MS = 90_000
/** Into a slot: past the last game's stamp, before the shortest one is done. */
const SHOT_AFTER_MS = 1400
/** Watched after the last probe line, for errors as the next slot opens. */
const SETTLE_MS = 2000
const PROBLEMS_SHOWN = 20
const MIME = { '.html': 'text/html', '.js': 'text/javascript', '.wasm': 'application/wasm', '.png': 'image/png' }

const sleep = (ms) => new Promise((resolve) => setTimeout(resolve, ms))
const seconds = (from) => (Date.now() - from) / 1000

function serve(dir) {
  const server = createServer((request, response) => {
    const { pathname } = new URL(request.url, 'http://localhost')
    const file = join(dir, normalize(pathname === '/' ? '/index.html' : decodeURIComponent(pathname)))
    if (!statSync(file, { throwIfNoEntry: false })?.isFile()) {
      response.writeHead(404).end()
      return
    }
    response.writeHead(200, { 'content-type': MIME[extname(file)] ?? 'application/octet-stream' })
    createReadStream(file).pipe(response)
  })
  return new Promise((resolve) => server.listen(0, '127.0.0.1', () => resolve(server)))
}

if (!SCENARIOS[NAME]) {
  console.log(`FAIL: no scenario called ${NAME}, only ${Object.keys(SCENARIOS).join(', ')}`)
  process.exit(1)
}
if (!statSync(join(BUILD, 'index.html'), { throwIfNoEntry: false })) {
  console.log(`FAIL: no web build in ${BUILD}, run just export-web first`)
  process.exit(1)
}
mkdirSync(OUT, { recursive: true })
for (const old of readdirSync(OUT)) {
  if (old === 'console.log' || /^\d\d_\w+\.png$/.test(old)) unlinkSync(join(OUT, old))
}
const started = Date.now()
const server = await serve(BUILD)
const browser = await chromium.launch({ channel: 'chrome' })
const page = await browser.newPage({ viewport: { width: 1280, height: 720 } })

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

page.on('console', (message) => {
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
})
page.on('pageerror', (error) => log('pageerror', `${error.name}: ${error.message}\n${error.stack ?? ''}`))
page.on('dialog', (dialog) => {
  log('dialog', `${dialog.type()}: ${dialog.message()}`)
  dialog.dismiss().catch(() => {})
})
const crashed = new Promise((_, reject) => {
  page.on('crash', () => reject(new Error(`the page crashed during ${nowPlaying}`)))
})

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

const HANDS = makeHands({ page, wait, picture })

function report(probe, slot, wall) {
  const result = probe.choice && !('score' in probe) ? probe.choice
    : probe.failed ? 'MISS' : probe.skipped ? 'SKIP' : 'HIT'
  rows.push([probe.day, slot, result, probe.seconds?.toFixed(1) ?? '', wall])
  console.log(`day ${probe.day}  ${slot.padEnd(10)} ${result.padEnd(7)} ${wall && `${wall} s`}`)
}

/** What a step's check may read of the lines before its own. */
const seen = (slot, day) => probes.find((probe) => probe.slot === slot && probe.day === day)
seen.microgames = (day, slot) => microgames.filter((game) => game.day === day && game.slot === slot)

async function letGo() {
  await page.mouse.up()
  await page.keyboard.up('Space')
}

/** Plays one step's hand until the next probe line, which has to be that step's. */
async function play(step) {
  const { slot, day, choice, hand = slot, check } = step
  nowPlaying = `${hand} (day ${day})`
  const from = Date.now()
  const count = probes.length
  pictures = 0
  slotOver = () => probes.length > count
  const playing = (async () => {
    while (!slotOver()) await HANDS[hand](step)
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
  if (probe.slot !== slot || probe.day !== day) {
    throw new Error(`expected ${slot} on day ${day} to end, but ${probe.slot} on day ${probe.day} did`)
  }
  const problem = check?.(probe, seen)
  if (problem) failures.push(problem)
}

async function boot() {
  await page.goto(`http://127.0.0.1:${server.address().port}/`)
  while (!booted) await sleep(50)
}

const failures = []
try {
  await within(BOOT_LIMIT_MS, `the build never started in ${BOOT_LIMIT_MS / 1000} s`, boot())
  for (const step of steps) await play(step)
  await within(SETTLE_MS * 2, 'the page froze after the last slot', sleep(SETTLE_MS).then(() => page.evaluate(() => 0)))
  if (probes.length !== steps.length) {
    throw new Error(`${probes.length} slots reported an end, not ${steps.length}: ${probes.map((probe) => probe.slot).join(' ')}`)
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

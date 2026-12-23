// Plays one whole day of the exported web build in Chrome, with real mouse and
// keyboard input on the canvas: day 1 from wake to sleep, then day 2's wake.
// Exits non-zero on a console error, a page error, a crash, or a slot that
// never ends. Losing a game is fine; this checks that the day flows.
//
//   node tests/web/play_day.mjs [build dir] [output dir]
//
// It follows the day by the `[probe] {json}` line the build prints as each game
// and choice card ends (scripts/core/probe_log.gd), and never calls into it.
import { appendFileSync, createReadStream, mkdirSync, readdirSync, statSync, unlinkSync } from 'node:fs'
import { createServer } from 'node:http'
import { extname, join, normalize } from 'node:path'
import { chromium } from 'playwright-core'

const BUILD = process.argv[2] ?? 'build/web'
const OUT = process.argv[3] ?? 'build/web-day'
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

const probes = []
const errors = []
const rows = []
let warnings = 0
let booted = false
let nowPlaying = 'boot'
let shots = 0
let nights = 0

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
    if (!probe.microgame) probes.push(probe)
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

// --- the hands: one pass of input each, repeated until the slot's probe lands

const SLOT_OVER = Symbol('slot over')
let slotOver = () => false

/** Every hand waits through here, so its input stops the moment its slot ends. */
async function wait(ms) {
  await sleep(ms)
  if (slotOver()) throw SLOT_OVER
}

async function move(x, y, steps = 1) {
  await page.mouse.move(x, y, { steps })
  await wait(15)
}

async function press(key, after = 25) {
  await page.keyboard.press(key, { delay: 8 })
  await wait(after)
}

async function click(x, y, after = 0) {
  await page.mouse.click(x, y, { delay: 30 })
  await wait(after)
}

async function circle(x, y, turns) {
  const points = 14
  for (let i = 0; i <= turns * points; i++) {
    const angle = (i / points) * 2 * Math.PI
    await move(x + 60 * Math.cos(angle), y + 60 * Math.sin(angle))
  }
}

async function weave() {
  for (const key of ['d', 'd', 'a', 'a', 'ArrowLeft', 'ArrowLeft', 'ArrowRight', 'ArrowRight']) {
    await press(key, 350)
  }
}

const HANDS = {
  wake: () => press('Space'),
  async brush() {
    await move(780, 360, 3)
    await move(500, 360, 3)
  },
  async shower() {
    for (const [x, y] of [[704, 216], [576, 504], [768, 396]]) await circle(x, y, 2.3)
  },
  async clothes() {
    for (const y of [145, 245, 345, 445]) {
      await move(100, y)
      await page.mouse.down()
      await move(640, 360, 4)
      await page.mouse.up()
      await wait(50)
    }
  },
  async breakfast() {
    await press('Space', 300)
    await click(640, 600, 300)
  },
  drive: weave,
  async coffee() {
    await wait(1600)
    await click(756, 338)
  },
  async work_am() {
    for (const word of ['staff', 'sales', 'email', 'agent', 'draft', 'audit']) {
      for (const letter of word) await press(letter)
    }
  },
  async lunch() {
    for (const y of [420, 300]) await move(640, y, 4)
    await wait(100)
  },
  async work_pm() {
    await press('a', 280)
    await press('d', 280)
  },
  drive_home: weave,
  async dinner() {
    await wait(1600)
    await click(590, 342)
  },
  // Tap, stir, hold: whichever step the pan is on takes one of them.
  async cooking() {
    await press('Space', 300)
    await press('Space', 300)
    await move(700, 547)
    await page.mouse.down()
    await circle(640, 547, 2.25)
    await page.mouse.up()
    await wait(150)
    await page.keyboard.down('Space')
    await wait(1230)
    await page.keyboard.up('Space')
  },
  // The click closes a lesson. The game's own cursor then goes by relative
  // motion: into the bottom-left corner, out onto log off, and click.
  async freetime() {
    await click(640, 360, 400)
    await move(1275, 5)
    await move(5, 715)
    await move(165, 605)
    await click(165, 605, 300)
  },
  // Past the sleep line and the summary's next day button, into the next wake.
  async night() {
    nights += 1
    if (nights <= 6) await shot('night')
    await click(640, 640, 300)
    for (let i = 0; i < 10; i++) await press('Space')
  },
}

async function letGo() {
  await page.mouse.up()
  await page.keyboard.up('Space')
}

/** Plays `hand` until the next probe line, which has to be `slot`'s. */
async function play(slot, hand = slot) {
  nowPlaying = hand
  const from = Date.now()
  const count = probes.length
  slotOver = () => probes.length > count
  const playing = (async () => {
    while (!slotOver()) await HANDS[hand]()
  })().catch((error) => {
    if (error !== SLOT_OVER) throw error
  })
  const picture = sleep(SHOT_AFTER_MS).then(() => slotOver() || hand === 'night' || shot(slot)).catch(() => {})
  await within(SLOT_LIMIT_MS, `${hand} never ended: no ${slot} probe line in ${SLOT_LIMIT_MS / 1000} s`, playing)
  await picture
  await within(10_000, `the page froze as ${slot} ended`, letGo())
  const probe = probes[count]
  const result = probe.choice && !('score' in probe) ? probe.choice
    : probe.failed ? 'MISS' : probe.skipped ? 'SKIP' : 'HIT'
  rows.push([probe.day, probe.slot, result, probe.seconds?.toFixed(1) ?? '', seconds(from).toFixed(1)])
  console.log(`day ${probe.day}  ${probe.slot.padEnd(10)} ${result.padEnd(6)} ${seconds(from).toFixed(1)} s`)
  if (probe.slot !== slot) throw new Error(`expected ${slot} to end, but ${probe.slot} did`)
  return probe
}

/** Day 1 in play order (scripts/core/day_schedule.gd), cooking dinner. */
const DAY = ['wake', 'brush', 'shower', 'clothes', 'breakfast', 'drive', 'coffee', 'work_am',
  'lunch', 'work_pm', 'drive_home', 'dinner', 'cooking', 'freetime']

async function boot() {
  await page.goto(`http://127.0.0.1:${server.address().port}/`)
  while (!booted) await sleep(50)
}

let failure = ''
try {
  await within(BOOT_LIMIT_MS, `the build never started in ${BOOT_LIMIT_MS / 1000} s`, boot())
  for (const slot of DAY) {
    const probe = await play(slot)
    if (probe.day !== 1) throw new Error(`${slot} ended on day ${probe.day}, not day 1`)
  }
  const morning = await play('wake', 'night')
  if (morning.day < 2) throw new Error(`the night led to day ${morning.day}, not day 2`)
  await within(SETTLE_MS * 2, 'the page froze on day 2', sleep(SETTLE_MS).then(() => page.evaluate(() => 0)))
  if (probes.length !== DAY.length + 1) {
    throw new Error(`${probes.length} slots reported an end, not ${DAY.length + 1}: ${probes.map((probe) => probe.slot).join(' ')}`)
  }
} catch (error) {
  failure = error.message
}
await shot('end').catch(() => {})

// The same error every frame would bury the day table, so each shows once.
const problems = [...new Set([...(failure ? [failure] : []), ...errors])]
const shown = problems.slice(0, PROBLEMS_SHOWN)
if (problems.length > shown.length) shown.push(`and ${problems.length - shown.length} more, all in console.log`)
const verdict = problems.length === 0
  ? `PASS: day 1 wake to sleep, then day 2's wake, in ${seconds(started).toFixed(0)} s (${warnings} console warnings)`
  : `FAIL after ${seconds(started).toFixed(0)} s: ${problems.length} different problem(s)`
console.log(verdict)
for (const problem of shown) {
  console.log(process.env.GITHUB_ACTIONS ? `::error::${problem}` : `  ${problem}`)
}
if (process.env.GITHUB_STEP_SUMMARY) {
  appendFileSync(process.env.GITHUB_STEP_SUMMARY, [
    `### Web day: ${verdict}`, '',
    ...shown.map((problem) => `- \`${problem}\``), '',
    '| Day | Slot | Result | Game seconds | Wall seconds |', '|---|---|---|---|---|',
    ...rows.map((row) => `| ${row.join(' | ')} |`), '',
  ].join('\n'))
}
await Promise.race([browser.close(), sleep(10_000)])
process.exit(problems.length === 0 ? 0 : 1)

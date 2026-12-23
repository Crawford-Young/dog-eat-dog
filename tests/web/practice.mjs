// Opens every entry and version of the practice build in Chrome by its page
// address, then plays one try to its end, starts it again, leaves it with ESC
// and saves the record. Exits non-zero on a console error, a page error, a
// crash, an entry that never opens, or a record that lacks a try.
//
//   node tests/web/practice.mjs [entry ...]
//
// The entries come from the build itself, which prints its table on the list
// ([practice] entries ...), so a new one is opened here with no change.
import { appendFileSync, mkdirSync, readFileSync, rmSync, statSync } from 'node:fs'
import { join } from 'node:path'
import { chromium } from 'playwright-core'
import { serve } from './serve.mjs'

const BUILD = 'build/practice'
const OUT = 'build/web-practice'
const WANTED = process.argv.slice(2)
const BOOT_LIMIT_MS = 90_000
/** How long an opened entry is watched for errors. */
const WATCH_MS = 3000
/** Past a typing shift (25 s) and its stamp. */
const TRY_LIMIT_MS = 60_000
/** Played to its end: left alone, a shift runs out and is a MISS. */
const PLAYED = 'typing_mailroom'
/** Where practice.tscn puts these on the 1280x720 canvas. */
const AGAIN = [640, 420]
const SAVE = [164, 683]

/** An address opens free time with no click behind it, so the browser refuses the
 *  mouse once and the next click gets it (evening_minigame.gd). A list click never
 *  meets this. */
const REFUSED = 'A user gesture is required to request Pointer Lock.'

const sleep = (ms) => new Promise((resolve) => setTimeout(resolve, ms))

if (!statSync(join(BUILD, 'index.html'), { throwIfNoEntry: false })) {
  console.log(`FAIL: no practice build in ${BUILD}, run just export-practice first`)
  process.exit(1)
}
rmSync(OUT, { recursive: true, force: true })
mkdirSync(OUT, { recursive: true })

const started = Date.now()
const server = await serve(BUILD)
const browser = await chromium.launch({ channel: 'chrome' })
const page = await browser.newPage({ viewport: { width: 1280, height: 720 } })
const problems = new Set()
let lines = []
let doing = 'the list'

page.on('console', (message) => {
  const text = message.text()
  lines.push(text)
  appendFileSync(join(OUT, 'console.log'), `${doing} [${message.type()}] ${text}\n`)
  if (['error', 'assert'].includes(message.type())) problems.add(`${doing}: ${text.split('\n')[0]}`)
})
page.on('pageerror', (error) => {
  if (!error.message.includes(REFUSED)) problems.add(`${doing}: ${error.name}: ${error.message}`)
})
page.on('crash', () => problems.add(`${doing}: the page crashed`))

/** The first console line since the page last loaded that `wanted` accepts. */
async function line(what, wanted, ms) {
  for (const from = Date.now(); Date.now() - from < ms; await sleep(50)) {
    const found = lines.find(wanted)
    if (found) return found
  }
  throw new Error(`${doing}: ${what} never came in ${ms / 1000} s`)
}

async function load(query) {
  lines = []
  await page.goto(`http://127.0.0.1:${server.address().port}/${query}`)
}

const opens = (entry, version) => (text) => text === `[practice] open ${entry} ${version}`

async function openEach(entries) {
  for (const { id, versions } of entries) {
    for (const version of versions) {
      doing = `${id} ${version}`
      await load(`?open=${id}&version=${version}`)
      await line('its opening line', opens(id, version), BOOT_LIMIT_MS)
      await sleep(WATCH_MS)
      await page.screenshot({ path: join(OUT, `${id}_${version}.png`), timeout: 10_000 })
      console.log(`opened ${doing}`)
    }
  }
}

async function playAndSave() {
  doing = `a whole try of ${PLAYED}`
  await load(`?open=${PLAYED}`)
  await line('the end of the try', (text) => text.startsWith('[probe] ') && text.includes(`"entry":"${PLAYED}"`), TRY_LIMIT_MS + BOOT_LIMIT_MS)
  await sleep(WATCH_MS)
  await page.screenshot({ path: join(OUT, 'result.png') })
  lines = []
  await page.mouse.click(...AGAIN)
  await line('a second go after "again"', opens(PLAYED, 'today'), 5000)
  await sleep(1000)
  lines = []
  await page.keyboard.press('Escape')
  await line('the note that ESC left it', (text) => text.includes('"left":true'), 5000)
  const download = page.waitForEvent('download', { timeout: 10_000 })
  await sleep(300)
  await page.mouse.click(...SAVE)
  const file = join(OUT, 'tries.jsonl')
  await (await download).saveAs(file)
  const tries = readFileSync(file, 'utf8').trim().split('\n').map((text) => JSON.parse(text))
  if (!tries.some((it) => it.entry === PLAYED && it.version === 'today' && it.detail?.words?.length)) {
    throw new Error('the saved record has no typing try with its words')
  }
  if (!tries.some((it) => it.left)) throw new Error('the saved record lacks the try ESC left')
  await page.screenshot({ path: join(OUT, 'list_after.png') })
  console.log(`saved a record of ${tries.length} tries`)
}

try {
  await load('')
  const table = await line('the table', (text) => text.startsWith('[practice] entries '), BOOT_LIMIT_MS)
  await sleep(1000)
  await page.screenshot({ path: join(OUT, 'list.png') })
  const entries = JSON.parse(table.slice('[practice] entries '.length))
  const unknown = WANTED.filter((id) => !entries.some((entry) => entry.id === id))
  if (unknown.length) throw new Error(`no entry called ${unknown.join(', ')}`)
  await openEach(entries.filter(({ id }) => !WANTED.length || WANTED.includes(id)))
  await playAndSave()
} catch (error) {
  problems.add(error.message)
}
await browser.close()
server.close()

const seconds = ((Date.now() - started) / 1000).toFixed(0)
const verdict = problems.size ? `FAIL after ${seconds} s: ${problems.size} problem(s)` : `PASS: every entry opened, in ${seconds} s`
console.log(verdict)
for (const problem of problems) console.log(process.env.GITHUB_ACTIONS ? `::error::practice: ${problem}` : `  ${problem}`)
if (process.env.GITHUB_STEP_SUMMARY) {
  appendFileSync(process.env.GITHUB_STEP_SUMMARY, `\nPractice build: ${verdict}\n${[...problems].map((it) => `- ${it}\n`).join('')}`)
}
process.exit(problems.size ? 1 : 0)

// Opens every entry and version of the practice build in Chrome by its page
// address, then plays one try to its end, starts it again, leaves it with ESC
// and saves the record. Then it clicks two entries on the list: a full day has
// to ring its alarm, and ESC in free time has to hand the mouse back. Exits
// non-zero on a console error, a page error, a crash, an entry that never opens,
// or a record that lacks a try.
//
//   node tests/web/practice.mjs [entry ...]
//
// The entries come from the build itself, which prints its table on the list
// ([practice] entries ...), so a new one is opened here with no change.
import { readFileSync, statSync } from 'node:fs'
import { join } from 'node:path'
import { AGAIN, BOOT_LIMIT_MS, FREE_TIME, FULL_DAY, openPage, opens, SAVE, sleep } from './practice_page.mjs'
import { serve } from './serve.mjs'

const BUILD = 'build/practice'
const OUT = 'build/web-practice'
const WANTED = process.argv.slice(2)
/** How long an opened entry is watched for errors. */
const WATCH_MS = 3000
/** Past a typing shift (25 s) and its stamp. */
const TRY_LIMIT_MS = 60_000
/** Played to its end: left alone, a shift runs out and is a MISS. */
const PLAYED = 'typing_mailroom'

if (!statSync(join(BUILD, 'index.html'), { throwIfNoEntry: false })) {
  console.log(`FAIL: no practice build in ${BUILD}, run just export-practice first`)
  process.exit(1)
}
const server = await serve(BUILD)
const build = await openPage(OUT)
const { page, line, until } = build
const load = (query) => build.load(`http://127.0.0.1:${server.address().port}/${query}`)

async function openEach(entries) {
  for (const { id, versions } of entries) {
    for (const version of versions) {
      build.doing = `${id} ${version}`
      await load(`?open=${id}&version=${version}`)
      await line('its opening line', opens(id, version), BOOT_LIMIT_MS)
      await sleep(WATCH_MS)
      await build.shot(`${id}_${version}`)
      console.log(`opened ${build.doing}`)
    }
  }
}

async function playAndSave() {
  build.doing = `a whole try of ${PLAYED}`
  await load(`?open=${PLAYED}`)
  await line('the end of the try', (text) => text.startsWith('[probe] ') && text.includes(`"entry":"${PLAYED}"`), TRY_LIMIT_MS + BOOT_LIMIT_MS)
  await sleep(WATCH_MS)
  await build.shot('result')
  build.lines = []
  await page.mouse.click(...AGAIN)
  await line('a second go after "again"', opens(PLAYED, 'today'), 5000)
  await sleep(1000)
  build.lines = []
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
  await build.shot('list_after')
  console.log(`saved a record of ${tries.length} tries`)
}

async function clickTheList() {
  build.doing = 'a full day clicked on the list'
  await load('')
  await build.entries()
  await sleep(1000)
  await page.mouse.click(...FULL_DAY)
  await line('its opening line', opens('full_day', 'today'), 5000)
  // Nothing else is pressed: the click on the list is all the browser needs.
  await until('the alarm', 'window.soundsStarted > 0', 5000)
  await page.keyboard.press('Escape')
  await sleep(500)
  build.doing = 'free time clicked on the list'
  await page.mouse.click(...FREE_TIME)
  await line('its opening line', opens('free_time', 'today'), 5000)
  await until('taking the mouse', 'document.pointerLockElement !== null', 5000)
  await sleep(500)
  await page.keyboard.press('Escape')
  await until('giving the mouse back', 'document.pointerLockElement === null', 5000)
  await build.shot('list_after_free_time')
  console.log('a click on the list brings sound, and ESC gives the mouse back')
}

try {
  await load('')
  const entries = await build.entries()
  await sleep(1000)
  await build.shot('list')
  const unknown = WANTED.filter((id) => !entries.some((entry) => entry.id === id))
  if (unknown.length) throw new Error(`no entry called ${unknown.join(', ')}`)
  await openEach(entries.filter(({ id }) => !WANTED.length || WANTED.includes(id)))
  await playAndSave()
  await clickTheList()
} catch (error) {
  build.problems.add(error.message)
}
server.close()
await build.finish('Practice build', 'every entry opened')

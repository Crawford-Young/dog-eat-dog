// Opens the one-file practice build (tools/practice/one_file.mjs) from disk in
// Chrome, the way a double click does, with the network off. Plays the first
// entry of every kind to its end (a whole day only to the end of its first game),
// then clicks the list for a sound and saves the record. Exits non-zero on an
// error, a crash, a game that never ends, a first click that starts no sound, a
// record that lacks a try, or anything asked for outside the file.
//
//   node tests/web/practice_file.mjs [file]
import { readFileSync, statSync } from 'node:fs'
import { join, resolve } from 'node:path'
import { pathToFileURL } from 'node:url'
import { makeHands } from './hands.mjs'
import { BOOT_LIMIT_MS, FULL_DAY, openPage, opens, SAVE, sleep, watchRequests } from './practice_page.mjs'

const FILE = process.argv[2] ?? 'build/practice-file/dog-eat-dog-practice.html'
const OUT = 'build/web-practice-file'
/** Longer than any game lasts: a fun night's three, with their cards. */
const PLAY_LIMIT_MS = 90_000
/** What the browser may take to store a try after the game has printed it: up to 3 s seen. */
const KEEP_LIMIT_MS = 20_000
const PROBE = '[probe] '
/** An entry with no slot of its own opens a day, which starts with the alarm. */
const DAY_STARTS_WITH = 'wake'

if (!statSync(FILE, { throwIfNoEntry: false })) {
  console.log(`FAIL: no ${FILE}, run just export-practice-file first`)
  process.exit(1)
}
const address = pathToFileURL(resolve(FILE)).href
const build = await openPage(OUT, { offline: true })
const { page, line } = build

watchRequests(page, address, (url) => build.problems.add(`${build.doing}: asked for ${url}`))

const OVER = Symbol('over')

/** Plays with the slot's own hand until the try's line lands, and returns that line. */
async function play({ id, slot, versions }) {
  build.doing = `playing ${id}`
  await build.load(`${address}?open=${id}`)
  await line('its opening line', opens(id, versions[0]), BOOT_LIMIT_MS)
  const from = Date.now()
  let ended
  const wait = async (ms) => {
    await sleep(ms)
    ended = build.lines.filter((text) => text.startsWith(PROBE)).map((text) => text.slice(PROBE.length)).find((text) => {
      const it = JSON.parse(text)
      return it.entry === id && !it.microgame
    })
    if (ended) throw OVER
    if (Date.now() - from > PLAY_LIMIT_MS) throw new Error(`${build.doing}: it never ended in ${PLAY_LIMIT_MS / 1000} s`)
  }
  const hands = makeHands({ page, wait, picture: async () => {} })
  await sleep(1500)
  await build.shot(id)
  try {
    for (;;) await hands[slot || DAY_STARTS_WITH]({})
  } catch (error) {
    if (error !== OVER) throw error
  }
  await page.mouse.up()
  await page.keyboard.up('Space')
  const { left, failed } = JSON.parse(ended)
  if (left) throw new Error(`${build.doing}: it was left, not ended`)
  console.log(`played ${id}: ${failed ? 'MISS' : 'HIT'} after ${((Date.now() - from) / 1000).toFixed(0)} s`)
  // The browser stores the record a while after the line is printed, and the next
  // entry loads the page anew: going on before that would lose the try.
  await build.until('the browser storing the try', `(${stored})(${JSON.stringify(ended)})`, KEEP_LIMIT_MS)
  return ended
}

/** Runs in the page: whether Godot's stored record of the tries has `line`. */
function stored(line) {
  return new Promise((done, failed) => {
    const open = indexedDB.open('/userfs')
    open.onerror = () => failed(open.error)
    open.onsuccess = () => {
      try {
        const file = open.result.transaction('FILE_DATA').objectStore('FILE_DATA').get('/userfs/godot/app_userdata/Dog Eat Dog/practice.jsonl')
        file.onerror = () => failed(file.error)
        file.onsuccess = () => done(new TextDecoder().decode(file.result?.contents).split('\n').includes(line))
      } catch (error) {
        // Thrown in here, it would reach nobody and leave the check waiting for good.
        failed(error)
      } finally {
        open.result.close()
      }
    }
  })
}

async function clickAndSave(played) {
  build.doing = 'a full day clicked on the list'
  await build.load(address)
  await build.entries()
  await sleep(1000)
  await build.shot('list')
  await page.mouse.click(...FULL_DAY)
  await line('its opening line', opens('full_day', 'today'), 5000)
  await build.until('the alarm', 'window.soundsStarted > 0', 5000)
  await page.keyboard.press('Escape')
  await sleep(500)
  build.doing = 'saving the tries'
  const download = page.waitForEvent('download', { timeout: 10_000 })
  await page.mouse.click(...SAVE)
  const file = join(OUT, 'tries.jsonl')
  await (await download).saveAs(file)
  const tries = readFileSync(file, 'utf8').trim().split('\n')
  // The page has loaded anew for every entry, so this also shows the browser kept them.
  const missing = played.filter((ended) => !tries.includes(ended))
  if (missing.length) throw new Error(`the saved record lacks ${missing.map((ended) => JSON.parse(ended).entry).join(', ')}`)
  console.log(`a click on the list brings sound, and the record saved with all ${played.length} tries in it`)
}

try {
  await build.load(address)
  const kinds = new Map()
  for (const entry of await build.entries()) {
    const kind = entry.slot || entry.id
    if (!kinds.has(kind)) kinds.set(kind, entry)
  }
  const played = []
  for (const entry of kinds.values()) played.push(await play(entry))
  await clickAndSave(played)
} catch (error) {
  build.problems.add(error.message)
}
await build.finish('One-file practice build', 'one entry of every kind played from disk')

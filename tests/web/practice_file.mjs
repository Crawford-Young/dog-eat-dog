// Opens the one-file practice build (tools/practice/one_file.mjs) from disk in
// Chrome, the way a double click does, with the network off. Plays the first
// entry of every kind to its end (a whole day only to the end of its first game),
// then clicks the list for a sound and saves the record. Last, two pages leave
// many tries at once beside a record from an older build, and one page leaves a
// try in a browser that refuses to store anything for it, then in one with
// little storage left. Exits non-zero on an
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
const PROBE = '[probe] '
const TRIES_EACH = 25
/** An entry with no slot of its own opens a day, which starts with the alarm. */
const DAY_STARTS_WITH = 'wake'
/** Characters left in the browser's storage: enough for a try, not for a save beside it. */
const SMALL_ROOM = 20_000

if (!statSync(FILE, { throwIfNoEntry: false })) {
  console.log(`FAIL: no ${FILE}, run just export-practice-file first`)
  process.exit(1)
}
const address = pathToFileURL(resolve(FILE)).href
const build = await openPage(OUT, { offline: true })
const { page, line } = build

watchRequests(page, address, (url) => build.problems.add(`${build.doing}: asked for ${url}`))

const OVER = Symbol('over')
/** The record lines a page has printed since it loaded. */
const printed = (on) => on.lines.filter((text) => text.startsWith(PROBE)).map((text) => text.slice(PROBE.length))

/** Plays with the slot's own hand until the try's line lands, and returns that line. */
async function play({ id, slot, versions }) {
  build.doing = `playing ${id}`
  await build.load(`${address}?open=${id}`)
  await line('its opening line', opens(id, versions[0]), BOOT_LIMIT_MS)
  const from = Date.now()
  let ended
  const wait = async (ms) => {
    await sleep(ms)
    ended = printed(build).find((text) => {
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
  return ended
}

/** Clicks "save" on the list of `on` and returns the lines of the file it hands out. */
async function saveTries(on, name) {
  const download = on.page.waitForEvent('download', { timeout: 10_000 })
  await on.page.mouse.click(...SAVE)
  const file = join(OUT, name)
  await (await download).saveAs(file)
  return readFileSync(file, 'utf8').trim().split('\n')
}

/** Runs in the page: adds a line the way the builds before this one did, to a file in Godot's folder. */
function keepOldLine(line) {
  return new Promise((done, failed) => {
    const open = indexedDB.open('/userfs')
    open.onerror = () => failed(open.error)
    open.onsuccess = () => {
      const work = open.result.transaction('FILE_DATA', 'readwrite')
      work.oncomplete = () => { open.result.close(); done() }
      work.onabort = () => failed(work.error)
      const files = work.objectStore('FILE_DATA')
      const timestamp = new Date()
      let folder = '/userfs'
      for (const name of ['godot', 'app_userdata', 'Dog Eat Dog']) files.put({ timestamp, mode: 0o40777 }, folder += `/${name}`)
      const path = `${folder}/practice.jsonl`
      const had = files.get(path)
      had.onsuccess = () => {
        const text = new TextDecoder().decode(had.result?.contents)
        files.put({ timestamp, mode: 0o100666, contents: new TextEncoder().encode(`${text}${line}\n`) }, path)
      }
    }
  })
}

/** Opens the list on `on` and leaves `count` tries there with ESC, at a random pace. Returns their lines. */
async function leaveTries(on, count) {
  await on.load(address)
  await on.entries()
  await sleep(1000)
  for (let had = 0; had < count; had++) {
    await on.page.mouse.click(...FULL_DAY)
    await sleep(100 + Math.random() * 400)
    await on.page.keyboard.press('Escape')
    for (let i = 0; i < 100 && printed(on).length === had; i++) await sleep(50)
    if (printed(on).length !== had + 1) throw new Error(`${build.doing}: ESC left ${printed(on).length - had} tries behind, not one`)
    await sleep(Math.random() * 400)
  }
  return printed(on)
}

async function twoPagesAtOnce(before) {
  build.doing = 'two pages at once'
  const old = JSON.stringify({ run: 'an older build', slot: 'wake' })
  await page.evaluate(`(${keepOldLine})(${JSON.stringify(old)})`)
  const pages = [build, await build.beside()]
  watchRequests(pages[1].page, address, (url) => build.problems.add(`${build.doing}: asked for ${url}`))
  const left = await Promise.all(pages.map((on) => leaveTries(on, TRIES_EACH)))
  const fresh = await build.beside()
  await fresh.load(address)
  await fresh.entries()
  await sleep(1000)
  const tries = await saveTries(fresh, 'two_pages.jsonl')
  const wanted = [...before, old, ...left.flat()]
  const missing = wanted.filter((it) => !tries.includes(it))
  if (missing.length) throw new Error(`${build.doing}: ${missing.length} of ${wanted.length} tries are not in the saved record`)
  if (tries.length !== wanted.length) throw new Error(`${build.doing}: the record has ${tries.length} lines for ${wanted.length} tries`)
  console.log(`two pages at once: all ${wanted.length} tries are in the record, the older build's too`)
}

async function refusedStorage() {
  build.doing = 'a browser that refuses storage'
  const refused = await build.beside()
  await refused.page.addInitScript(() => Object.defineProperty(window, 'localStorage', { get() { throw new Error('refused') } }))
  const [mine] = await leaveTries(refused, 1)
  const tries = await saveTries(refused, 'refused.jsonl')
  if (!tries.includes(mine)) throw new Error(`${build.doing}: the saved record lacks its try`)
  console.log('a browser that refuses storage still saves its own tries')
}

/** The save lives in the same storage, so a line may not take the last of it (ProbeLog.ROOM_LEFT). */
async function nearlyFullStorage() {
  build.doing = 'a browser with little storage left'
  await page.evaluate((room) => {
    let size = 4 << 20
    let filler = ''
    for (; size >= 64; size = size >> 1) {
      try { localStorage.setItem('filler', filler + 'x'.repeat(size)); filler += 'x'.repeat(size) } catch {}
    }
    localStorage.setItem('filler', filler.slice(room))
  }, SMALL_ROOM)
  const lines = () => page.evaluate(() => Object.keys(localStorage).filter((it) => it !== 'filler').length)
  const before = await lines()
  const [mine] = await leaveTries(build, 1)
  if (await lines() !== before) throw new Error(`${build.doing}: the try took room the save needs`)
  const tries = await saveTries(build, 'nearly_full.jsonl')
  if (!tries.includes(mine)) throw new Error(`${build.doing}: the saved record lacks its try`)
  console.log('a browser with little storage left keeps it for the save, and the try too')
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
  const tries = await saveTries(build, 'tries.jsonl')
  // The page has loaded anew for every entry, so this also shows the browser kept them.
  const missing = played.filter((ended) => !tries.includes(ended))
  if (missing.length) throw new Error(`the saved record lacks ${missing.map((ended) => JSON.parse(ended).entry).join(', ')}`)
  console.log(`a click on the list brings sound, and the record saved with all ${played.length} tries in it`)
  return tries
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
  await twoPagesAtOnce(await clickAndSave(played))
  await refusedStorage()
  await nearlyFullStorage()
} catch (error) {
  build.problems.add(error.message)
}
await build.finish('One-file practice build', 'one entry of every kind played from disk')

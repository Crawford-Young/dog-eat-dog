// What the two checks of the practice build share (practice.mjs, practice_file.mjs):
// a Chrome page on it that collects every error, and waits that read its console.
// play_day.mjs borrows the sound count and the watch on what leaves a file.
import { appendFileSync, mkdirSync, rmSync } from 'node:fs'
import { join } from 'node:path'
import { chromium } from 'playwright-core'

export const BOOT_LIMIT_MS = 90_000
/** Where practice.tscn puts these on the 1280x720 canvas. */
export const AGAIN = [640, 420]
export const SAVE = [164, 683]
export const FREE_TIME = [1140, 463]
export const FULL_DAY = [1140, 619]

/** An address opens free time with no click behind it, so the browser refuses the
 *  mouse once and the next click gets it (evening_minigame.gd). A list click never
 *  meets this. */
const REFUSED = 'A user gesture is required to request Pointer Lock.'

export const sleep = (ms) => new Promise((resolve) => setTimeout(resolve, ms))
export const opens = (entry, version) => (text) => text === `[practice] open ${entry} ${version}`

/** Counts the sounds the page starts: Godot plays each cue as an audio buffer of its own. */
export const countSounds = (page) => page.addInitScript(() => {
  window.soundsStarted = 0
  const start = AudioBufferSourceNode.prototype.start
  AudioBufferSourceNode.prototype.start = function (...when) {
    window.soundsStarted++
    return start.apply(this, when)
  }
})

/**
 * Calls `tell` with every address the page on `file` asks for outside itself,
 * sockets too. Chrome reports no request made inside a worklet; the checks run
 * with the network off, so one would fail there instead.
 */
export const watchRequests = (page, file, tell) => {
  page.on('request', (request) => {
    const url = request.url()
    if (!/^(blob|data):/.test(url) && url.split(/[?#]/)[0] !== file) tell(url)
  })
  page.on('websocket', (socket) => tell(socket.url()))
}

/** A new Chrome page whose console and pictures go to `out`. `beside` opens one more
 *  page of the same browser, with a console and waits of its own. */
export async function openPage(out, options = {}) {
  rmSync(out, { recursive: true, force: true })
  mkdirSync(out, { recursive: true })
  const started = Date.now()
  const browser = await chromium.launch({ channel: 'chrome' })
  const context = await browser.newContext({ viewport: { width: 1280, height: 720 }, ...options })
  const problems = new Set()
  /** What every problem is blamed on. */
  const build = { problems, doing: 'the list' }
  await openInto(build)
  build.beside = () => openInto({ get doing() { return build.doing } })

  build.shot = (name) => build.page.screenshot({ path: join(out, `${name}.png`), timeout: 10_000 })
  /** Prints the verdict and ends the process with it. */
  build.finish = async (name, passed) => {
    await browser.close()
    const seconds = ((Date.now() - started) / 1000).toFixed(0)
    const verdict = problems.size ? `FAIL after ${seconds} s: ${problems.size} problem(s)` : `PASS: ${passed}, in ${seconds} s`
    console.log(verdict)
    for (const problem of problems) console.log(process.env.GITHUB_ACTIONS ? `::error::${name}: ${problem}` : `  ${problem}`)
    if (process.env.GITHUB_STEP_SUMMARY) {
      appendFileSync(process.env.GITHUB_STEP_SUMMARY, `\n${name}: ${verdict}\n${[...problems].map((it) => `- ${it}\n`).join('')}`)
    }
    process.exit(problems.size ? 1 : 0)
  }
  return build

  async function openInto(build) {
    const page = await context.newPage()
    await countSounds(page)
    build.page = page
    /** The console since `load`. */
    build.lines = []

    page.on('console', (message) => {
      const text = message.text()
      build.lines.push(text)
      appendFileSync(join(out, 'console.log'), `${build.doing} [${message.type()}] ${text}\n`)
      if (['error', 'assert'].includes(message.type())) problems.add(`${build.doing}: ${text.split('\n')[0]}`)
    })
    page.on('pageerror', (error) => {
      if (!error.message.includes(REFUSED)) problems.add(`${build.doing}: ${error.name}: ${error.message}`)
    })
    page.on('crash', () => problems.add(`${build.doing}: the page crashed`))

    build.load = async (address) => {
      build.lines = []
      await page.goto(address)
    }
    /** The first console line since the page last loaded that `wanted` accepts. */
    build.line = async (what, wanted, ms) => {
      for (const from = Date.now(); Date.now() - from < ms; await sleep(50)) {
        const found = build.lines.find(wanted)
        if (found) return found
      }
      throw new Error(`${build.doing}: ${what} never came in ${ms / 1000} s`)
    }
    /** Waits until `script` is true in the page. */
    build.until = async (what, script, ms) => {
      for (const from = Date.now(); Date.now() - from < ms; await sleep(50)) {
        if (await page.evaluate(script)) return
      }
      throw new Error(`${build.doing}: ${what} never happened in ${ms / 1000} s`)
    }
    /** The entries, off the table the build prints on its list. */
    build.entries = async () => {
      const start = '[practice] entries '
      return JSON.parse((await build.line('the table', (text) => text.startsWith(start), BOOT_LIMIT_MS)).slice(start.length))
    }
    return build
  }
}

// just export-practice-file and export-game-file: fold an exported web build, the
// practice list's or the whole game's, into one .html that plays by double click
// (issue #11): no server, no unzip, no network.
//
//   node tools/practice/one_file.mjs <export folder> <licences file> <output.html>
//
// A page opened from disk may not fetch the files next to it, so they travel
// inside the page, gzipped and in base64, and the engine is handed them from
// memory when it asks for them by name. Any other name still goes to the browser.
import { readFileSync, writeFileSync } from 'node:fs'
import { join } from 'node:path'
import { gzipSync } from 'node:zlib'

/** What the engine asks for while it runs, by the kind of file it has to look like. */
const PACKED = {
  'index.wasm': 'application/wasm',
  'index.pck': 'application/octet-stream',
  'index.audio.worklet.js': 'text/javascript',
  'index.audio.position.worklet.js': 'text/javascript',
}
const PICTURES = ['index.icon.png', 'index.apple-touch-icon.png', 'index.png']
const ENGINE = '<script src="index.js"></script>'
const START = /engine\.startGame\(\{/
const CREDIT = `Emoji: Twemoji, copyright Twitter, Inc and other contributors, CC-BY 4.0
(https://creativecommons.org/licenses/by/4.0/), in the Twemoji Mozilla font
(https://github.com/mozilla/twemoji-colr, Apache License 2.0).
`

const [from, licences, to] = process.argv.slice(2)
if (!to) {
  console.error('usage: node tools/practice/one_file.mjs <export folder> <licences file> <output.html>')
  process.exit(2)
}

const read = (name) => readFileSync(join(from, name))
/** Text a script tag may hold: nothing in it can close the tag or open a comment. */
const inTag = (text) => text.replace(/<(?=\/script|script|!--)/gi, '\\x3C')

/** Replaces `what`, which has to be in the page exactly once: a new engine whose
 *  page reads differently stops here, not in the player's browser. */
function swap(page, what, by) {
  const parts = page.split(what)
  if (parts.length !== 2) throw new Error(`index.html has ${parts.length - 1} of ${what}, not 1`)
  return parts.join(by)
}

/** Runs in the page, ahead of the engine. */
function handOver(names) {
  const inside = {}
  const real = (name) => inside[name] ?? name
  const { fetch } = window
  window.fetch = (name, ...rest) => fetch(real(name), ...rest)
  const { addModule } = AudioWorklet.prototype
  AudioWorklet.prototype.addModule = function (name, ...rest) {
    return addModule.call(this, real(name), ...rest)
  }
  // The engine asks for it, and a page from disk has none: it would log an error.
  delete Navigator.prototype.serviceWorker
  window.unpackTheGame = () => Promise.all(Object.entries(names).map(async ([name, type]) => {
    const packed = document.getElementById(name)
    const bytes = Uint8Array.from(atob(packed.textContent), (letter) => letter.charCodeAt(0))
    packed.remove()
    const stream = new Blob([bytes]).stream().pipeThrough(new DecompressionStream('gzip'))
    const file = await new Response(stream).arrayBuffer()
    // Chrome lets a page from disk fetch a blob but not load a worklet from one.
    inside[name] = type === 'text/javascript'
      ? `data:${type},${encodeURIComponent(new TextDecoder().decode(file))}`
      : URL.createObjectURL(new Blob([file], { type }))
  }))
}

let page = read('index.html').toString()
for (const name of PICTURES) {
  page = swap(page, `"${name}"`, `"data:image/png;base64,${read(name).toString('base64')}"`)
}
const packed = Object.keys(PACKED).map((name) =>
  `<script type="text/plain" id="${name}">${gzipSync(read(name), { level: 9 }).toString('base64')}</script>`)
page = swap(page, ENGINE, [
  `<script type="text/plain" id="licences">\n${inTag(CREDIT + '\n' + readFileSync(licences, 'utf8'))}</script>`,
  ...packed,
  `<script>(${handOver})(${JSON.stringify(PACKED)})</script>`,
  `<script>${inTag(read('index.js').toString())}</script>`,
].join('\n'))
page = swap(page, START, 'unpackTheGame().then(() => engine.startGame({')
page = swap(page, /\}\)\.then\(\(\) => \{\s*setStatusMode\('hidden'\)/, "})).then(() => {\n\t\t\tsetStatusMode('hidden')")

const left = page.replace(/<script type="text\/plain"[^]*?<\/script>/g, '').match(/(?:src|href)="(?!data:)[^"]*"/)
if (left) throw new Error(`the page still loads ${left[0]}`)
writeFileSync(to, page)
console.log(`${to}: ${(Buffer.byteLength(page) / 1e6).toFixed(1)} MB`)

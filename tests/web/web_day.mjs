// Plays every scenario in scenarios.mjs, or the ones named, each in a browser of
// its own, so one that fails still leaves the others' results. Exits non-zero if
// any failed. Run it through `just web-day`, which says where Godot is.
//
//   node tests/web/web_day.mjs [scenario ...]
//
// A scenario with a `force` gets its own export, made from a temporary copy of
// the project with those overrides in balance_default.tres. The project itself
// and build/web, the build that ships, are only read. A scenario with a `file`
// plays the game folded into one .html, a forced export folded the same way.
import { spawnSync } from 'node:child_process'
import { appendFileSync, cpSync, mkdirSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from 'node:fs'
import { tmpdir } from 'node:os'
import { join, relative, resolve, sep } from 'node:path'
import { fileURLToPath } from 'node:url'
import { SCENARIOS } from './scenarios.mjs'

const PROJECT = fileURLToPath(new URL('../..', import.meta.url))
const GODOT = process.env.GODOT ?? 'godot'
const GAME_FILE = join(PROJECT, 'build/game-file/dog-eat-dog.html')
const NOT_COPIED = ['.git', 'build', 'node_modules']
const EXPORT_LIMIT_MS = 180_000

function override(copy, force) {
  const config = readFileSync(join(copy, 'scripts/core/balance_config.gd'), 'utf8')
  const file = join(copy, 'resources/balance_default.tres')
  let text = readFileSync(file, 'utf8').trimEnd()
  for (const [key, value] of Object.entries(force)) {
    // Godot drops an override it has no variable for without a word.
    if (!config.includes(`@export var ${key}:`)) throw new Error(`BalanceConfig has no ${key} to override`)
    text += `\n${key} = ${value}`
  }
  writeFileSync(file, `${text}\n`)
}

/** Exports the project with `force` applied into `build`. */
function exportForced(force, build) {
  const copy = mkdtempSync(join(tmpdir(), 'dog-web-day-'))
  try {
    cpSync(PROJECT, copy, {
      recursive: true,
      filter: (path) => !NOT_COPIED.includes(relative(PROJECT, path).split(sep)[0]),
    })
    override(copy, force)
    rmSync(build, { recursive: true, force: true })
    mkdirSync(build, { recursive: true })
    // Without it a later import takes the export's icons for project art.
    writeFileSync(join(PROJECT, 'build/.gdignore'), '')
    const { status, error, stdout, stderr } = spawnSync(
      GODOT,
      ['--headless', '--path', copy, '--export-release', 'Web', join(build, 'index.html')],
      { encoding: 'utf8', timeout: EXPORT_LIMIT_MS },
    )
    const output = `${stdout ?? ''}${stderr ?? ''}`
    if (error || status !== 0 || output.includes('ERROR:')) {
      throw new Error(`the forced export failed (${error?.message ?? `exit code ${status}`})\n${output.slice(-2000)}`)
    }
  } finally {
    rmSync(copy, { recursive: true, force: true })
  }
}

/** Folds the export in `build` into one .html, as just export-game-file does. */
function fold(build) {
  const file = `${build}.html`
  const { status } = spawnSync(
    process.execPath,
    [join(PROJECT, 'tools/practice/one_file.mjs'), build, join(PROJECT, 'build/game-file/GODOT LICENCE.txt'), file],
    { stdio: 'inherit' },
  )
  if (status !== 0) throw new Error('the forced export would not fold into one file')
  return file
}

function run(name) {
  const { force, file } = SCENARIOS[name]
  let build = file ? GAME_FILE : join(PROJECT, 'build/web')
  if (force) {
    console.log(`forcing ${name}: ${Object.entries(force).map((pair) => pair.join(' = ')).join(', ')}`)
    build = join(PROJECT, 'build/web-forced', name)
    exportForced(force, build)
    if (file) build = fold(build)
  }
  const script = join(PROJECT, 'tests/web/play_day.mjs')
  const { status } = spawnSync(process.execPath, [script, build, resolve(PROJECT, 'build/web-day', name), name], { stdio: 'inherit' })
  return status === 0
}

const names = process.argv.length > 2 ? process.argv.slice(2) : Object.keys(SCENARIOS)
const unknown = names.filter((name) => !SCENARIOS[name])
if (unknown.length) {
  console.log(`FAIL: no scenario called ${unknown.join(', ')}, only ${Object.keys(SCENARIOS).join(', ')}`)
  process.exit(1)
}
const results = names.map((name) => {
  console.log(`\n=== ${name}: ${SCENARIOS[name].plays}`)
  const from = Date.now()
  let passed = false
  try {
    passed = run(name)
  } catch (error) {
    console.log(`${process.env.GITHUB_ACTIONS ? '::error::' : ''}FAIL ${name}: ${error.message}`)
  }
  return { name, passed, seconds: ((Date.now() - from) / 1000).toFixed(0) }
})
console.log('')
for (const { name, passed, seconds } of results) {
  console.log(`${passed ? 'PASS' : 'FAIL'}  ${name.padEnd(10)} ${seconds} s`)
}
if (process.env.GITHUB_STEP_SUMMARY) {
  appendFileSync(process.env.GITHUB_STEP_SUMMARY, [
    '| Scenario | Result | Seconds |', '|---|---|---|',
    ...results.map(({ name, passed, seconds }) => `| ${name} | ${passed ? 'PASS' : 'FAIL'} | ${seconds} |`), '',
  ].join('\n'))
}
process.exit(results.every(({ passed }) => passed) ? 0 : 1)

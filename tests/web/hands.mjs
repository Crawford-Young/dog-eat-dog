// The hands of the web check: one pass of real mouse and keyboard input for
// each slot, at 1280x720. play_day.mjs repeats a pass until the slot's probe
// line lands, so a hand only has to end its game, not win it.

/** The choice cards' buttons, by the choice each one reports. */
const BUTTONS = { coffee: [516, 338], water: [756, 338], cook: [590, 342], takeout: [706, 342], retire: [582, 338] }

/**
 * Every hand, by the name a scenario's step gives it. `wait(ms)` throws once the
 * slot is over, so a hand stops there. `picture(name, most)` takes a screenshot
 * unless the slot already has `most` of them.
 */
export function makeHands({ page, wait, picture }) {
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

  async function choose({ choice }) {
    await wait(1600)
    await click(...BUTTONS[choice])
  }

  // Past the sleep line and the summary's next day button, into the next wake.
  async function sleepIn() {
    await click(640, 640, 300)
    for (let i = 0; i < 10; i++) await press('Space')
  }

  return {
    wake: () => press('Space'),
    // The save's card (scripts/ui/run_keeper.gd), then the alarm behind it.
    async carry_on() {
      await wait(1000)
      await picture('left_off', 1)
      await click(640, 348, 300)
      for (let i = 0; i < 40; i++) await press('Space')
    },
    async start_over() {
      await wait(1000)
      await click(640, 424, 500)
      await picture('are_you_sure', 1)
      await click(640, 348, 300)
      for (let i = 0; i < 40; i++) await press('Space')
    },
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
    coffee: choose,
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
    dinner: choose,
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
    // The microgames take the mouse only. Mash, sweep and hold: whichever is up
    // answers to one of them, or runs out of time.
    async fun_night({ hand = 'fun_night' }) {
      await picture(hand, 12)
      for (let i = 0; i < 8; i++) await click(640, 420, 40)
      await move(300, 420, 6)
      await move(980, 420, 6)
      await page.mouse.down()
      await wait(900)
      await page.mouse.up()
    },
    // Whichever evening it is: the keys drive home, the mouse plays a fun night.
    async evening(step) {
      await weave()
      await this.fun_night(step)
    },
    // Retire, then the ending's button, then the new run's alarm.
    async retire() {
      await wait(1600)
      await picture('retire', 4)
      await click(...BUTTONS.retire, 1600)
      await picture('retire', 4)
      await click(1107, 655, 600)
      for (let i = 0; i < 10; i++) await press('Space')
    },
    async night() {
      await picture('night', 6)
      await sleepIn()
    },
    // The burrow's mash, its line and the same summary, so the night's own keys.
    async sick() {
      await picture('sick', 12)
      await sleepIn()
    },
  }
}

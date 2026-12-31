import test from 'node:test'
import assert from 'node:assert/strict'
import { bindMovement } from '../../src/client/input/movement.ts'
import { createCommands } from '../../src/client/ui/commands.ts'
import { createView } from '../../src/client/view.ts'
import { Game, SUPPLIES } from '../../src/game/index.ts'

// Run the pointer handlers and game orders together. Only drawing and the DOM are stubs.
test('a mouse selects with left click and moves with right click, while touch can still tap to move', (t) => {
  const element = () => ({
    style: {}, classList: { toggle() {} }, setAttribute() {}, append() {}, replaceChildren() {},
    setPointerCapture() {}, querySelector: element,
    getBoundingClientRect: () => ({ left: 0, top: 0 }),
    getContext: () => ({ translate() {}, scale() {}, drawImage() {} }),
  })
  const field = element()
  globalThis.document = { createElement: element, getElementById: (key) => key === 'field' ? field : element() }
  globalThis.window = new EventTarget()
  const controller = new AbortController()
  t.after(() => {
    controller.abort()
    delete globalThis.document
    delete globalThis.window
  })
  const game = new Game()
  const view = createView()
  const camera = {
    pan() {}, world: (x, y) => ({ x, y }), hitTest: () => -1,
    tankHit: (g, p) => g.tank.x === p.x && g.tank.y === p.y,
  }
  const commands = createCommands({ game, view, host: { emit() {} } }, camera, {}, assert.fail)
  bindMovement(field, element(), camera, {
    tap: commands.fieldTap, alternate: commands.alternate, paused: () => false,
  }, controller.signal)
  const tap = (point, pointerType = 'mouse') => {
    const e = { clientX: point.x, clientY: point.y, button: 0, pointerId: 1, pointerType }
    field.onpointerdown(e)
    field.onpointerup(e)
  }

  const ground = { x: 1760, y: 1550 }
  tap(game.tank)
  assert.equal(view.tankSelected, true)
  tap(ground)
  assert.equal(view.tankSelected, false)
  assert.equal(game.destination, null)
  tap(SUPPLIES[0])
  assert.equal(game.destination, null)

  tap(game.tank)
  field.oncontextmenu({ clientX: ground.x, clientY: ground.y, preventDefault() {} })
  assert.deepEqual(game.destination, ground)
  tap(SUPPLIES[0])
  assert.equal(view.tankSelected, false)
  assert.deepEqual(game.destination, ground)

  tap(game.tank, 'touch')
  tap(SUPPLIES[0], 'touch')
  assert.deepEqual(game.destination, SUPPLIES[0])
})

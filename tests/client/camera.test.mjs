import test from 'node:test'
import assert from 'node:assert/strict'
import { Camera } from '../../src/client/render/index.ts'
import { FRONTS, START } from '../../src/game/index.ts'

// Stub only the static minimap backing canvas. Test the real camera integrator.
function camera(w = 1440, h = 900, observers = new Set()) {
  const canvas = { getContext: () => new Proxy({}, { get: () => () => undefined }) }
  globalThis.document = { createElement: () => canvas }
  globalThis.window = { devicePixelRatio: 1 }
  globalThis.ResizeObserver = class {
    observe() {
      observers.add(this)
    }
    disconnect() {
      observers.delete(this)
    }
  }
  const root = { clientWidth: w, clientHeight: h, classList: { toggle() {} }, style: { setProperty() {} } }
  return new Camera(root, {}, {})
}
const still = { x: 0, y: 0 }
const close = (a, b) => assert.ok(Math.hypot(a.x - b.x, a.y - b.y) < 0.1)

test('disposing a camera disconnects only its own resize observer', () => {
  const observers = new Set()
  const first = camera(1280, 720, observers)
  const second = camera(960, 540, observers)
  assert.equal(observers.size, 2)
  first.dispose()
  first.dispose()
  assert.equal(observers.size, 1)
  second.dispose()
  assert.equal(observers.size, 0)
})

test('panning and drag inertia travel the same distance at 30, 60 and 144 Hz', () => {
  const run = (hz) => {
    const c = camera()
    for (let i = 0; i < hz / 2; i++) c.update(1 / hz, { x: 1, y: 1 })
    for (let i = 0; i < hz / 2; i++) c.update(1 / hz, still)
    c.endPan(500, 180)
    for (let i = 0; i < hz; i++) c.update(1 / hz, still)
    return c.screen(START[0])
  }
  assert.ok(run(60).x < 600)
  close(run(30), run(60))
  close(run(144), run(60))
})

test('wheel and pinch zoom keep terrain under the pointer through the whole gesture', () => {
  const c = camera()
  const point = { x: 362, y: 479 }
  const anchor = c.world(point.x, point.y)
  c.scale(1.5, anchor)
  for (let i = 0; i < 45; i++) {
    c.update(1 / 60, still)
    close(c.screen(anchor), point)
  }
  c.pinch(1.35, anchor)
  close(c.screen(anchor), point)
})

test('threat shortcuts reveal every approach above the controls on landscape and portrait screens', () => {
  for (const [w, h] of [
    [1440, 900],
    [390, 844],
    [844, 390],
    [768, 1024],
  ]) {
    const c = camera(w, h)
    const { top, bottom } = c.bounds()
    for (const front of FRONTS) {
      c.scale(0.01)
      for (let i = 0; i < 60; i++) c.update(1 / 60, still)
      c.reveal(front)
      for (let i = 0; i < 60; i++) c.update(1 / 60, still)
      const { x, y } = c.screen(front)
      assert.ok(x > 0 && x < w && y > top && y < bottom)
    }
  }
})

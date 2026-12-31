import test from 'node:test'
import assert from 'node:assert/strict'
import { bundle } from '../../scripts/bundle.mjs'
import { createKernel } from '../../src/kernel/index.ts'
import { createSession } from '../../src/client/session.ts'

test('the minimal browser build contains no plugin code, styles, or plugin dependency', async () => {
  const { page, inputs } = await bundle(true)
  assert.ok(inputs.includes('src/game/game.ts'))
  assert.ok(inputs.includes('src/client/index.ts'))
  assert.ok(!inputs.some((path) => path.startsWith('src/plugins/')))
  assert.match(page, /<script>.+<\/script>/s)
  assert.match(page, /<style>.+<\/style>/s)
  assert.doesNotMatch(page, /<!-- (game|styles) -->/)
})

test('a session can scout, build and fight without extensions or browser APIs', () => {
  const kernel = createKernel([])
  const { game } = createSession(kernel)
  assert.equal(game.order({ x: 1395, y: 1435 }), null)
  game.update(5)
  assert.equal(game.credits, 950)
  assert.equal(game.build({ x: 1750, y: 1170 }, 'missile'), null)
  game.start()
  game.update(100)
  assert.equal(game.wave, 2)
  assert.equal(game.phase, 'prep')
  kernel.dispose()
})

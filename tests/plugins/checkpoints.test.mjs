import test, { beforeEach } from 'node:test'
import assert from 'node:assert/strict'
import { Game, SUPPLIES, SUPPLY_VALUE } from '../../src/game/index.ts'
import { createKernel } from '../../src/kernel/index.ts'
import { checkpoints } from '../../src/plugins/checkpoints/index.ts'

const saved = new Map()
let engine
beforeEach((t) => {
  const original = Object.getOwnPropertyDescriptor(globalThis, 'localStorage')
  engine = createKernel([checkpoints])
  t.after(() => {
    engine.dispose()
    if (original) Object.defineProperty(globalThis, 'localStorage', original)
    else delete globalThis.localStorage
  })
  saved.clear()
  Object.defineProperty(globalThis, 'localStorage', {
    configurable: true,
    value: {
      getItem: (id) => saved.get(id) ?? null,
      setItem: (id, data) => saved.set(id, data),
      removeItem: (id) => saved.delete(id),
    },
  })
})

function checkpoint(game) {
  engine.emit('checkpoint', game)
}

function restore() {
  const request = { game: null }
  engine.emit('restore', request)
  return request.game
}

test('a scouting order resumes after reload and each cache pays out once', () => {
  const game = new Game()
  const start = game.credits
  assert.equal(game.order(SUPPLIES[0]), null)
  game.update(0.2)
  checkpoint(game)
  const loaded = restore()
  assert.deepEqual(loaded.tank, game.tank)
  assert.equal(loaded.tank.moving, true)
  loaded.update(5)
  assert.equal(loaded.tank.moving, false)
  assert.equal(loaded.credits, start + SUPPLY_VALUE)
  checkpoint(loaded)
  const collected = restore()
  assert.deepEqual(collected.events, [])
  assert.deepEqual(collected.claimed, [0])
  assert.equal(collected.order(SUPPLIES[0]), null)
  collected.update(1)
  assert.equal(collected.credits, start + SUPPLY_VALUE)
})

test('reloading combat keeps the last preparation and leaves the former mission intact', () => {
  const legacy = 'ironvale.river-pass.v1'
  saved.set(legacy, 'previous mission')
  assert.equal(restore(), null)
  const game = new Game()
  assert.equal(game.build({ x: 2400, y: 1240 }, 'refinery'), null)
  checkpoint(game)
  const before = game.credits
  game.start()
  game.update(2)
  checkpoint(game)
  const replay = restore()
  assert.equal(replay.phase, 'prep')
  assert.equal(replay.credits, before)
  assert.deepEqual(replay.buildings, game.buildings)
  assert.deepEqual(replay.events, [])
  replay.start()
  replay.update(100)
  assert.equal(replay.wave, 2)
  replay.phase = 'lost'
  checkpoint(replay)
  assert.deepEqual([...saved], [[legacy, 'previous mission']])
})

test('a truncated or unavailable checkpoint leaves the caller free to start a new game', () => {
  checkpoint(new Game())
  const [id] = saved.keys()
  assert.equal(id, 'ironvale.twin-lakes.v1')
  saved.set(id, '{')
  assert.equal(restore(), null)
  Object.defineProperty(globalThis, 'localStorage', {
    configurable: true,
    get() {
      throw Error('Unavailable')
    },
  })
  assert.doesNotThrow(() => checkpoint(new Game()))
  assert.equal(restore(), null)
})

test('a win clears the checkpoint and disabling the plugin leaves storage untouched', () => {
  const game = new Game()
  checkpoint(game)
  assert.ok(restore() instanceof Game)
  game.phase = 'won'
  checkpoint(game)
  assert.equal(saved.size, 0)

  const offline = createKernel([])
  try {
    offline.emit('checkpoint', new Game())
    assert.equal(saved.size, 0)
    checkpoint(new Game())
    const request = { game: null }
    offline.emit('restore', request)
    assert.equal(request.game, null)
  } finally {
    offline.dispose()
  }
})

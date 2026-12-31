import test, { beforeEach } from 'node:test'
import assert from 'node:assert/strict'
import { Game } from '../src/simulation.ts'
import { checkpoint, restore } from '../src/storage.ts'
import { SUPPLIES, SUPPLY_VALUE } from '../src/terrain.ts'

const saved = new Map()
beforeEach(() => {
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
  const game = restore()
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

test('a truncated or unavailable checkpoint always leaves a playable game', () => {
  checkpoint(new Game())
  const [id] = saved.keys()
  saved.set(id, '{')
  assert.deepEqual(restore(), new Game())
  Object.defineProperty(globalThis, 'localStorage', {
    configurable: true,
    get() {
      throw Error('Unavailable')
    },
  })
  assert.doesNotThrow(() => checkpoint(new Game()))
  assert.deepEqual(restore(), new Game())
})

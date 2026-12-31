import test from 'node:test'
import assert from 'node:assert/strict'
import { Game, COST, stats, upgradeCost, refund } from '../src/simulation.ts'
import { ASPECT, MAX_HP, STRIKE_RADIUS, WAVES } from '../src/types.ts'

test('preparation never farms credits or starts the next wave by itself', () => {
  const g = new Game()
  assert.equal(g.enemies.length, 3)
  assert.ok(g.total > g.enemies.length)
  assert.equal(g.remaining, g.total)
  const before = JSON.stringify(g)
  g.update(3600)
  assert.equal(JSON.stringify(g), before)
  const opening = g.credits
  const count = g.total
  g.start()
  g.start()
  g.update(3600)
  assert.equal(g.phase, 'prep')
  assert.equal(g.wave, 2)
  assert.equal(g.hp, MAX_HP)
  assert.equal(g.kills, count)
  const bounties = g.events.filter(e => e.type === 'destroy').reduce((sum, e) => sum + e.amount, 0)
  assert.equal(g.credits, opening + bounties + g.income)
  assert.equal(g.events.filter(e => e.type === 'wave').length, 1)
  assert.equal(g.events.filter(e => e.type === 'clear').length, 1)
})

test('the grid denies overloading, unsafe sales and upgrades without partial charges', () => {
  const g = new Game()
  assert.equal(g.build(5, 'tesla'), null)
  assert.equal(g.build(6, 'missile'), null)
  assert.equal(g.used, g.capacity)
  const before = JSON.stringify(g)
  assert.match(g.sell(3), /power/i)
  assert.match(g.build(7, 'cannon'), /power/i)
  assert.match(g.upgrade(1), /power/i)
  assert.ok(g.build(1, 'cannon'))
  assert.ok(g.sell(0))
  assert.ok(g.sell(7))
  assert.ok(g.build(-1, 'refinery'))
  assert.equal(JSON.stringify(g), before)
  assert.equal(g.upgrade(3), null)
  assert.ok(g.capacity > g.used)
  assert.match(g.build(7, 'cannon'), /credits/i)
  assert.equal(g.sell(5), null)
  assert.equal(g.build(7, 'cannon'), null)
})

test('HQ expansion opens more sites and income scales with production', () => {
  const g = new Game()
  const startingIncome = g.income
  assert.match(g.canBuild(11, 'refinery'), /upgrade/i)
  assert.match(g.canBuild(10, 'cannon'), /range/i)
  assert.equal(g.canBuild(10, 'missile'), null)
  assert.equal(g.upgrade(0), null)
  assert.equal(g.build(11, 'refinery'), null)
  assert.ok(g.income > startingIncome)
  assert.ok(g.canBuild(14, 'refinery'))
  for (let i = 0; i < 2; i++) {
    g.start()
    g.update(60)
  }
  assert.equal(g.upgrade(0), null)
  assert.equal(g.canBuild(14, 'cannon'), null)
  assert.equal(g.income, stats('hq', 3).income + stats('refinery', 1).income * 2)
})

test('sales refund a fraction of actual investment, including upgrades', () => {
  const g = new Game()
  const starting = g.credits
  assert.equal(g.build(7, 'cannon'), null)
  const b = g.buildings[7]
  let invested = COST.cannon
  for (let i = 0; i < 2; i++) {
    invested += upgradeCost(b)
    assert.equal(g.upgrade(7), null)
  }
  assert.equal(b.level, 3)
  assert.ok(g.upgrade(7))
  assert.equal(g.credits, starting - invested)
  assert.equal(refund(b), Math.floor(invested * 0.75))
  assert.equal(g.sell(7), null)
  assert.equal(g.credits, starting - invested + refund(b))
  assert.equal(g.buildings[7], null)
})

test('one airstrike per wave resolves against the projected ground disk', () => {
  const g = new Game()
  const center = { x: g.enemies[1].x, y: g.enemies[1].y }
  assert.ok(g.strike(center))
  g.start()
  assert.ok(g.strike({ x: -100, y: 0 }))
  assert.equal(g.strikeReady, true)
  assert.equal(g.strike(center), null)
  assert.equal(g.kills, 3)
  assert.equal(g.remaining, g.total - 3)
  assert.ok(g.strike(center))
  g.update(60)
  g.start()
  assert.equal(g.strikeReady, true)
  const e = g.enemies[1]
  const hp = e.hp
  assert.equal(g.strike({ x: e.x, y: e.y + ASPECT * STRIKE_RADIUS + 1 }), null)
  assert.equal(e.hp, hp)
})

test('missiles impact after flight, splash adjacent targets and survive a saved game', () => {
  const g = new Game()
  g.start()
  assert.equal(g.build(5, 'missile'), null)
  g.update(0.15)
  const [first, second] = g.enemies
  assert.equal(first.hp, first.maxHp)
  const launch = g.events.find(e => e.type === 'shot' && e.kind === 'missile')
  assert.deepEqual(Object.keys(launch.targets[0]).sort(), ['x', 'y'])
  assert.ok(first.x > launch.targets[0].x)
  const restored = Object.assign(new Game(), JSON.parse(JSON.stringify(g)))
  g.update(0.2)
  restored.update(0.2)
  assert.equal(first.hp, first.maxHp - stats('missile', 1).damage)
  assert.ok(second.hp > first.hp && second.hp < second.maxHp)
  assert.deepEqual(g, restored)
})

test('speed controls and frame batching give the same targeting, kills and payouts', () => {
  const slow = new Game()
  const fast = new Game()
  for (const g of [slow, fast]) {
    g.build(6, 'missile')
    g.start()
  }
  for (let i = 0; i < 1200; i++) slow.update(1 / 120)
  for (let i = 0; i < 20; i++) fast.update(0.5)
  assert.deepEqual(slow.events, fast.events)
  assert.deepEqual(slow.enemies, fast.enemies)
  assert.equal(slow.credits, fast.credits)
})

test('neglecting the base leads to defeat, which freezes the simulation', () => {
  const g = new Game()
  for (let i = 0; i < WAVES && g.hp; i++) {
    g.start()
    g.update(120)
  }
  assert.equal(g.phase, 'lost')
  assert.ok(g.wave < WAVES)
  assert.equal(g.hp, 0)
  assert.equal(g.events.at(-1).type, 'defeat')
  const before = JSON.stringify(g)
  g.start()
  g.update(10)
  assert.ok(g.build(6, 'cannon'))
  assert.ok(g.upgrade(0))
  assert.ok(g.sell(1))
  assert.equal(JSON.stringify(g), before)
})

// A pair places a new structure. A bare site number upgrades that structure.
// These scenarios can only spend credits earned through normal play.
function campaign(orders) {
  const g = new Game()
  for (let wave = 1; wave <= WAVES; wave++) {
    assert.equal(g.phase, 'prep', 'Expected to reach wave ' + wave)
    assert.equal(g.wave, wave)
    while (orders.length) {
      const order = orders[0]
      const error = Array.isArray(order) ? g.build(...order) : g.upgrade(order)
      if (error === 'Insufficient credits') break
      assert.equal(error, null, 'Invalid order ' + JSON.stringify(order))
      orders.shift()
    }
    assert.ok(g.used <= g.capacity && g.credits >= 0)
    g.start()
    g.update(120)
  }
  assert.equal(g.phase, 'won')
  assert.equal(g.events.at(-1).type, 'victory')
  assert.equal(g.remaining, 0)
  assert.ok(g.hp > 0)
}

test('mixed defenses and targeted upgrades can hold all twelve waves', () => {
  campaign([
    [6, 'missile'], [9, 'tesla'], 3, 1, 2, 6, 9, 1, 3,
    [7, 'missile'], 2, 6, 9, 7, [8, 'cannon'], 7, 8, 8,
  ])
})

test('an industrial opening can fund a larger base and also win', () => {
  campaign([
    [10, 'refinery'], 10, 4, [5, 'cannon'], 3, [6, 'missile'], 10, 4, 1,
    [9, 'tesla'], 3, 6, 1, 2, 9, 6, 2, 9, 0, [11, 'power'], [7, 'missile'],
    7, 7, 5, 5, [13, 'tesla'], 13, 13, 11, [8, 'missile'], 8, 8,
  ])
})

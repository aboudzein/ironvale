import test from 'node:test'
import assert from 'node:assert/strict'
import {
  Game,
  COST,
  stats,
  upgradeCost,
  refund,
  encodeCheckpoint,
  decodeCheckpoint,
  ASPECT,
  MAX_HP,
  STRIKE_RADIUS,
  WAVES,
  distance,
  TANK_RADIUS,
  UNIT_RADIUS,
  blocked,
  footprint,
  FRONTS,
  ORE,
  oreBonus,
  START,
  SUPPLIES,
  SUPPLY_VALUE,
  TANK_START,
} from '../../src/game/index.ts'

const west = { x: 1750, y: 1170 }
const north = { x: 1910, y: 1120 }
const east = { x: 2140, y: 1270 }
const south = { x: 1950, y: 1420 }
const mine = { x: 2400, y: 1240 }
const bridgehead = { x: 1010.25, y: 1240.5 }

test('Twin Lakes v1 checkpoints keep active orders, fractional time and the next combat deterministic', () => {
  const g = new Game()
  assert.equal(g.build(mine, 'refinery'), null)
  assert.equal(g.order(SUPPLIES[1]), null)
  g.update(0.217)
  assert.equal(g.tank.moving, true)

  // The original storage adapter flattened Game and discarded events.
  const legacy = JSON.stringify({ ...g, events: [] })
  assert.equal(encodeCheckpoint(g), legacy)
  assert.equal(g.events.length, 1)
  const restored = decodeCheckpoint(legacy)
  assert.ok(restored instanceof Game)
  g.events = []
  assert.deepEqual(restored, g)
  for (const instance of [g, restored]) {
    instance.update(20)
    assert.ok(instance.claimed.includes(1))
    instance.start()
    instance.update(60)
  }
  assert.deepEqual(restored, g)
})

test('corrupt checkpoints and invalid routes are discarded before they can enter the simulation', () => {
  const game = new Game()
  game.order(SUPPLIES[0])
  const data = encodeCheckpoint(game)
  for (const invalid of ['{', '[]', 'null', 'false', '{}']) assert.equal(decodeCheckpoint(invalid), null)
  for (const damage of [
    (s) => {
      s.wave = WAVES + 1
    },
    (s) => {
      s.buildings[0] = null
    },
    (s) => {
      s.buildings[1].kind = 'constructor'
    },
    (s) => {
      s.tank.moving = false
    },
    (s) => {
      s.tankPath = []
    },
    (s) => {
      s.tankPath = [START[0], s.destination]
    },
    (s) => {
      s.tankPath[0].x = -2
    },
    (s) => {
      s.destination = SUPPLIES[2]
    },
    (s) => {
      s.claimed = [0, 0]
    },
    (s) => {
      s.launches[0] = []
    },
    (s) => {
      s.enemies[0].path = [null]
    },
    (s) => {
      s.enemies[0].speed = 0
    },
    (s) => {
      s.bank = 2
    },
    (s) => {
      delete s.nextId
    },
  ]) {
    const corrupt = JSON.parse(data)
    damage(corrupt)
    assert.equal(decodeCheckpoint(JSON.stringify(corrupt)), null, String(damage))
  }
  const extra = JSON.parse(data)
  extra.start = null
  const restored = decodeCheckpoint(JSON.stringify(extra))
  assert.equal(typeof restored.start, 'function')
  game.start()
  assert.equal(decodeCheckpoint(encodeCheckpoint(game)), null)
})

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
  const bounties = g.events.filter((e) => e.type === 'destroy').reduce((sum, e) => sum + e.amount, 0)
  assert.equal(g.credits, opening + bounties + g.income)
  assert.equal(g.events.filter((e) => e.type === 'wave').length, 1)
  assert.equal(g.events.filter((e) => e.type === 'clear').length, 1)
})

test('the grid denies overloading, unsafe sales and upgrades without partial charges', () => {
  const g = new Game()
  assert.equal(g.build(west, 'tesla'), null)
  assert.equal(g.build(east, 'missile'), null)
  assert.equal(g.used, g.capacity)
  const before = JSON.stringify(g)
  assert.match(g.sell(3), /power/i)
  assert.match(g.build(north, 'cannon'), /power/i)
  assert.match(g.upgrade(1), /power/i)
  assert.ok(g.build(START[1], 'cannon'))
  assert.ok(g.sell(0))
  assert.ok(g.sell(7))
  assert.ok(g.build({ x: -1, y: 500 }, 'refinery'))
  assert.equal(JSON.stringify(g), before)
  assert.equal(g.upgrade(3), null)
  assert.ok(g.capacity > g.used)
  assert.match(g.build(north, 'cannon'), /credits/i)
  assert.equal(g.sell(5), null)
  assert.equal(g.build(north, 'cannon'), null)
})

test('production gains a flat ore bonus and scales with upgrades', () => {
  const g = new Game()
  const starting = g.income
  assert.ok(oreBonus(mine) > 0)
  assert.equal(g.build(mine, 'refinery'), null)
  assert.equal(g.income, starting + stats('refinery', 1).income + oreBonus(mine))
  assert.equal(g.upgrade(5), null)
  assert.equal(g.income, starting + stats('refinery', 2).income + oreBonus(mine))
  assert.equal(g.upgrade(0), null)
  assert.equal(g.income, starting + 20 + stats('refinery', 2).income + oreBonus(mine))
})

test('construction uses exact coordinates and excludes units, resources and staging areas', () => {
  const g = new Game()
  assert.ok(g.canBuild(g.tank, 'cannon'))
  assert.ok(g.canBuild(g.enemies[0], 'cannon'))
  assert.ok(g.canBuild(ORE[0], 'cannon'))
  assert.ok(g.canBuild(SUPPLIES[0], 'cannon'))
  for (const p of FRONTS) assert.ok(g.canBuild(p, 'cannon'))
  assert.equal(g.build(bridgehead, 'missile'), null)
  assert.equal(g.buildings[5].x, bridgehead.x)
  assert.equal(g.buildings[5].y, bridgehead.y)
  assert.deepEqual(g.events.at(-1).at, bridgehead)
  assert.ok(g.build({ x: bridgehead.x + 15, y: bridgehead.y }, 'cannon'))
})

test('a structure built during combat redirects the column without teleporting it', () => {
  const g = new Game()
  const at = { x: 1500, y: 1300 }
  g.start()
  g.update(0.5)
  const lead = g.enemies[0]
  const before = { x: lead.x, y: lead.y, left: lead.distance }
  assert.equal(g.build(at, 'cannon'), null)
  assert.equal(lead.x, before.x)
  assert.equal(lead.y, before.y)
  assert.ok(lead.distance > before.left)
  for (let n = 0; n < 2000 && g.phase === 'combat'; n++) {
    g.update(1 / 60)
    for (const e of g.enemies) {
      assert.ok(distance(e, at) >= footprint('cannon') + UNIT_RADIUS)
    }
  }
  assert.equal(g.phase, 'prep')
  assert.equal(g.wave, 2)
})

test('closing the last approach to HQ is rejected atomically', () => {
  const g = new Game()
  g.order(SUPPLIES[0])
  g.update(10)
  for (const site of [1, 2, 4, 3]) assert.equal(g.sell(site), null)
  g.credits = 10000 // Isolate the navigation rule from the cost of eight power plants.
  for (let i = 0; i < 8; i++) {
    const angle = (i * Math.PI) / 4
    const at = {
      x: START[0].x + 222 * Math.cos(angle),
      y: START[0].y + 222 * ASPECT * Math.sin(angle),
    }
    if (i < 7) assert.equal(g.build(at, 'power'), null)
    else {
      const before = JSON.stringify(g)
      assert.match(g.build(at, 'power'), /route/)
      assert.equal(JSON.stringify(g), before)
    }
  }
  g.start()
  g.update(120)
  assert.equal(g.phase, 'prep')
})

test('tank follows a new route around construction and stops when its target is occupied', () => {
  const g = new Game()
  const to = { x: 1171.27, y: 1324.79 }
  const obstacle = { x: 1520, y: 1320 }
  assert.ok(g.order(START[0]))
  assert.equal(g.order(to), null)
  assert.equal(g.build(obstacle, 'cannon'), null)
  assert.deepEqual(g.destination, to)
  for (let i = 0; i < 600 && g.tank.moving; i++) {
    g.update(1 / 60)
    assert.ok(distance(g.tank, obstacle) >= footprint('cannon') + TANK_RADIUS)
  }
  assert.equal(g.tank.moving, false)
  assert.equal(g.destination, null)
  assert.equal(distance(g.tank, to), 0)
  assert.equal(g.order(TANK_START), null)
  assert.equal(g.build(TANK_START, 'cannon'), null)
  assert.equal(g.destination, null)
  assert.equal(g.tank.moving, false)
})

test('supply caches are reachable and pay once, including after a save and in combat', () => {
  const g = new Game()
  const credits = g.credits
  for (const p of SUPPLIES) {
    assert.equal(g.order(p), null)
    for (let i = 0; i < 1800 && g.tank.moving; i++) {
      g.update(1 / 60)
      assert.equal(blocked(g.tank, TANK_RADIUS), false)
    }
    assert.equal(distance(g.tank, p), 0)
  }
  assert.equal(g.credits, credits + SUPPLIES.length * SUPPLY_VALUE)
  assert.equal(new Set(g.claimed).size, SUPPLIES.length)
  assert.equal(g.events.filter((e) => e.type === 'pickup').length, SUPPLIES.length)
  const restored = Object.assign(new Game(), JSON.parse(JSON.stringify(g)))
  restored.order(SUPPLIES[0])
  restored.update(60)
  assert.equal(restored.credits, g.credits)
  const combat = new Game()
  combat.start()
  combat.order(SUPPLIES[0])
  combat.update(2)
  assert.equal(combat.credits, credits + SUPPLY_VALUE)
  combat.update(14)
  assert.ok(combat.events.some((e) => e.type === 'shot' && e.site === -1))
})

test('sales refund a fraction of actual investment, including upgrades', () => {
  const g = new Game()
  const starting = g.credits
  assert.equal(g.build(north, 'cannon'), null)
  const b = g.buildings[5]
  let invested = COST.cannon
  for (let i = 0; i < 2; i++) {
    invested += upgradeCost(b)
    assert.equal(g.upgrade(5), null)
  }
  assert.equal(b.level, 3)
  assert.ok(g.upgrade(5))
  assert.equal(g.credits, starting - invested)
  assert.equal(refund(b), Math.floor(invested * 0.75))
  assert.equal(g.sell(5), null)
  assert.equal(g.credits, starting - invested + refund(b))
  assert.equal(g.buildings[5], null)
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
  assert.equal(g.build(bridgehead, 'missile'), null)
  g.update(0.15)
  const [first, second] = g.enemies
  assert.equal(first.hp, first.maxHp)
  const launch = g.events.find((e) => e.type === 'shot' && e.kind === 'missile')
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
    g.build(east, 'missile')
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
  assert.ok(g.build(west, 'cannon'))
  assert.ok(g.upgrade(0))
  assert.ok(g.sell(1))
  assert.equal(JSON.stringify(g), before)
})

// Each pair requests an exact construction point and structure type. Numbers
// upgrade existing structures. These plans can only spend earned credits.
function campaign(orders) {
  const g = new Game()
  const fronts = new Set()
  for (let wave = 1; wave <= WAVES; wave++) {
    assert.equal(g.phase, 'prep', 'Expected to reach wave ' + wave)
    assert.equal(g.wave, wave)
    for (const p of g.fronts) fronts.add(FRONTS.indexOf(p))
    while (orders.length) {
      const order = orders[0]
      const error = Array.isArray(order) ? g.build(...order) : g.upgrade(order)
      if (error === 'Insufficient credits') break
      assert.equal(error, null, 'Invalid order ' + JSON.stringify(order))
      orders.shift()
    }
    assert.ok(g.used <= g.capacity && g.credits >= 0)
    const data = encodeCheckpoint(g)
    const restored = decodeCheckpoint(data)
    assert.ok(restored, 'Expected a valid checkpoint at wave ' + wave)
    assert.equal(encodeCheckpoint(restored), data)
    g.start()
    for (let i = 0; g.phase === 'combat' && i < 1200; i++) {
      g.update(0.1)
      for (const [index, e] of g.enemies.entries()) {
        assert.equal(blocked(e, UNIT_RADIUS), false)
        for (let j = 0; j < index; j++) assert.ok(distance(e, g.enemies[j]) > 45)
      }
    }
  }
  assert.equal(fronts.size, FRONTS.length)
  assert.equal(g.phase, 'won')
  assert.equal(g.events.at(-1).type, 'victory')
  assert.equal(g.remaining, 0)
  assert.ok(g.hp > 0)
}

test('mixed defenses without extra refineries can hold all twelve waves', () => {
  campaign([
    [west, 'missile'],
    [east, 'cannon'],
    3,
    [south, 'tesla'],
    5,
    6,
    3,
    7,
    5,
    6,
    7,
    [north, 'missile'],
    8,
    [mine, 'power'],
    8,
    1,
    2,
    9,
    0,
  ])
})

test('an industrial opening can fund a larger base and also win', () => {
  campaign([
    [mine, 'refinery'],
    [west, 'missile'],
    4,
    3,
    [east, 'tesla'],
    [south, 'cannon'],
    5,
    6,
    7,
    8,
    3,
    [north, 'missile'],
    [{ x: 1700, y: 1530 }, 'power'],
    6,
    7,
    8,
    9,
    9,
    10,
    [{ x: 1630, y: 1420 }, 'tesla'],
    2,
    11,
    11,
    0,
    10,
    [{ x: 1900, y: 1020 }, 'missile'],
  ])
})

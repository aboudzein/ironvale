// Public boundary shared by clients and headless simulation tests.
export { Game } from './game.ts'
export { encodeCheckpoint, decodeCheckpoint } from './checkpoint.ts'
export type {
  Point,
  Kind,
  BuildKind,
  Vehicle,
  Phase,
  Tank,
  Building,
  Enemy,
  GameEvent,
  Stats,
  Mission,
} from './model.ts'
export { ASPECT, distance, pathLength } from './world/geometry.ts'
export {
  MAX_HP,
  STRIKE_RADIUS,
  MISSILE_FLIGHT,
  TANK_WIDTH,
  TANK_RANGE,
  COST,
  footprint,
  stats,
  upgradeCost,
  refund,
  WORLD,
  WAVES,
  SCENARIO,
  START,
  FRONTS,
  TANK_START,
  ORE,
  SUPPLIES,
  SUPPLY_VALUE,
  ORE_RANGE,
  ORE_BONUS,
  GROVES,
  ROCKS,
  CAMPS,
} from './content/index.ts'
export { oreBonus, blocked } from './world/terrain.ts'
export { Navigation, UNIT_RADIUS, TANK_RADIUS } from './world/navigation.ts'

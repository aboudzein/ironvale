import type { BuildKind, Point } from '../game/index.ts'
export type View = {
  tankSelected: boolean
  validPlacement: boolean
  hover: number
  selected: number
  placing: BuildKind | null
  targeting: boolean
  pointer: Point | null
  time: number
  dt: number
}

export function createView(): View {
  return {
    tankSelected: false,
    validPlacement: false,
    hover: -1,
    selected: -1,
    placing: null,
    targeting: false,
    pointer: null,
    time: 0,
    dt: 0,
  }
}

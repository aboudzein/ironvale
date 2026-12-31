import type { Kind, Vehicle } from './types.ts'
export type Rect = [number, number, number, number]
export const FRAMES: Record<Kind, Rect> = {
  hq: [0,0,543,480], cannon: [544,0,494,477], missile: [1070,0,459,480],
  power: [0,491,509,528], refinery: [514,491,560,523], tesla: [1080,488,441,536]
}
export const WIDTH: Record<Kind,number> = { hq: 236, cannon: 120, missile: 121, power: 132, refinery: 157, tesla: 105 }
export const VEHICLES: Record<Vehicle, Rect[]> = {
  scout: [[21,69,348,290],[450,50,350,345],[886,67,343,309]],
  tank: [[7,470,405,278],[425,454,408,342],[858,461,388,326]],
  siege: [[7,855,400,315],[417,834,418,410],[844,848,407,376]]
}

import { bloom, tau, type Ctx } from './drawing.ts'
import type { Rect } from './sprites.ts'

// Reuse an alpha mask for each silhouette. Its skewed ground projection
// follows the unit so a vehicle's cast shadow turns at road bends too.
export class Shadows {
  cache = new Map<Rect, HTMLCanvasElement>()
  private soil = foundation()
  draw(
    c: Ctx,
    image: CanvasImageSource,
    frame: Rect,
    width: number,
    height: number,
    moving: boolean,
    flip: boolean,
    rotation = 0,
  ) {
    let mask = this.cache.get(frame)
    if (!mask) {
      mask = document.createElement('canvas')
      mask.width = mask.height = 160
      const ctx = mask.getContext('2d')!
      ctx.drawImage(image, ...frame, 0, 0, 160, 160)
      ctx.globalCompositeOperation = 'source-in'
      ctx.fillStyle = '#171921'
      ctx.fillRect(0, 0, 160, 160)
      this.cache.set(frame, mask)
    }
    if (!moving) c.drawImage(this.soil, -width * 0.75, -width * 0.35, width * 1.5, width * 0.75)
    bloom(c, width * 0.03, 2, width * 0.61, height * 0.31, '#181312', 0.86)
    bloom(c, width * 0.16, height * 0.09, width * 0.56, height * 0.25, '#171921', 0.53)
    // Keep the base in contact with the terrain on the sunlit side too.
    c.save()
    c.globalAlpha *= 0.47
    orient(c, height, flip, rotation)
    c.drawImage(mask, -width * 0.507, -height * 0.8 + 2, width * 1.014, height * 1.003)
    c.restore()
    c.save()
    c.transform(1, 0.065, -0.58, -0.33, 0, 4)
    orient(c, height, flip, rotation)
    c.globalAlpha *= moving ? 0.43 : 0.4
    c.drawImage(mask, -width / 2, -height * 0.8, width, height)
    c.restore()
  }
}

// The sprite and both shadow projections must use the same heading. Rotate
// around the body so a turn never swings the unit off its logical position.
export function orient(c: Ctx, height: number, flip: boolean, rotation: number) {
  if (flip) c.scale(-1, 1)
  if (rotation) {
    c.translate(0, -height * 0.28)
    c.rotate(rotation)
    c.translate(0, height * 0.28)
  }
}

// Wheel traffic and construction wear through the grass at the foot of a
// building. Bake that scattering of dirt and crushed stone just once.
function foundation() {
  const stamp = document.createElement('canvas')
  stamp.width = 320
  stamp.height = 160
  const c = stamp.getContext('2d')!
  let seed = 1281
  const random = () => (seed = (16807 * seed) % 2147483647) / 2147483647
  bloom(c, 160, 80, 153, 76, '#936337', 0.91)
  for (let i = 0; i < 2100; i++) {
    const a = random() * tau
    const r = 58 + (random() + random()) * 41 + 6 * Math.sin(a * 11)
    const x = 160 + Math.cos(a) * r,
      y = 80 + Math.sin(a) * 0.5 * r
    const size = 1 + random() ** 5 * 4.6
    c.fillStyle = i % 3 ? '#53351c50' : '#eed4ad70'
    c.fillRect(x, y, size, size * 0.7)
    if (size > 5) {
      c.fillStyle = '#442e235c'
      c.fillRect(x + 2, y + 2, size, 2.4)
      c.fillStyle = '#d9c5aab8'
      c.fillRect(x, y, size * 0.9, 2)
    }
  }
  return stamp
}

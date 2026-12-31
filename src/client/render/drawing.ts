import { WORLD, type Point } from '../../game/index.ts'

export type Ctx = CanvasRenderingContext2D
export const tau = 2 * Math.PI
const sprites = new Map<string, HTMLCanvasElement>()

export function polygon(c: Ctx, ...points: number[]) {
  c.beginPath()
  c.moveTo(points[0], points[1])
  for (let i = 2; i < points.length; i += 2) c.lineTo(points[i], points[i + 1])
  c.closePath()
}

// Camera transforms include the device pixel ratio. Invert the scale and
// translation once each frame so all culling happens in world coordinates.
export class Bounds {
  left: number
  right: number
  top: number
  bottom: number

  constructor(c: Ctx) {
    const { a, d, e, f } = c.getTransform()
    this.left = Math.max(0, Math.floor(-e / a) - 1)
    this.top = Math.max(0, Math.floor(-f / d) - 1)
    this.right = Math.min(WORLD.width, Math.ceil((c.canvas.width - e) / a) + 1)
    this.bottom = Math.min(WORLD.height, Math.ceil((c.canvas.height - f) / d) + 1)
  }

  visible(p: Point, radius: number) {
    return (
      p.x + radius >= this.left &&
      p.x - radius <= this.right &&
      p.y + radius >= this.top &&
      p.y - radius <= this.bottom
    )
  }
}

// Pool the soft sprites. A late-game firefight draws hundreds of these.
export function bloom(
  c: Ctx,
  x: number,
  y: number,
  rx: number,
  ry: number,
  color: string,
  opacity: number,
) {
  if (opacity <= 0 || rx <= 0 || ry <= 0) return
  let sprite = sprites.get(color)
  if (!sprite) {
    sprite = document.createElement('canvas')
    sprite.width = sprite.height = 96
    const brush = sprite.getContext('2d')!
    const gradient = brush.createRadialGradient(48, 48, 0, 48, 48, 48)
    gradient.addColorStop(0, color)
    gradient.addColorStop(0.4, color + 'b0')
    gradient.addColorStop(1, color + '00')
    brush.fillStyle = gradient
    brush.fillRect(0, 0, 96, 96)
    sprites.set(color, sprite)
  }
  const alpha = c.globalAlpha
  c.globalAlpha *= Math.min(opacity, 1)
  c.drawImage(sprite, x - rx, y - ry, rx * 2, ry * 2)
  c.globalAlpha = alpha
}

export function lamp(c: Ctx, x: number, y: number, radius: number, color: string) {
  bloom(c, x, y, radius, radius, color, 0.72)
  bloom(c, x, y, radius * 0.38, radius * 0.35, '#fffde5', 0.95)
}

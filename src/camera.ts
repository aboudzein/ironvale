import { TANK_WIDTH, WORLD, type Mission, type Point } from './types.ts'
import { ORE, START, SUPPLIES } from './terrain.ts'
import { FRAMES, WIDTH } from './sprites.ts'

const clamp = (n: number, low: number, high: number) => Math.min(high, Math.max(low, n))
const MAP_W = 448,
  MAP_H = 240
const MAX_ZOOM = 2.8

function mapPoint(p: Point) {
  return { x: (p.x * MAP_W) / WORLD.width, y: (p.y * MAP_H) / WORLD.height }
}

export class Camera {
  zoom = 1
  hud = 1
  private width = 1
  private height = 1
  private dpr = 1
  private baseScale = 1
  private minZoom = 1
  private targetZoom = 1
  // Position in world units and its location in the unobstructed part of the screen.
  private center = { ...START[0] }
  private origin = { x: 0, y: 0 }
  private visible = { left: 0, top: 0, right: 1, bottom: 1 }
  private pivot = { x: 0, y: 0 }
  private destination: Point | null = null
  private speed = { x: 0, y: 0 }
  private elapsed = 0
  private field: HTMLCanvasElement
  private baseMap = document.createElement('canvas')

  constructor(root: HTMLElement, field: HTMLCanvasElement, terrain: HTMLCanvasElement) {
    this.field = field
    this.prepareMap(terrain)
    const resize = () => {
      const { clientWidth: w, clientHeight: h } = root
      if (!w || !h) return
      this.width = w
      this.height = h
      this.dpr = Math.min(window.devicePixelRatio, 2)
      field.width = Math.round(w * this.dpr)
      field.height = Math.round(h * this.dpr)
      const compact = w < 698 || (w < 930 && h > w * 0.88)
      root.classList.toggle('compact', compact)
      const u = (this.hud = compact ? Math.min(w / 685, h / 563, 1.05) : Math.min(w / 1335, h / 700, 1.4))
      const header = (compact ? 89 : 70) * u
      root.style.setProperty('--hud', String(u))
      root.style.setProperty('--gutter', (compact ? 12 : 22) * u + 'px')
      root.style.setProperty('--top', header + 'px')
      root.style.setProperty('--bottom', (compact ? 10 : 20) * u + 'px')
      root.style.setProperty('--deck', 175 * u + 'px')

      // Cover the canvas with one uniform scale, including on ultrawide and portrait screens.
      const cover = Math.max(w / WORLD.width, h / WORLD.height)
      this.baseScale = Math.max(cover, w / (h > w ? 930 : 1660))
      this.minZoom = cover / this.baseScale
      this.zoom = Math.max(this.minZoom, this.zoom)
      this.targetZoom = Math.max(this.minZoom, this.targetZoom)
      const bottom = h - (compact ? 350 : 198) * u
      this.visible = { left: 0, top: header, right: w, bottom }
      this.origin = { x: w / 2, y: (header + bottom) / 2 }
      this.pivot = this.origin
      this.bound(this.center)
    }
    new ResizeObserver(resize).observe(root)
    resize()
  }

  private get pixels() {
    return this.baseScale * this.zoom
  }

  private bound(p: Point) {
    const s = this.pixels
    p.x = clamp(p.x, this.origin.x / s, WORLD.width - (this.width - this.origin.x) / s)
    p.y = clamp(p.y, this.origin.y / s, WORLD.height - (this.height - this.origin.y) / s)
  }

  reset() {
    this.targetZoom = 1
    this.focus(START[0])
  }

  /** In CSS pixels, excluding the permanent header and construction panels. */
  bounds() {
    return { ...this.visible }
  }

  world(x: number, y: number): Point {
    return {
      x: this.center.x + (x - this.origin.x) / this.pixels,
      y: this.center.y + (y - this.origin.y) / this.pixels,
    }
  }

  screen(p: Point): Point {
    return {
      x: this.origin.x + (p.x - this.center.x) * this.pixels,
      y: this.origin.y + (p.y - this.center.y) * this.pixels,
    }
  }

  at(event: MouseEvent) {
    const r = this.field.getBoundingClientRect()
    return this.world(event.clientX - r.left, event.clientY - r.top)
  }

  pan(dx: number, dy: number) {
    this.destination = null
    this.targetZoom = this.zoom
    this.speed.x = this.speed.y = 0
    this.center.x -= dx / this.pixels
    this.center.y -= dy / this.pixels
    this.bound(this.center)
  }

  // Drag velocities come from the pointer in CSS pixels per second.
  endPan(vx: number, vy: number) {
    const limit = Math.min(1, (Math.max(this.width, this.height) * 1.65) / Math.max(1, Math.hypot(vx, vy)))
    this.speed.x = -vx * limit
    this.speed.y = -vy * limit
  }

  focus(p: Point) {
    this.speed.x = this.speed.y = 0
    this.pivot = this.origin
    this.destination = { x: p.x, y: p.y }
  }

  /** At wide zoom the HUD can cover the north or south edge of the map.
   * Zoom only enough to reveal a unit picked with a camera shortcut. */
  reveal(p: Point) {
    const north = (this.visible.top + 52) / Math.max(1, p.y)
    const south = (this.height - this.visible.bottom + 38) / Math.max(1, WORLD.height - p.y)
    const fit = Math.max(north, south) / this.baseScale
    this.targetZoom = clamp(fit, this.targetZoom, MAX_ZOOM)
    this.focus(p)
  }

  scale(factor: number, anchor?: Point) {
    this.destination = null
    this.speed.x = this.speed.y = 0
    this.pivot = anchor ? this.screen(anchor) : this.origin
    this.targetZoom = clamp(this.targetZoom * factor, this.minZoom, MAX_ZOOM)
  }

  // Pinch follows physical finger positions immediately. Wheel input eases instead.
  pinch(factor: number, anchor: Point) {
    const p = this.screen(anchor)
    this.targetZoom = this.zoom = clamp(this.zoom * factor, this.minZoom, MAX_ZOOM)
    const after = this.world(p.x, p.y)
    this.center.x += anchor.x - after.x
    this.center.y += anchor.y - after.y
    this.bound(this.center)
  }

  update(dt: number, axis: Point) {
    if (dt <= 0) return
    this.elapsed += dt
    if (this.zoom !== this.targetZoom) {
      // Ease in log scale, then offset by the exact change in world units under the cursor.
      const previous = 1 / this.pixels
      this.zoom *= (this.targetZoom / this.zoom) ** (1 - Math.exp(-18 * dt))
      if (Math.abs(this.targetZoom - this.zoom) < 0.0001) this.zoom = this.targetZoom
      const offset = previous - 1 / this.pixels
      this.center.x += (this.pivot.x - this.origin.x) * offset
      this.center.y += (this.pivot.y - this.origin.y) * offset
    }

    const length = Math.hypot(axis.x, axis.y)
    if (length > 0) this.destination = null
    if (this.destination) {
      const goal = { ...this.destination }
      this.bound(goal)
      const follow = 1 - Math.exp(-14 * dt)
      this.center.x += (goal.x - this.center.x) * follow
      this.center.y += (goal.y - this.center.y) * follow
      if (
        this.zoom === this.targetZoom &&
        Math.hypot(goal.x - this.center.x, goal.y - this.center.y) * this.pixels < 0.15
      ) {
        this.center = goal
        this.destination = null
      }
    } else {
      // Integrate the easing curve analytically. Drag inertia and keyboard movement
      // cover the same distance at 30, 60 and 144 Hz.
      const rate = length ? 15 : 10
      const blend = 1 - Math.exp(-rate * dt)
      const speed = clamp(Math.max(this.width, this.height) * 0.63, 420, 1600) / Math.max(1, length)
      for (const k of ['x', 'y'] as const) {
        const target = axis[k] * speed
        const difference = this.speed[k] - target
        this.center[k] += (target * dt + (difference * blend) / rate) / this.pixels
        this.speed[k] -= difference * blend
        if (!target && Math.abs(this.speed[k]) < 0.1) this.speed[k] = 0
      }
    }
    const { x, y } = this.center
    this.bound(this.center)
    if (x !== this.center.x) this.speed.x = 0
    if (y !== this.center.y) this.speed.y = 0
  }

  apply(ctx: CanvasRenderingContext2D) {
    const scale = this.pixels * this.dpr
    const topLeft = this.screen({ x: 0, y: 0 })
    ctx.setTransform(scale, 0, 0, scale, topLeft.x * this.dpr, topLeft.y * this.dpr)
  }

  hitTest(game: Mission, p: Point) {
    let best = -1,
      score = Infinity
    game.buildings.forEach((b, i) => {
      if (!b) return
      const width = WIDTH[b.kind]
      const height = (width * FRAMES[b.kind][3]) / FRAMES[b.kind][2]
      const x = (p.x - b.x) / width
      const y = (p.y - b.y) / height + 0.29
      const d = x * x + y * y
      if (d <= 0.29 && d < score) {
        best = i
        score = d
      }
    })
    return best
  }

  tankHit(game: Mission, p: Point): boolean {
    const r = Math.max(0.55 * TANK_WIDTH, 16 / this.pixels)
    return Math.hypot(p.x - game.tank.x, (p.y - game.tank.y + TANK_WIDTH * 0.18) / 0.78) <= r
  }

  private prepareMap(terrain: HTMLCanvasElement) {
    const base = this.baseMap
    base.width = MAP_W
    base.height = MAP_H
    const c = base.getContext('2d')!
    c.imageSmoothingQuality = 'high'
    c.filter = 'saturate(55%) brightness(75%)'
    c.drawImage(terrain, 0, 0, MAP_W, MAP_H)
    c.filter = 'none'
    c.fillStyle = '#072b3466'
    c.fillRect(0, 0, MAP_W, MAP_H)
    c.fillStyle = '#baf3ff21'
    for (let x = 0; x < MAP_W; x += 32) c.fillRect(x, 0, 1, MAP_H)
    for (let y = 0; y < MAP_H; y += 30) c.fillRect(0, y, MAP_W, 1)
    for (const ore of ORE) {
      const p = mapPoint(ore)
      c.save()
      c.translate(p.x, p.y)
      c.rotate(Math.PI / 4)
      c.fillStyle = '#ff9e26'
      c.strokeStyle = '#ffe2a3'
      c.lineWidth = 1.5
      c.fillRect(-4.5, -4.5, 9, 9)
      c.strokeRect(-4.5, -4.5, 9, 9)
      c.restore()
    }
  }

  map(c: CanvasRenderingContext2D, game: Mission, selected: number) {
    c.save()
    c.scale(c.canvas.width / MAP_W, c.canvas.height / MAP_H)
    c.drawImage(this.baseMap, 0, 0)
    const a = mapPoint(this.world(0, this.visible.top))
    const b = mapPoint(this.world(this.width, this.visible.bottom))
    const w = b.x - a.x,
      h = b.y - a.y
    c.beginPath()
    c.rect(0, 0, MAP_W, MAP_H)
    c.rect(a.x, a.y, w, h)
    c.fillStyle = '#00111d58'
    c.fill('evenodd')
    c.lineWidth = 2
    c.strokeStyle = '#e2fcffdd'
    c.strokeRect(a.x + 1, a.y + 1, w - 2, h - 2)

    SUPPLIES.forEach((stash, i) => {
      if (game.claimed.includes(i)) return
      const { x, y } = mapPoint(stash)
      c.fillStyle = '#0c402a'
      c.fillRect(x - 6, y - 6, 12, 12)
      c.fillStyle = '#75ff84'
      c.fillRect(x - 5, y - 2, 10, 4)
      c.fillRect(x - 2, y - 5, 4, 10)
    })

    game.buildings.forEach((building, i) => {
      if (!building) return
      const { x, y } = mapPoint(building)
      const r = i === 0 ? 7 : 4.8
      c.lineWidth = 1.8
      c.fillStyle = i === selected ? '#ffc531' : '#1486ff'
      c.strokeStyle = i === selected ? '#fff2bb' : '#c7eeff'
      c.fillRect(x - r, y - r, r * 2, r * 2)
      c.strokeRect(x - r, y - r, r * 2, r * 2)
    })

    const tank = mapPoint(game.tank)
    c.save()
    c.strokeStyle = '#6cffe5'
    if (game.destination) {
      const dest = mapPoint(game.destination)
      c.setLineDash([5, 4])
      c.beginPath()
      c.moveTo(tank.x, tank.y)
      c.lineTo(dest.x, dest.y)
      c.stroke()
      c.setLineDash([])
      c.strokeRect(dest.x - 3, dest.y - 3, 6, 6)
    }
    c.translate(tank.x, tank.y)
    c.rotate(game.tank.angle)
    c.beginPath()
    c.moveTo(10, 0)
    c.lineTo(-6, -6)
    c.lineTo(-3, 0)
    c.lineTo(-6, 6)
    c.closePath()
    c.fillStyle = '#6cffe5'
    c.strokeStyle = '#062d30'
    c.stroke()
    c.fill()
    c.restore()

    const hq = mapPoint(START[0])
    for (const front of game.fronts) {
      const p = mapPoint(front)
      c.save()
      c.translate(p.x, p.y)
      c.rotate(Math.atan2(hq.y - p.y, hq.x - p.x))
      c.strokeStyle = '#ff674c'
      c.lineWidth = 4
      c.globalAlpha = 0.83 + 0.17 * Math.sin(this.elapsed * 5)
      c.beginPath()
      for (const offset of [0, 8]) {
        c.moveTo(offset - 6, -9)
        c.lineTo(offset + 1, 0)
        c.lineTo(offset - 6, 9)
      }
      c.stroke()
      c.restore()
    }
    for (const enemy of game.enemies) {
      const p = mapPoint(enemy)
      c.fillStyle = '#fa3a2a'
      c.strokeStyle = '#ffb094'
      c.lineWidth = 1.3
      c.beginPath()
      c.arc(p.x, p.y, 4, 0, Math.PI * 2)
      c.fill()
      c.stroke()
    }
    c.restore()
  }
}

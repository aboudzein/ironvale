import { ROAD, SITES, WORLD, type Mission, type Point } from './types.ts'
import { FRAMES, WIDTH } from './sprites.ts'

const clamp = (n: number, low: number, high: number) => Math.min(high, Math.max(low, n))

export class Camera {
  zoom = 1
  hud = 1
  private width = 1
  private height = 1
  private sx = 1
  private sy = 1
  private left = 0
  private top = 0
  private dpr = 1
  private bottom = 0
  private field: HTMLCanvasElement
  private baseMap = document.createElement('canvas')

  constructor(root: HTMLElement, field: HTMLCanvasElement, terrain: HTMLImageElement) {
    this.field = field
    this.prepareMap(terrain)
    const resize = () => {
      const { clientWidth: w, clientHeight: h } = root
      this.width = w
      this.height = h
      this.dpr = Math.min(window.devicePixelRatio, 2)
      field.width = Math.round(w * this.dpr)
      field.height = Math.round(h * this.dpr)
      const compact = w < 698 || (w < 930 && h > w * 0.88)
      root.classList.toggle('compact', compact)
      const u = (this.hud = compact ? Math.min(w / 685, h / 563, 1.05) : Math.min(w / 1335, h / 700, 1.4))
      root.style.setProperty('--hud', String(u))
      root.style.setProperty('--gutter', (compact ? 12 : 22) * u + 'px')
      root.style.setProperty('--top', (compact ? 89 : 70) * u + 'px')
      root.style.setProperty('--bottom', (compact ? 10 : 20) * u + 'px')
      root.style.setProperty('--deck', 175 * u + 'px')
      this.bottom = compact ? 157 * u : 0
      this.sy = (h - this.bottom) / WORLD.height
      this.sx = Math.max(w / WORLD.width, this.sy * 0.83)
      this.reset()
    }
    new ResizeObserver(resize).observe(root)
    resize()
  }

  private bound() {
    this.left = clamp(this.left, 0, Math.max(0, WORLD.width - this.width / (this.sx * this.zoom)))
    this.top = clamp(
      this.top,
      0,
      Math.max(0, WORLD.height - (this.height - this.bottom) / (this.sy * this.zoom)),
    )
  }

  reset() {
    this.zoom = 1
    this.focus({ x: this.width / this.sx < 1150 ? 548 : WORLD.width / 2, y: WORLD.height / 2 })
  }

  world(x: number, y: number): Point {
    return { x: this.left + x / (this.sx * this.zoom), y: this.top + y / (this.sy * this.zoom) }
  }

  at(event: MouseEvent) {
    const r = this.field.getBoundingClientRect()
    return this.world(event.clientX - r.left, event.clientY - r.top)
  }

  pan(dx: number, dy: number) {
    this.left -= dx / (this.sx * this.zoom)
    this.top -= dy / (this.sy * this.zoom)
    this.bound()
  }

  focus(p: Point) {
    this.left = p.x - this.width / (2 * this.sx * this.zoom)
    this.top = p.y - ((this.height - this.bottom) * 0.44) / (this.sy * this.zoom)
    this.bound()
  }

  scale(factor: number, anchor = this.world(this.width / 2, (this.height - this.bottom) / 2)) {
    const newZoom = clamp(this.zoom * factor, 1, 2.35)
    const fraction = 1 - this.zoom / newZoom
    this.left += (anchor.x - this.left) * fraction
    this.top += (anchor.y - this.top) * fraction
    this.zoom = newZoom
    this.bound()
  }

  apply(ctx: CanvasRenderingContext2D) {
    const k = this.zoom * this.dpr
    ctx.setTransform(k * this.sx, 0, 0, k * this.sy, -this.left * this.sx * k, -this.top * this.sy * k)
  }

  hitTest(game: Mission, p: Point) {
    let best = -1,
      score = Infinity
    SITES.forEach((site, i) => {
      if (site.level > game.buildings[0]!.level) return
      const kind = game.buildings[i]?.kind
      const w = kind ? WIDTH[kind] : 106
      const h = kind ? (w * FRAMES[kind][3]) / FRAMES[kind][2] : 78
      const x = (p.x - site.x) / w
      const y = (p.y - site.y) / h + (kind ? 0.29 : 0)
      const d = x * x + y * y
      if (d <= 0.29 && d < score) {
        best = i
        score = d
      }
    })
    return best
  }

  private prepareMap(terrain: HTMLImageElement) {
    const base = this.baseMap
    base.width = 448
    base.height = 240
    const c = base.getContext('2d')!
    c.filter = 'grayscale(70%) brightness(65%)'
    c.drawImage(terrain, 0, 0, 448, 240)
    c.filter = 'none'
    c.fillStyle = '#06272a66'
    c.fillRect(0, 0, 448, 240)
    c.fillStyle = '#a2e3de21'
    for (let x = 0; x < 448; x += 32) c.fillRect(x, 0, 1, 240)
    for (let y = 0; y < 240; y += 30) c.fillRect(0, y, 448, 1)
    c.scale(448 / WORLD.width, 240 / WORLD.height)
    c.beginPath()
    for (const p of ROAD) c.lineTo(p.x, p.y)
    c.lineWidth = 12
    c.strokeStyle = '#ead49e'
    c.stroke()
  }

  map(c: CanvasRenderingContext2D, game: Mission, selected: number) {
    c.drawImage(this.baseMap, 0, 0)
    c.save()
    c.scale(448 / WORLD.width, 240 / WORLD.height)
    const dot = (p: Point, r: number, color: string, outline: string) => {
      c.fillStyle = color
      c.strokeStyle = outline
      c.lineWidth = 6
      c.fillRect(p.x - r, p.y - r, r * 2, r * 2)
      c.strokeRect(p.x - r, p.y - r, r * 2, r * 2)
    }
    game.buildings.forEach((b, i) => {
      if (b) dot(SITES[i], i === 0 ? 30 : 20, selected === i ? '#ffc345' : '#2992ff', '#bbebff')
    })
    for (const e of game.enemies) dot(e, 14, '#fc4a3b', '#ff9a77')
    const a = this.world(0, 0),
      b = this.world(this.width, this.height - this.bottom)
    if (b.x - a.x < WORLD.width - 1 || this.zoom > 1) {
      c.beginPath()
      c.rect(0, 0, WORLD.width, WORLD.height)
      c.rect(a.x, a.y, b.x - a.x, b.y - a.y)
      c.fillStyle = '#00131f80'
      c.fill('evenodd')
      c.lineWidth = 9
      c.strokeStyle = '#eefeffdf'
      c.strokeRect(a.x + 4, a.y + 4, b.x - a.x - 8, b.y - a.y - 8)
    }
    c.restore()
  }
}

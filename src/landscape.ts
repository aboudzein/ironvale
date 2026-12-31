import { WORLD, type Mission, type Point } from './types.ts'
import { CAMPS, GROVES, ORE, ROCKS, SUPPLIES } from './terrain.ts'
import type { Rect } from './sprites.ts'

// Atlas regions include a transparent gutter. Ground anchors use the visible base.
const frames: Rect[] = [
  [57, 4, 405, 511],
  [522, 4, 444, 507],
  [1026, 118, 506, 374],
  [5, 572, 455, 396],
  [485, 520, 550, 492],
  [1055, 570, 472, 421],
]
const [pine, grove, rock, vein, camp, crate] = frames
type Ctx = CanvasRenderingContext2D
type Prop = Point & { frame: Rect; width: number; flip: boolean }

function surface(w: number, h: number) {
  const canvas = document.createElement('canvas')
  canvas.width = w
  canvas.height = h
  return canvas.getContext('2d')!
}

// Faction-color only the painted armor. Metal tracks, shadows and decals stay neutral.
export function factionAtlas(column: HTMLImageElement) {
  const c = surface(column.width, column.height)
  c.drawImage(column, 0, 0)
  const pixels = c.getImageData(0, 0, column.width, column.height)
  const d = pixels.data
  for (let i = 0; i < d.length; i += 4) {
    const [r, g, b] = [d[i], d[i + 1], d[i + 2]]
    const red = Math.max(0, Math.min(r - g, r - b))
    d[i] = r - red
    d[i + 1] = g + red * 0.28
    d[i + 2] = b + red * 1.1
  }
  c.putImageData(pixels, 0, 0)
  return c.canvas
}

function shadow(c: Ctx, x: number, y: number, w: number, h: number, color: string) {
  c.save()
  c.translate(x, y)
  c.scale(w, h)
  const falloff = c.createRadialGradient(0, 0, 0, 0, 0, 1)
  falloff.addColorStop(0, color)
  falloff.addColorStop(1, '#16190b00')
  c.fillStyle = falloff
  c.fillRect(-1, -1, 2, 2)
  c.restore()
}

// All expensive ground detail and prop shadows are composed once, never on a pan.
export function landscape(plate: HTMLImageElement, sprites: HTMLImageElement) {
  let seed = 479
  function random() {
    seed = (Math.imul(seed, 1664525) + 1013904223) >>> 0
    return seed / 4294967296
  }
  const c = surface(WORLD.width, WORLD.height)
  c.drawImage(plate, 0, 0, WORLD.width, WORLD.height)
  const grain = surface(512, 512)
  const image = grain.createImageData(512, 512)
  for (let i = 0; i < image.data.length; i += 4) {
    const l = Math.round(random() * 255)
    image.data[i] = image.data[i + 1] = image.data[i + 2] = l
    image.data[i + 3] = 27
  }
  grain.putImageData(image, 0, 0)
  c.globalCompositeOperation = 'overlay'
  c.fillStyle = c.createPattern(grain.canvas, 'repeat')!
  c.fillRect(0, 0, WORLD.width, WORLD.height)
  c.globalCompositeOperation = 'source-over'
  // Give the open meadows more structure at close camera distances.
  const grass = ['#43501840', '#85904755', '#83692c38', '#ffec9b62', '#58621665', '#ffe9a23b']
  for (let i = 0; i < 3200; i++) {
    const x = 400 + random() * 2820,
      y = 530 + random() * 1480
    const color = grass[Math.floor(random() * grass.length)]
    c.fillStyle = color
    for (let j = 0; j < 16; j++) {
      const a = random() * Math.PI * 2,
        r = random() * 36
      const u = x + Math.cos(a) * r,
        v = y + Math.sin(a) * r * 0.58
      c.fillRect(u, v, random() * 2 + 0.5, random() * 2 + 0.5)
      if (j % 4 === 0) c.fillRect(u + 1, v - 1.5, 1, 1.7)
    }
  }

  const props: Prop[] = []
  function add(frame: Rect, x: number, y: number, width: number) {
    props.push({ frame, x, y, width, flip: random() < 0.5 })
  }
  for (const [x, y, r] of GROVES) {
    shadow(c, x, y, r * 1.5, r, '#2d2918dc')
    const n = Math.ceil(r / 12)
    for (let i = 0; i < n; i++) {
      const a = i * 2.4 + random() * 0.35,
        d = r * Math.sqrt(i / n) * 0.93
      const px = x + Math.sin(a) * d,
        py = y + Math.cos(a) * d * 0.64
      const size = (65 + random() * 45) * (1 - (0.3 * i) / n)
      add(i % 3 === 0 ? pine : grove, px, py, size)
      if (i % 3 === 0) add(rock, px + 18, py + 5, 29 + random() * 24)
    }
    for (let i = 0; i < 14; i++) {
      const a = i * 0.55
      add(rock, x + Math.cos(a) * (r + 8), y + Math.sin(a) * r * 0.7, 9 + random() * 13)
    }
  }
  for (const [x, y, r] of ROCKS) {
    add(rock, x, y, r * 1.83)
    for (let i = 0; i < 10; i++) {
      const a = i * 2.4,
        d = r * (0.72 + random() * 0.55)
      add(rock, x + Math.cos(a) * d, y + Math.sin(a) * d * 0.65, r * (0.16 + random() * 0.32))
    }
  }
  for (const { x, y } of ORE) {
    shadow(c, x, y, 114, 61, '#c78218')
    add(vein, x - 13, y - 7, 93)
    add(vein, x + 27, y + 5, 69)
    add(vein, x - 35, y + 19, 52)
    for (let j = 0; j < 20; j++) {
      const angle = j * 2.4,
        radius = 36 + random() * 44
      add(vein, x + Math.cos(angle) * radius, y + Math.sin(angle) * radius * 0.52, 8 + random() * 17)
    }
  }
  for (const { x, y } of CAMPS) add(camp, x, y, 111)
  const silhouettes = new Map<Rect, HTMLCanvasElement>()
  for (const f of frames) {
    const mask = surface(210, Math.ceil((210 * f[3]) / f[2]))
    mask.drawImage(sprites, ...f, 0, 0, mask.canvas.width, mask.canvas.height)
    mask.globalCompositeOperation = 'source-in'
    mask.fillStyle = '#101722'
    mask.fillRect(0, 0, mask.canvas.width, mask.canvas.height)
    silhouettes.set(f, mask.canvas)
  }
  props.sort((a, b) => a.y - b.y)
  for (const p of props) {
    const { frame: f, x, y, width: w } = p
    const h = (w * f[3]) / f[2]
    c.save()
    c.translate(x, y)
    c.transform(p.flip ? -1 : 1, 0, -0.64, -0.32, 0, 0)
    c.globalAlpha = 0.32
    c.drawImage(silhouettes.get(f)!, -w * 0.5, -h * 0.9, w, h)
    c.restore()
    if (w > 20) shadow(c, x, y, w * 0.65, w * 0.32, '#191c12c0')
  }
  for (const { frame: f, x, y, width: w, flip } of props) {
    c.save()
    c.translate(x, y)
    if (flip) c.scale(-1, 1)
    const h = (w * f[3]) / f[2]
    c.drawImage(sprites, ...f, -w * 0.5, -h * 0.88, w, h)
    c.restore()
  }
  return c.canvas
}

export function supplyAt(p: Point, game: Mission) {
  return SUPPLIES.find(
    (s, i) => !game.claimed.includes(i) && Math.hypot(s.x - p.x, (s.y - 22 - p.y) * 0.86) < 48,
  )
}

export function drawSupplies(c: Ctx, sprites: HTMLImageElement, game: Mission, time: number) {
  c.save()
  for (const [i, { x, y }] of SUPPLIES.entries()) {
    if (game.claimed.includes(i)) continue
    shadow(c, x + 7, y, 44, 18, '#101708f0')
    c.drawImage(sprites, ...crate, x - 30, y - 43, 60, 54)
    const cy = y - 60 + 2 * Math.sin(time * 3 + i)
    c.fillStyle = '#09291ecc'
    c.beginPath()
    c.arc(x, cy, 11, 0, Math.PI * 2)
    c.fill()
    c.fillStyle = '#a3ffad'
    c.fillRect(x - 6, cy - 2, 12, 4)
    c.fillRect(x - 2, cy - 6, 4, 12)
  }
  for (const [i, { x, y }] of ORE.entries()) {
    const a = (time * 1.05 + i) % 3
    if (a > 0.7) continue
    const size = 8 * Math.sin((a / 0.7) * Math.PI)
    c.fillStyle = '#fffaca'
    c.fillRect(x + 8 - size, y - 36, size * 2, 1.7)
    c.fillRect(x + 7, y - 36 - size, 1.7, size * 2)
  }
  c.restore()
}

import { ASPECT, MAX_HP, SITES, STRIKE_RADIUS, type Art, type Building, type Enemy,
  type GameEvent, type Kind, type Mission, type Point, type View } from './types.ts'
import { FRAMES, VEHICLES, WIDTH, type Rect } from './sprites.ts'
import { Effects, arc, atmosphere, bloom, lamp, motes, plume } from './effects.ts'
import { stats } from './simulation.ts'

type Ctx = CanvasRenderingContext2D
const tau = Math.PI * 2
const vehicleWidth = { scout: 65, tank: 81, siege: 98 }
const levels = ['#fff', '#fff', '#aaecff', '#ffd75a']

function polygon(c: Ctx, ...points: number[]) {
  c.beginPath()
  c.moveTo(points[0], points[1])
  for (let i = 2; i < points.length; i += 2) c.lineTo(points[i], points[i + 1])
  c.closePath()
}

function disk(c: Ctx, p: Point, radius: number, t: number, strike = false) {
  if (!radius) return
  c.save()
  c.translate(p.x, p.y)
  c.scale(1, ASPECT)
  c.beginPath()
  c.arc(0, 0, radius, 0, tau)
  c.fillStyle = strike ? '#ec451c39' : '#3fb8ff33'
  c.fill()
  c.strokeStyle = '#10242e88'
  c.lineWidth = 5
  c.stroke()
  c.lineWidth = 2.3
  c.strokeStyle = strike ? '#ffbc69' : '#aeebff'
  c.setLineDash([11, 6])
  c.lineDashOffset = -t * 14
  c.stroke()
  c.restore()
}

function reticle(c: Ctx, p: Point) {
  c.save()
  c.translate(p.x, p.y)
  c.beginPath()
  c.arc(0, 0, 18, 0, tau)
  for (let i = 0; i < 4; i++) {
    c.rotate(tau / 4)
    c.moveTo(11, 0)
    c.lineTo(28, 0)
  }
  c.lineWidth = 5
  c.strokeStyle = '#301905a0'
  c.stroke()
  c.lineWidth = 2.4
  c.strokeStyle = '#fff4c8'
  c.stroke()
  c.fillStyle = '#ff6037'
  c.fillRect(-3, -3, 6, 6)
  c.restore()
}

function pad(c: Ctx, p: Point, hot: boolean, placing: boolean, t: number) {
  c.save()
  c.translate(p.x, p.y)
  const size = hot ? 1.16 : placing ? 1.04 + 0.04 * Math.sin(t * 4) : 1
  c.scale(size, size)
  const accent = hot ? '#ffda55' : placing ? '#9df2ff' : '#fffef3'
  bloom(c, 1, 3, 54, 30, '#142120', 0.37)
  polygon(c, -42, 0, 0, -23, 42, 0, 0, 23)
  c.fillStyle = hot ? '#3b361dbe' : placing ? '#0626359e' : '#12221f7b'
  c.fill()
  c.lineWidth = 1.7
  c.strokeStyle = hot ? '#ffd550' : '#fffeec9c'
  c.stroke()
  c.lineWidth = 3
  c.lineCap = 'square'
  c.strokeStyle = accent
  c.beginPath()
  for (const sign of [-1, 1]) {
    c.moveTo(33 * sign, -7.1)
    c.lineTo(46 * sign, 0)
    c.lineTo(33 * sign, 7.1)
    c.moveTo(-13, 18.5 * sign)
    c.lineTo(0, 25.6 * sign)
    c.lineTo(13, 18.5 * sign)
  }
  c.stroke()
  c.lineWidth = 4.7
  c.beginPath()
  c.moveTo(0, -8.4)
  c.lineTo(0, 8.4)
  c.moveTo(-8.4, 0)
  c.lineTo(8.4, 0)
  c.stroke()
  c.restore()
}

function routeArrows(c: Ctx, t: number) {
  c.save()
  c.translate(367, 389)
  c.rotate(0.32)
  c.lineWidth = 2.6
  c.lineJoin = 'round'
  for (let i = 0; i < 3; i++) {
    c.globalAlpha = 0.82 + 0.18 * Math.cos(t * 5 - i * 1.05)
    polygon(c, -6, -11, 2, -11, 11, 0, 2, 11, -6, 11, 2, 0)
    c.strokeStyle = '#5a220de6'
    c.stroke()
    c.fillStyle = i === 0 ? '#ff8734' : i === 1 ? '#ff9d31' : '#ffc253'
    c.fill()
    c.translate(17, 0)
  }
  c.restore()
}

function hqHealth(c: Ctx, p: Point, hp: number, level: number) {
  c.save()
  // The last expansion opens the site above HQ.
  c.translate(p.x, p.y + WIDTH.hq * (level === 3 ? 0.32 : -0.8))
  c.lineJoin = 'round'
  polygon(c, -58, -7, 61, -7, 57, 7, -58, 7)
  c.fillStyle = '#09141ef2'
  c.fill()
  c.strokeStyle = '#aec3ca'
  c.lineWidth = 1.25
  c.stroke()
  c.fillStyle = hp > MAX_HP / 2 ? '#6bec8c' : hp > MAX_HP / 4 ? '#ffbc51' : '#ff6257'
  for (let i = 0; i < hp; i++) c.fillRect(-44 + i * 5, -3.5, 4.4, 7)
  c.translate(-57, 0)
  polygon(c, -15, -12, 0, -17, 15, -12, 13, 8, 0, 18, -13, 8)
  c.lineWidth = 5
  c.strokeStyle = '#101821'
  c.stroke()
  c.lineWidth = 2
  c.strokeStyle = '#e5f6ff'
  c.stroke()
  c.fillStyle = '#1657bd'
  c.fill()
  polygon(c, -13, -11, 0, -15, 0, 16, -11, 7)
  c.fillStyle = '#287dea'
  c.fill()
  c.beginPath()
  for (let i = 0; i < 10; i++) {
    const r = i % 2 ? 4.3 : 10
    c.lineTo(Math.sin(i * tau / 10) * r, -Math.cos(i * tau / 10) * r - 1)
  }
  c.fillStyle = 'white'
  c.fill()
  c.restore()
}

function rank(c: Ctx, p: Point, level: number, w: number) {
  if (level < 2) return
  c.save()
  c.translate(p.x + 0.3 * w, p.y + 0.095 * w)
  polygon(c, -12, -12, 12, -12, 12, 8, 0, 16, -12, 8)
  c.fillStyle = '#111c2cee'
  c.fill()
  c.lineWidth = 1.5
  c.strokeStyle = levels[level]
  c.stroke()
  c.fillStyle = levels[level]
  for (let i = 0; i < level; i++) {
    polygon(c, -7, -4, 0, -8, 7, -4, 7, 0, 0, -4, -7, 0)
    c.fill()
    c.translate(0, 6)
  }
  c.restore()
}

function vehicleFrame(enemy: Enemy) {
  return VEHICLES[enemy.kind][enemy.angle > 0.36 ? 1 : enemy.angle < -0.36 ? 2 : 0]
}

function lifeBar(c: Ctx, e: Enemy) {
  const w = vehicleWidth[e.kind], frame = vehicleFrame(e)
  const x = e.x - w * 0.3, y = e.y - w * frame[3] / frame[2] * 0.79 - 9
  c.fillStyle = '#190e10ec'
  c.fillRect(x - 1.7, y - 1.7, w * 0.6 + 3.4, 7.3)
  c.fillStyle = e.slow > 0 ? '#61ebff' : '#ff5844'
  c.fillRect(x, y, w * 0.6 * e.hp / e.maxHp, 4)
}

// Reuse an alpha mask for each silhouette. Its skewed ground projection
// follows the unit so a vehicle's cast shadow turns at road bends too.
class Shadows {
  cache = new Map<Rect, HTMLCanvasElement>()
  private soil = foundation()
  draw(c: Ctx, image: HTMLImageElement, frame: Rect, width: number, height: number, moving: boolean) {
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
    c.drawImage(mask, -width * 0.507, -height * 0.8 + 2, width * 1.014, height * 1.003)
    c.restore()
    c.save()
    c.transform(1, 0.065, -0.58, -0.33, 0, 4)
    c.globalAlpha *= moving ? 0.43 : 0.4
    c.drawImage(mask, -width / 2, -height * 0.8, width, height)
    c.restore()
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
  const random = () => ((seed = 16807 * seed % 2147483647) / 2147483647)
  bloom(c, 160, 80, 153, 76, '#936337', 0.91)
  for (let i = 0; i < 2100; i++) {
    const a = random() * tau
    const r = 58 + (random() + random()) * 41 + 6 * Math.sin(a * 11)
    const x = 160 + Math.cos(a) * r, y = 80 + Math.sin(a) * 0.5 * r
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

function vehicle(c: Ctx, art: Art, shadow: Shadows, e: Enemy, active: boolean, t: number) {
  const w = vehicleWidth[e.kind], rect = vehicleFrame(e), h = rect[3] * w / rect[2]
  const angle = e.angle > 0.36 ? 0.64 : e.angle < -0.36 ? -0.64 : 0
  c.save()
  c.translate(e.x, e.y)
  c.rotate((e.angle - angle) * 0.47)
  if (active && e.x > 341) {
    for (let i = 0; i < 5; i++) {
      const a = (t * 1.6 + i / 5) % 1
      const dx = w * (0.27 + a * 0.65)
      bloom(c, -Math.cos(angle) * dx, -Math.sin(angle) * dx + 4 * Math.sin(i),
        13 + a * 11, 7 + a * 10, '#e9c89b', 0.42 * (1 - a))
    }
  }
  shadow.draw(c, art.column, rect, w, h, true)
  if (e.slow > 0) bloom(c, 0, -5, w * 0.7, h * 0.68, '#2edaff', 0.9)
  const bob = active ? Math.sin(t * 29 + e.id) * 0.8 : 0
  c.drawImage(art.column, ...rect, -w / 2, bob - h * 0.8, w, h)
  if (e.kind === 'scout' && angle === 0) lamp(c, w * 0.446, bob - h * 0.26, 6, '#ffd67a')
  if (e.hp < e.maxHp * 0.4) plume(c, -w * 0.2, -h * 0.43, 54, t + e.id, false)
  c.restore()
}

function pennant(c: Ctx, origin: Point, width: number, t: number) {
  c.save()
  c.translate(origin.x, origin.y)
  const low = Math.sin(t * 3.6), high = Math.sin(t * 6.3 + 0.8)
  const fold = (u: number) => 0.047 * width * Math.sin(u * 6 - t * 3.6) * u
  const top = (a: number) => fold(a) - a * width * (0.13 + 0.03 * low)
  const bottom = (a: number) => top(a) + width * (0.49 + a * 0.025 * high)
  for (let i = 0; i < 12; i++) {
    const u = i / 12, v = (i + 1) / 12
    const l = u * width, r = v * width + 0.6
    polygon(c, l, top(u), r, top(v), r, bottom(v), l, bottom(u))
    c.fillStyle = 'hsl(219 86% ' + (37 + 8 * Math.cos(u * 6 - t * 3.6)) + '%)'
    c.fill()
  }
  c.scale(width, width)
  c.translate(0.44, 0.18 + fold(0.44) / width)
  c.fillStyle = '#e7f4ff'
  polygon(c, -0.09, -0.09, -0.04, -0.1, -0.04, -0.04, 0.04, -0.05, 0.04, -0.11,
    0.09, -0.12, 0.09, 0.025, 0, 0.13, -0.09, 0.05)
  c.fill()
  c.restore()
}

// Lamp and stack locations are in original atlas coordinates, so they
// follow the source artwork exactly at every zoom level.
function details(c: Ctx, kind: Kind, width: number, height: number, t: number) {
  const f = FRAMES[kind], scale = width / f[2]
  const x = (u: number) => (u - f[0]) * scale - width / 2
  const y = (v: number) => (v - f[1]) * scale - height * 0.8
  const pulse = (Math.sin(t * 2.4) + 1) / 2
  if (kind === 'power') {
    for (const [u, v] of [[153, 583], [357, 555]]) {
      plume(c, x(u), y(v), width * 0.9, t + u, true)
      bloom(c, x(u), y(v), 24, 15, '#35efff', 0.24 + pulse * 0.34)
      bloom(c, x(u), y(v), 12, 5, '#d9ffff', 0.55)
    }
  } else if (kind === 'refinery') {
    plume(c, x(862), y(515), width, t, false)
    plume(c, x(930), y(543), width * 0.7, t + 9, false)
    bloom(c, x(742), y(876), 35, 33, '#ff831b', 0.2 + pulse * 0.23)
    lamp(c, x(750), y(868), 12 + pulse * 5, '#ffa116')
  } else if (kind === 'tesla') {
    bloom(c, 0, y(630), width * 0.54, width * 0.62, '#26e6ff', 0.14 + 0.13 * pulse)
    for (const v of [610, 655, 696]) {
      const a = t * 3.2 + v * 0.1
      lamp(c, 16 * Math.cos(a), y(v) - 3 * Math.cos(a) ** 2, 7 + 4 * pulse, '#43eaff')
    }
    if (t % 2.5 < 0.16) {
      arc(c, {x: -13, y: y(587)}, {x: 13, y: y(638)}, Math.floor(t * 27), 0.47)
      arc(c, {x: 13, y: y(638)}, {x: -14, y: y(686)}, Math.floor(t * 24), 0.39)
    }
  } else if (kind === 'hq') {
    pennant(c, { x: x(140), y: y(51) }, width * 0.135, t)
    lamp(c, x(274), y(16), 3 + 12 * pulse ** 5, '#ff631a')
    lamp(c, x(136), y(44), 4 + 8 * pulse ** 5, '#ff7f15')
    for (const u of [132, 257]) lamp(c, x(u), y(347), 6 + 3 * pulse, '#ff9218')
    bloom(c, x(256), y(146), 19, 6, '#52eaff', 0.19 + pulse * 0.22)
  } else if (kind === 'cannon') {
    lamp(c, x(933), y(50), 3 + 7 * pulse ** 5, '#ff7017')
  } else if (kind === 'missile') {
    lamp(c, x(1159), y(312), 4 + 4 * pulse, '#ff8e1d')
  }
}

function structure(c: Ctx, art: Art, shadows: Shadows, p: Point, kind: Kind,
  t: number, flip: boolean, active: boolean, ghost = false) {
  const frame = FRAMES[kind], w = WIDTH[kind], h = frame[3] * w / frame[2]
  c.save()
  c.translate(p.x, p.y)
  if (active) {
    c.beginPath()
    c.ellipse(0, 0, w * 0.62, w * 0.33, 0, 0, tau)
    c.fillStyle = '#ffda522a'
    c.fill()
    c.lineWidth = 5
    c.strokeStyle = '#41301c88'
    c.stroke()
    c.strokeStyle = '#ffe174'
    c.lineWidth = 2.5
    c.stroke()
  }
  shadows.draw(c, art.structures, frame, w, h, false)
  if (ghost) c.globalAlpha = 0.76
  if (flip) c.scale(-1, 1)
  c.drawImage(art.structures, ...frame, -w / 2, -h * 0.8, w, h)
  if (!ghost) details(c, kind, w, h, t)
  c.restore()
}

// The front rail occludes the bottom of vehicles crossing the bridge.
function bridgeRail(c: Ctx, image: HTMLImageElement) {
  c.save()
  polygon(c, 77, 413, 109, 373, 304, 395, 344, 435, 340, 443, 78, 422)
  c.clip()
  c.drawImage(image, 75, 372, 271, 74, 75, 372, 271, 74)
  c.restore()
}

type Actor = { y: number; site: number; building: Building } | { y: number; enemy: Enemy }

export class Battlefield {
  private art: Art
  private shadows = new Shadows()
  private effects = new Effects()
  private facingRight = new Set<number>()

  constructor(art: Art) {
    this.art = art
  }

  draw(c: Ctx, game: Mission, view: View, events: GameEvent[]) {
    const { time, selected, hover, placing, targeting, pointer } = view
    const level = game.buildings[0]!.level
    const active = game.phase === 'combat'
    this.effects.update(events, time)
    for (const e of events) {
      if (e.type === 'shot' && (e.kind === 'cannon' || e.kind === 'missile')) {
        if (e.targets[0]?.x > SITES[e.site].x) this.facingRight.add(e.site)
        else this.facingRight.delete(e.site)
      } else if (e.type === 'sell') this.facingRight.delete(e.site)
    }
    c.save()
    c.drawImage(this.art.valley, 0, 0)
    atmosphere(c, time)
    this.effects.ground(c, time)
    if (game.phase === 'prep') routeArrows(c, time)

    const focus = selected === -1 ? hover : selected
    const preview = placing && SITES[hover]?.level <= level && !game.buildings[hover]
    if (preview) disk(c, SITES[hover], stats(placing, 1).range, time)
    else if (!targeting && !placing && focus >= 0) {
      const b = game.buildings[focus]
      if (b) disk(c, SITES[focus], stats(b.kind, b.level).range, time)
    }
    const actors: Actor[] = []
    SITES.forEach((p, site) => {
      if (p.level > level) return
      const b = game.buildings[site]
      if (b) actors.push({ y: p.y, building: b, site })
      else if (preview && site === hover) structure(c, this.art, this.shadows, p, placing, time, false, true, true)
    })
    for (const enemy of game.enemies) actors.push({ y: enemy.y, enemy })
    actors.sort((a, b) => a.y - b.y)
    for (const a of actors) {
      if ('enemy' in a) vehicle(c, this.art, this.shadows, a.enemy, active, time)
      else {
        const { site, building } = a
        structure(c, this.art, this.shadows, SITES[site], building.kind, time,
          this.facingRight.has(site), !targeting && !placing && focus === site)
        rank(c, SITES[site], building.level, WIDTH[building.kind])
      }
    }
    bridgeRail(c, this.art.valley)
    motes(c, time)
    // Keep controls legible over smoke and dust from the surrounding base.
    if (!targeting) SITES.forEach((p, site) => {
      if (p.level <= level && !game.buildings[site] && !(preview && site === hover)) {
        pad(c, p, selected === site || hover === site, !!placing, time)
      }
    })
    for (const e of game.enemies) lifeBar(c, e)
    hqHealth(c, SITES[0], game.hp, level)
    this.effects.draw(c, time)
    if (targeting && pointer) {
      disk(c, pointer, STRIKE_RADIUS, time, true)
      reticle(c, pointer)
    }
    c.restore()
  }
}

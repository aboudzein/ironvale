import { ORE, START, SUPPLIES, WORLD, type Mission, type Point } from '../../game/index.ts'

const MAP_W = 448,
  MAP_H = 240

function mapPoint(p: Point) {
  return { x: (p.x * MAP_W) / WORLD.width, y: (p.y * MAP_H) / WORLD.height }
}

export class Minimap {
  private baseMap = document.createElement('canvas')

  constructor(terrain: HTMLCanvasElement) {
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

  draw(
    c: CanvasRenderingContext2D,
    game: Mission,
    selected: number,
    topLeft: Point,
    bottomRight: Point,
    elapsed: number,
  ) {
    c.save()
    c.scale(c.canvas.width / MAP_W, c.canvas.height / MAP_H)
    c.drawImage(this.baseMap, 0, 0)
    const a = mapPoint(topLeft)
    const b = mapPoint(bottomRight)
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
      c.globalAlpha = 0.83 + 0.17 * Math.sin(elapsed * 5)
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

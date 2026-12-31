import type { Camera } from '../render/index.ts'
import { WORLD, type Point } from '../../game/index.ts'

type Contact = Point & { time: number; dragged: boolean; vx: number; vy: number }
type Actions = {
  tap: (at: Point, repeat: boolean, pointerType: string) => void
  alternate: (at: Point) => void
  paused: () => boolean
}

// Pointer coordinates stay in screen space. Convert back to world space every
// frame so a stationary cursor tracks the map during keyboard pan and zoom.
export function bindMovement(
  field: HTMLCanvasElement,
  mini: HTMLCanvasElement,
  camera: Camera,
  actions: Actions,
  signal: AbortSignal,
) {
  const contacts = new Map<number, Contact>()
  const held = new Set<string>()
  const keys = ['a', 'd', 'w', 's', 'arrowup', 'arrowdown', 'arrowleft', 'arrowright']
  let cursor: Point | null = null
  let edge: Point = { x: 0, y: 0 }
  const reset = () => {
    cursor = null
    edge = { x: 0, y: 0 }
    contacts.clear()
    held.clear()
  }
  window.addEventListener('blur', reset, { signal })
  window.addEventListener(
    'keydown',
    (e) => {
      const key = e.key.toLowerCase()
      if (!keys.includes(key) || e.metaKey || e.ctrlKey || e.altKey || actions.paused()) return
      e.preventDefault()
      held.add(key)
    },
    { signal },
  )
  window.addEventListener('keyup', (e) => held.delete(e.key.toLowerCase()), { signal })
  const local = (e: MouseEvent) => {
    const r = field.getBoundingClientRect()
    return { x: e.clientX - r.left, y: e.clientY - r.top }
  }
  const world = (p: Point) => camera.world(p.x, p.y)
  const center = (a: Point, b: Point) => ({ x: (a.x + b.x) * 0.5, y: (a.y + b.y) * 0.5 })
  const span = (a: Point, b: Point) => Math.max(10, Math.hypot(a.x - b.x, a.y - b.y))

  field.onpointerdown = (e) => {
    if (actions.paused() || contacts.size >= 2 || e.button === 2) return
    const p = local(e)
    camera.pan(0, 0)
    const dragged = contacts.size > 0 || e.button === 1
    if (dragged)
      contacts.forEach((t) => {
        t.dragged = true
      })
    contacts.set(e.pointerId, { ...p, time: e.timeStamp, dragged, vx: 0, vy: 0 })
    field.setPointerCapture(e.pointerId)
    cursor = dragged ? null : p
    edge = { x: 0, y: 0 }
  }
  field.onpointermove = (e) => {
    const p = local(e)
    const from = contacts.get(e.pointerId)
    if (!from) {
      if (e.pointerType !== 'mouse') return
      cursor = p
      const w = field.clientWidth
      const h = field.clientHeight
      // Use the outermost edge so the HUD and on-map controls remain clickable.
      edge = {
        x: p.x < 9 ? -1 : p.x > w - 9 ? 1 : 0,
        y: p.y < camera.bounds().top + 9 ? -1 : p.y > h - 9 ? 1 : 0,
      }
      return
    }
    const dx = p.x - from.x,
      dy = p.y - from.y
    if (!from.dragged && Math.hypot(dx, dy) < (e.pointerType === 'touch' ? 8 : 4)) return
    cursor = null
    if (contacts.size === 2) {
      const other = [...contacts.values()].find((t) => t !== from)!
      const before = center(from, other)
      const after = center(p, other)
      camera.pan(after.x - before.x, after.y - before.y)
      camera.pinch(span(p, other) / span(from, other), world(after))
      from.vx = from.vy = other.vx = other.vy = 0
    } else {
      camera.pan(dx, dy)
      const elapsed = Math.max(5, e.timeStamp - from.time) / 1000
      const k = 1 - Math.exp(-elapsed * 35)
      from.vx += (dx / elapsed - from.vx) * k
      from.vy += (dy / elapsed - from.vy) * k
    }
    Object.assign(from, p, { dragged: true, time: e.timeStamp })
  }
  field.onpointerup = (e) => {
    const from = contacts.get(e.pointerId)
    if (!from) return
    contacts.delete(e.pointerId)
    const p = local(e)
    cursor = e.pointerType === 'mouse' ? p : null
    if (actions.paused()) return
    if (!from.dragged) actions.tap(world(p), e.shiftKey, e.pointerType)
    else if (!contacts.size && e.timeStamp - from.time < 65) camera.endPan(from.vx, from.vy)
  }
  field.onpointercancel = reset
  field.onlostpointercapture = (e) => contacts.delete(e.pointerId)
  field.onpointerleave = () => {
    cursor = null
    edge = { x: 0, y: 0 }
  }
  field.oncontextmenu = (e) => {
    e.preventDefault()
    if (!actions.paused()) actions.alternate(world(local(e)))
  }
  field.onwheel = (e) => {
    e.preventDefault()
    cursor = local(e)
    camera.scale(Math.exp(-e.deltaY * (e.deltaMode === 1 ? 0.045 : 0.00165)), world(cursor))
  }
  const focusMap = (e: PointerEvent) => {
    const r = mini.getBoundingClientRect()
    camera.focus({
      x: ((e.clientX - r.left) * WORLD.width) / r.width,
      y: ((e.clientY - r.top) * WORLD.height) / r.height,
    })
  }
  mini.onpointerdown = (e) => {
    if (e.button !== 0) return
    mini.setPointerCapture(e.pointerId)
    focusMap(e)
  }
  mini.onpointermove = (e) => {
    if (mini.hasPointerCapture(e.pointerId)) focusMap(e)
  }
  mini.oncontextmenu = (e) => {
    e.preventDefault()
    const r = mini.getBoundingClientRect()
    actions.alternate({
      x: ((e.clientX - r.left) * WORLD.width) / r.width,
      y: ((e.clientY - r.top) * WORLD.height) / r.height,
    })
  }

  signal.addEventListener(
    'abort',
    () => {
      reset()
      field.onpointerdown = field.onpointermove = field.onpointerup = field.onpointercancel = null
      field.onlostpointercapture = field.onpointerleave = field.oncontextmenu = field.onwheel = null
      mini.onpointerdown = mini.onpointermove = mini.oncontextmenu = null
    },
    { once: true },
  )

  const pressed = (a: string, b: string) => Number(held.has(a) || held.has(b))
  return (dt: number) => {
    if (actions.paused()) {
      reset()
      return null
    }
    const x = pressed('d', 'arrowright') - pressed('a', 'arrowleft')
    const y = pressed('s', 'arrowdown') - pressed('w', 'arrowup')
    camera.update(dt, x || y ? { x, y } : edge)
    if (contacts.size && !cursor) field.style.cursor = 'grabbing'
    return cursor ? world(cursor) : null
  }
}

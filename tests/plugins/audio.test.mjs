import test from 'node:test'
import assert from 'node:assert/strict'
import { createKernel } from '../../src/kernel/index.ts'
import { audio } from '../../src/plugins/audio/index.ts'

test('sound waits for a gesture and tolerates restricted audio without a DOM', (t) => {
  let attempts = 0
  const original = Object.getOwnPropertyDescriptor(globalThis, 'AudioContext')
  globalThis.AudioContext = class {
    constructor() {
      attempts++
      throw new Error('Audio unavailable')
    }
  }
  t.after(() => {
    if (original) Object.defineProperty(globalThis, 'AudioContext', original)
    else delete globalThis.AudioContext
  })

  const engine = createKernel([audio])
  engine.emit('cue', 'select')
  engine.emit('gameEvents', [{ type: 'wave' }])
  assert.equal(attempts, 0)
  engine.emit('gesture', undefined)
  assert.equal(attempts, 1)
  engine.emit('suspend', true)
  engine.emit('cue', 'error')
  engine.dispose()
})

test('each installation owns its mute button, shortcut and cleanup', () => {
  const children = ['speed', 'pause']
  const toolbar = {
    lastElementChild: 'pause',
    ownerDocument: {
      createElement: () => Object.assign(new EventTarget(), {
        setAttribute(name, value) { this[name] = value },
        remove() { children.splice(children.indexOf(this), 1) },
      }),
    },
    insertBefore(button, before) { children.splice(children.indexOf(before), 0, button) },
  }
  const mount = { toolbar, icon: (name) => name }
  const engine = createKernel([audio])
  engine.emit('mount', mount)
  const button = children[1]
  assert.equal(button.id, 'sound')
  assert.equal(button.innerHTML, 'audio')
  button.dispatchEvent(new Event('click'))
  assert.equal(button.innerHTML, 'mute')
  assert.equal(button['aria-label'], 'Enable sound')
  engine.emit('shortcut', 'm')
  assert.equal(button.innerHTML, 'audio')
  engine.emit('shortcut', 'm')
  engine.emit('mount', mount)
  assert.equal(children.length, 3)
  assert.equal(children[1].innerHTML, 'mute')
  engine.dispose()
  assert.deepEqual(children, ['speed', 'pause'])

  const second = createKernel([audio])
  second.emit('mount', mount)
  assert.equal(children[1].innerHTML, 'audio')
  second.dispose()
})

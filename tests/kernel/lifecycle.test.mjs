import test from 'node:test'
import assert from 'node:assert/strict'
import { createKernel } from '../../src/kernel/index.ts'

test('booting with no plugins leaves an operational host', () => {
  const kernel = createKernel([])
  const payload = { game: null }
  kernel.emit('restore', payload)
  assert.equal(payload.game, null)
  kernel.dispose()
})

test('duplicate or empty IDs fail before any install side effects', () => {
  let installs = 0
  const plugin = {
    id: 'map',
    install() {
      installs++
    },
  }
  assert.throws(() => createKernel([plugin, plugin]), /duplicate/)
  assert.throws(() => createKernel([plugin, { ...plugin, id: ' ' }]), /Invalid/)
  assert.equal(installs, 0)
})

test('hooks run in order with isolated instances and reverse teardown exactly once', () => {
  const trace = []
  const plugin = (id) => ({
    id,
    install({ on }) {
      let i = 0
      on('step', (v) => trace.push([id, ++i, v]))
      return () => trace.push(['dispose', id])
    },
  })
  const plugins = [plugin('one'), plugin('two')]
  const a = createKernel(plugins),
    b = createKernel(plugins)
  a.emit('step', 3)
  b.emit('step', 4)
  a.dispose()
  a.dispose()
  a.emit('step', 5)
  b.emit('step', 6)
  b.dispose()
  assert.deepEqual(trace, [
    ['one', 1, 3],
    ['two', 1, 3],
    ['one', 1, 4],
    ['two', 1, 4],
    ['dispose', 'two'],
    ['dispose', 'one'],
    ['one', 2, 6],
    ['two', 2, 6],
    ['dispose', 'two'],
    ['dispose', 'one'],
  ])
})

test('a failed plugin is disabled while healthy listeners keep receiving frames', () => {
  const trace = []
  const failure = {
    id: 'fault',
    install({ on }) {
      on('frame', () => {
        throw Error('failed')
      })
      on('frame', () => trace.push('unexpected'))
      return () => trace.push('cleanup')
    },
  }
  const aborted = {
    id: 'aborted',
    install({ on }) {
      on('frame', () => trace.push('unexpected'))
      throw Error('setup')
    },
  }
  const good = {
    id: 'good',
    install({ on }) {
      on('frame', (v) => trace.push(v))
    },
  }
  const kernel = createKernel([failure, aborted, good], (id, error) => trace.push([id, error.message]))
  kernel.emit('frame', 1)
  kernel.emit('frame', 2)
  kernel.dispose()
  assert.deepEqual(trace, [['aborted', 'setup'], 'cleanup', ['fault', 'failed'], 1, 2])
})

test('strict hosts roll back startup and still run all cleanup after a teardown error', () => {
  const trace = []
  const first = {
    id: 'first',
    install() {
      return () => trace.push('released')
    },
  }
  assert.throws(
    () =>
      createKernel([
        first,
        {
          id: 'broken',
          install() {
            throw Error('setup')
          },
        },
      ]),
    /setup/,
  )
  const kernel = createKernel([
    first,
    {
      id: 'last',
      install() {
        return () => {
          throw Error('close')
        }
      },
    },
  ])
  assert.throws(() => kernel.dispose(), AggregateError)
  kernel.dispose()
  assert.deepEqual(trace, ['released', 'released'])
})

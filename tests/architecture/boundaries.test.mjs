import assert from 'node:assert/strict'
import { readFileSync, readdirSync } from 'node:fs'
import { posix as path } from 'node:path'
import test from 'node:test'
import { SyntaxKind as Kind } from 'typescript/ast'
import { API } from 'typescript/sync'

// Inspect the source AST, including type-only edges erased by the bundler.
function dependencies(parser, file, source) {
  const lease = parser.createSourceFile(file, source)
  const names = new Set()
  function visit(node) {
    let specifier
    if (node.kind === Kind.ImportDeclaration || node.kind === Kind.ExportDeclaration)
      specifier = node.moduleSpecifier
    if (node.kind === Kind.ImportType) specifier = node.argument.literal
    if (node.kind === Kind.ExternalModuleReference) specifier = node.expression
    if (
      node.kind === Kind.CallExpression &&
      (node.expression.kind === Kind.ImportKeyword || node.expression.text === 'require')
    ) {
      specifier = node.arguments[0]
      assert.equal(specifier?.kind, Kind.StringLiteral, file + ' must use a literal import path')
    }
    if (specifier) names.add(specifier.text)
    node.forEachChild(visit)
  }
  try {
    visit(lease.sourceFile)
  } finally {
    lease.dispose()
  }
  return names
}

function owner(file) {
  if (file.startsWith('native/assets/')) return 'assets'
  const [root, layer, name] = file.split('/')
  if (root !== 'src') return root
  return layer === 'plugins' ? 'plugins/' + name : layer
}

const allowed = {
  kernel: [],
  game: [],
  contracts: ['kernel', 'game'],
  client: ['game', 'contracts', 'assets'],
  app: ['client', 'kernel', 'contracts'],
  plugins: ['game', 'contracts', 'assets'],
}

function validate(from, to) {
  const a = owner(from),
    b = owner(to)
  const layer = a.split('/')[0]
  const edge = from + ' → ' + to
  assert.ok(Object.hasOwn(allowed, layer), 'Unknown source layer in ' + edge)
  if (a === b) {
    if (a === 'game') {
      const tier = (file) => {
        const folder = file.split('/')[2]
        return {
          'model.ts': 0,
          content: 1,
          world: 2,
          systems: 3,
          'game.ts': 4,
          'checkpoint.ts': 5,
          'index.ts': 6,
        }[folder]
      }
      assert.ok(tier(from) >= tier(to), 'Upward game dependency ' + edge)
      if (!from.startsWith('src/game/content/') && to.startsWith('src/game/content/'))
        assert.equal(
          to,
          'src/game/content/index.ts',
          'Select the mission through content/index.ts in ' + edge,
        )
    }
    if (a === 'client' && !from.startsWith('src/client/render/') && to.startsWith('src/client/render/'))
      assert.equal(to, 'src/client/render/index.ts', 'Private renderer import ' + edge)
    return
  }
  const registration = from === 'src/app/main.ts' && b.startsWith('plugins/')
  assert.ok(registration || allowed[layer].includes(b), 'Disallowed dependency ' + edge)
  if (b !== 'assets') assert.equal(to, 'src/' + b + '/index.ts', 'Use the public module entry in ' + edge)
}

function checkCycles(graph) {
  const visited = new Set(),
    stack = new Set()
  function visit(file) {
    if (stack.has(file)) assert.fail('Cycle ' + [...stack, file].join(' → '))
    if (visited.has(file)) return
    stack.add(file)
    for (const next of graph.get(file) ?? []) visit(next)
    stack.delete(file)
    visited.add(file)
  }
  for (const file of graph.keys()) visit(file)
}

test('all source modules obey the dependency graph and use public entry points', () => {
  const parser = new API()
  const graph = new Map()
  try {
    const files = readdirSync('src', { recursive: true }).filter((name) => name.endsWith('.ts'))
    for (const name of files) {
      const file = 'src/' + name.replaceAll('\\', '/')
      const edges = new Set()
      graph.set(file, edges)
      assert.ok(Object.hasOwn(allowed, file.split('/')[1]), 'Unowned module ' + file)
      for (const specifier of dependencies(parser, file, readFileSync(file, 'utf8'))) {
        assert.ok(specifier.startsWith('.'), 'Unreviewed package dependency in ' + file + ' → ' + specifier)
        const target = path.join(path.dirname(file), specifier)
        validate(file, target)
        edges.add(target)
      }
    }
    checkCycles(graph)
  } finally {
    parser.close()
  }
})

test('boundary checks catch type-only links, re-exports, deep imports, cycles and plugin siblings', () => {
  const parser = new API()
  try {
    const imports = dependencies(
      parser,
      'probe.ts',
      `
      import type { Game } from '../game/index.ts'
      export * from '../kernel/index.ts'
      type Example = import('./types.ts').Example
      const load = () => import('./optional.ts')
      // import './comment.ts'
    `,
    )
    assert.deepEqual(
      [...imports],
      ['../game/index.ts', '../kernel/index.ts', './types.ts', './optional.ts'],
    )
    assert.throws(() => dependencies(parser, 'probe.ts', 'import(name)'), /literal import/)
  } finally {
    parser.close()
  }
  for (const edge of [
    ['src/kernel/index.ts', 'src/game/index.ts'],
    ['src/game/content/twin-lakes.ts', 'src/game/systems/combat.ts'],
    ['src/game/model.ts', 'src/client/index.ts'],
    ['src/client/index.ts', 'src/game/movement.ts'],
    ['src/client/index.ts', 'src/plugins/audio/index.ts'],
    ['src/plugins/audio/index.ts', 'src/plugins/threats/index.ts'],
    ['src/app/start.ts', 'src/plugins/checkpoints/index.ts'],
  ])
    assert.throws(() => validate(...edge), /dependency|public module/)
  assert.throws(
    () =>
      checkCycles(
        new Map([
          ['a', ['b']],
          ['b', ['a']],
        ]),
      ),
    /Cycle/,
  )
})

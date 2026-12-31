import { build } from 'esbuild'
import { readFile, mkdir, writeFile } from 'node:fs/promises'

const common = { bundle: true, write: false, minify: true, legalComments: 'none' }
const [js, css, template, license, fontLicense] = await Promise.all([
  build({ ...common, entryPoints: ['src/main.ts'], target: 'es2022', loader: { '.webp': 'dataurl' } }),
  build({ ...common, entryPoints: ['src/interface.css'], loader: { '.woff2': 'dataurl' } }),
  ...['src/index.html', 'LICENSE', 'assets/Barlow-OFL.txt'].map((path) => readFile(path, 'utf8')),
])
const page = template
  .replace('<!-- styles -->', () => '<style>' + css.outputFiles[0].text + '</style>')
  .replace('<!-- game -->', () => '<script>' + js.outputFiles[0].text + '</script>')
  .replace(
    '<!-- notices -->',
    () => '<!--\n' + [license, fontLicense].join('\n').replace(/--+/g, '—') + '\n-->',
  )
await mkdir('dist', { recursive: true })
await writeFile('dist/ironvale.html', page)
console.log('Ready to play offline in dist/ironvale.html')

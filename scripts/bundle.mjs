import { build } from 'esbuild'
import { readFile } from 'node:fs/promises'

// CSS follows static imports so a removed plugin takes its styles with it.
export async function bundle(core = false) {
  const [result, template, license, fontLicense] = await Promise.all([
    build({
      entryPoints: [core ? 'src/app/core.ts' : 'src/app/main.ts'],
      bundle: true,
      outfile: 'ironvale.js',
      write: false,
      metafile: true,
      minify: true,
      legalComments: 'none',
      target: 'es2022',
      loader: { '.webp': 'dataurl', '.woff2': 'dataurl' },
    }),
    ...['src/client/ui/shell.html', 'LICENSE', 'assets/Barlow-OFL.txt'].map((path) =>
      readFile(path, 'utf8'),
    ),
  ])
  const output = (ext) => result.outputFiles.find((item) => item.path.endsWith(ext)).text
  const page = template
    .replace('<!-- styles -->', () => '<style>' + output('.css') + '</style>')
    .replace('<!-- game -->', () => '<script>' + output('.js') + '</script>')
    .replace(
      '<!-- notices -->',
      () => '<!--\n' + [license, fontLicense].join('\n').replace(/--+/g, '—') + '\n-->',
    )
  return { page, inputs: Object.keys(result.metafile.inputs) }
}

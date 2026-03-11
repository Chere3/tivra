import { mkdir, readdir, readFile, rm, writeFile } from 'node:fs/promises'
import path from 'node:path'
import { fileURLToPath } from 'node:url'
import { stripTypeScriptTypes } from 'node:module'

const __filename = fileURLToPath(import.meta.url)
const __dirname = path.dirname(__filename)
const packageRoot = path.resolve(__dirname, '..')
const srcRoot = path.join(packageRoot, 'src')
const distRoot = path.join(packageRoot, 'dist')

async function listSourceFiles(dir) {
  const entries = await readdir(dir, { withFileTypes: true })
  const files = await Promise.all(
    entries.map(async entry => {
      const fullPath = path.join(dir, entry.name)
      if (entry.isDirectory()) {
        return listSourceFiles(fullPath)
      }

      if (!entry.isFile() || !entry.name.endsWith('.ts') || entry.name.endsWith('.d.ts')) {
        return []
      }

      return [fullPath]
    }),
  )

  return files.flat()
}

async function build() {
  await rm(distRoot, { recursive: true, force: true })
  await mkdir(distRoot, { recursive: true })

  const files = await listSourceFiles(srcRoot)

  await Promise.all(
    files.map(async sourcePath => {
      const relativePath = path.relative(srcRoot, sourcePath)
      const outputPath = path.join(distRoot, relativePath.replace(/\.ts$/, '.js'))
      const outputDir = path.dirname(outputPath)
      const source = await readFile(sourcePath, 'utf8')
      const transformed = stripTypeScriptTypes(source, {
        mode: 'strip',
        sourceUrl: path.relative(packageRoot, sourcePath),
      })

      await mkdir(outputDir, { recursive: true })
      await writeFile(outputPath, transformed)
    }),
  )
}

await build()

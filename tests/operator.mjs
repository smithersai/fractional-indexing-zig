import assert from 'node:assert/strict'
import { readFileSync, writeFileSync } from 'node:fs'
import { registerHooks } from 'node:module'
import { mode, bounds } from './adapter.mjs'

const read = name => JSON.parse(readFileSync(name + '.json'))
const save = (name, value) => writeFileSync(name + '.json', JSON.stringify(value))
registerHooks({
  resolve(specifier, context, next) {
    if (specifier === 'fractional-indexing' && context.parentURL?.includes('/@tanstack/db-ivm/')) {
      return { shortCircuit: true, url: new URL('./adapter.mjs', import.meta.url).href }
    }
    return next(specifier, context)
  },
})

const { D2, topKWithFractionalIndex, output, MultiSet } = await import('@tanstack/db-ivm')
const log = []
const item = n => ['row-' + n, { rank: n }]

function exercise(limit, offset) {
  const graph = new D2()
  const input = graph.newInput()
  const current = new Map()
  const baseline = new Map()
  const raw = []

  input.pipe(
    topKWithFractionalIndex((a, b) => a.rank - b.rank, { limit, offset }),
    output(data => {
      const events = data.getInner()
      raw.push(structuredClone(events))
      for (const [[key, [value, order]], sign] of events) {
        assert.equal(Math.abs(sign), 1)
        if (sign === 1) current.set(key, { key, rank: value.rank, order })
        else current.delete(key)
      }
    }),
  )
  graph.finalize()

  function apply(changes) {
    for (const [[key, value], sign] of changes) {
      if (sign === 1) baseline.set(key, value)
      else baseline.delete(key)
    }
    raw.length = 0
    input.sendData(new MultiSet(changes))
    graph.run()

    if (mode === 'mutant') {
      assert.equal(bounds.length, 1)
      assert.notDeepEqual(raw, read('log')[0].raw)
      console.log('PASS detected a changed key in the first emission')
      process.exit(0)
    }

    // Independently sort the input, then compare the window with the
    // rows reconstructed from signed output events and fractional keys.
    const state = [...current.values()].sort((a, b) => a.order < b.order ? -1 : a.order > b.order ? 1 : 0)
    const expected = [...baseline].sort((a, b) => a[1].rank - b[1].rank).slice(offset, offset + limit)
    assert.deepEqual(state.map(row => [row.key, row.rank]), expected.map(([k, v]) => [k, v.rank]))
    assert.equal(new Set(state.map(row => row.order)).size, state.length)
    log.push({ raw: structuredClone(raw), state })
  }

  // Permute, delete, reinsert, update in place and drain.
  for (let i = 0; i < 131; i++) apply([[item((i * 53) % 131), 1]])
  for (let i = 0; i < 131; i += 2) apply([[item(i), -1]])
  for (let i = 130; i >= 0; i -= 2) apply([[item(i), 1]])
  for (let i = 1; i < 130; i += 3) apply([[item(i), -1], [['row-' + i, { rank: i - 200 }], 1]])
  for (const [key, value] of [...baseline].sort((a, b) => Number(a[0].slice(4)) - Number(b[0].slice(4)))) {
    apply([[[key, value], -1]])
  }
  assert.equal(current.size, 0)
}

for (const [limit, offset] of [[3, 0], [9, 2], [12, 0], [64, 5], [256, 0]]) exercise(limit, offset)
assert.equal(bounds.length, 1200)
assert.equal(log.length, 2185)
const count = log.flatMap(step => step.raw).reduce((n, events) => n + events.length, 0)
assert.equal(count, 1842)
if (mode === 'record') {
  save('bounds', bounds)
  save('log', log)
} else {
  assert.equal(mode, 'replay')
  assert.equal(read('answers').length, bounds.length)
  assert.deepEqual(log, read('log'))
}
console.log(mode, log.length, 'changes', bounds.length, 'calls', count, 'emissions checked')

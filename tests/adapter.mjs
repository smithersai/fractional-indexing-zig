// Redirect only the operator's import. Every run gets its own process.
import { generateKeyBetween as reference } from 'fractional-indexing'
import { readFileSync } from 'node:fs'
import assert from 'node:assert/strict'

export const bounds = []
export const mode = process.argv[2]
const read = name => JSON.parse(readFileSync(name + '.json'))
const results = mode === 'replay' ? read('answers') : []
const expected = mode === 'replay' ? read('bounds') : []

export function generateKeyBetween(a, b) {
  const index = bounds.length
  const args = { a: a ?? null, b: b ?? null }
  bounds.push(args)
  if (mode === 'record') return reference(a, b)
  if (mode === 'mutant') return 'b00'
  assert.deepEqual(args, expected[index])
  assert(index < results.length)
  return results[index]
}

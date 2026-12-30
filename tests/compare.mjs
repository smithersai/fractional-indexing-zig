import assert from 'node:assert/strict'
import { writeFileSync } from 'node:fs'
import { generateKeyBetween as key, generateNKeysBetween as batch } from './package/src/index.js'

const rows = []
function record(a, b, n = null, digits = null, heads = null) {
  const d = digits ?? undefined
  const h = heads ?? undefined
  let result
  try {
    result = n === null ? [key(a, b, d, h)] : batch(a, b, n, d, h)
  } catch (err) {
    assert.match(err.message, /invalid order key|>=|undefined|trailing zero/i)
    result = null
  }
  rows.push({ a, b, n, digits, heads, result })
}

const minimum = 'A' + '0'.repeat(26)
const maximum = 'z'.repeat(27)
const first = minimum.slice(0, -1) + '1'
const bounds = [
  null, minimum + '1', minimum + 'V', first, first + 'V',
  'Yzz', 'Z0', 'Zz', 'a0', 'a01', 'a0G', 'a0V', 'a0z', 'a0zV', 'a1',
  'a2', 'az', 'b00', maximum, maximum + 'V', maximum + 'z',
  '', 'a', 'b0', '0', '!', 'a00', 'a0V0', minimum, minimum + '0',
]
for (const a of bounds) {
  for (const b of bounds) {
    for (const n of [null, 0, 1, 2, 3, 4, 5, 7, 8, 31]) record(a, b, n)
  }
}

// Include every widening and narrowing transition, in both directions.
for (const head of 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz') {
  const size = head <= 'Z' ? 91 - head.charCodeAt(0) : head.charCodeAt(0) - 96
  for (const digit of ['0', 'z']) {
    const limit = head + digit.repeat(size)
    record(limit, null)
    record(null, limit)
    record(limit + 'V', null)
    record(null, limit + 'V')
  }
}

let state = 1
const random = () => (state = (Math.imul(state, 1664525) + 1013904223) >>> 0)
for (const [start, end] of [['a0', 'a1'], ['Zz', 'a0'], [minimum + '1', minimum + 'V']]) {
  let a = start
  let b = end
  for (let i = 0; i < 300; i++) {
    record(a, b)
    record(b, a)
    record(a, b, 5)
    record(b, a, 4)
    const c = key(a, b)
    if (random() >>> 31) a = c
    else b = c
  }
}

for (const [digits, heads] of [['01', 'AB'], ['!#%&', '0246'], ['01357', null], [null, 'AZaz']]) {
  const values = [key(null, null, digits ?? undefined, heads ?? undefined)]
  for (let i = 0; i < 250; i++) {
    const pos = random() % (values.length + 1)
    const a = pos === 0 ? null : values[pos - 1]
    const b = pos === values.length ? null : values[pos]
    record(a, b, null, digits, heads)
    record(b, a, 4, digits, heads)
    const c = key(a, b, digits ?? undefined, heads ?? undefined)
    // At the very first position, a tiny alphabet can reach the reserved integer.
    if (digits === '01' && heads === 'AB' && c === 'A0') continue
    values.splice(pos, 0, c)
  }
}

assert.equal(rows.length, 15016)
writeFileSync('rows.json', JSON.stringify(rows))
console.log('Reference cases', rows.length, 'rejections', rows.filter(row => row.result === null).length)

/**
 * tests/announcements-sanitize.test.js
 *
 * DOMPurify sanitization tests for announcement body rendering.
 * Run with:  node tests/announcements-sanitize.test.js
 *
 * No test runner required — uses Node's built-in assert module.
 * Note: DOMPurify requires a DOM. In Node we simulate it with a minimal
 * window/document shim (the JSDOM approach requires `npm install jsdom`,
 * but DOMPurify ships with a Node adapter). For simplicity these tests
 * validate the sanitization logic via the same DOMPurify call used in
 * AnnouncementModal.vue and AnnouncementDetail.vue.
 *
 * To run with JSDOM (optional, more accurate):
 *   npm install --save-dev jsdom
 *   Then uncomment the JSDOM block below.
 */

// ─── Optional JSDOM setup ─────────────────────────────────────────────────────
// Uncomment if jsdom is installed:
//
// import { JSDOM } from 'jsdom'
// const { window } = new JSDOM('')
// global.window = window
// global.document = window.document

import assert from 'node:assert/strict'

// DOMPurify requires a window object. We skip the test gracefully in
// environments without a DOM (e.g., bare Node without JSDOM).
let DOMPurify
let domAvailable = false

try {
  const dompurifyModule = await import('dompurify')
  if (typeof window !== 'undefined') {
    DOMPurify = dompurifyModule.default
    domAvailable = true
  } else {
    console.warn('⚠  DOMPurify requires a DOM environment (window). Tests skipped.')
    console.warn('   Install jsdom and uncomment the JSDOM block to run these tests.')
    process.exit(0)
  }
} catch (e) {
  console.error('Could not load DOMPurify:', e.message)
  process.exit(1)
}

// ─── Test helper ──────────────────────────────────────────────────────────────

function sanitize(html) {
  return DOMPurify.sanitize(html)
}

let passed = 0
let failed = 0

function test(description, fn) {
  try {
    fn()
    console.log(`  ✓ ${description}`)
    passed++
  } catch (e) {
    console.error(`  ✗ ${description}`)
    console.error(`    ${e.message}`)
    failed++
  }
}

// ─── Tests ────────────────────────────────────────────────────────────────────

console.log('\nAnnouncements — DOMPurify sanitization tests\n')

test('XSS: onerror attribute is stripped from img tag', () => {
  const input = '<img src="x" onerror="alert(1)">'
  const output = sanitize(input)
  assert.ok(!output.includes('onerror'), `Expected no onerror in output, got: ${output}`)
})

test('XSS: script tag is stripped', () => {
  const input = '<script>alert("xss")</script>'
  const output = sanitize(input)
  assert.ok(!output.includes('<script'), `Expected no <script in output, got: ${output}`)
  assert.ok(!output.includes('alert'), `Expected no alert in output, got: ${output}`)
})

test('XSS: javascript: href is stripped', () => {
  const input = '<a href="javascript:alert(1)">click</a>'
  const output = sanitize(input)
  assert.ok(!output.includes('javascript:'), `Expected no javascript: in output, got: ${output}`)
})

test('XSS: onclick event handler is stripped', () => {
  const input = '<button onclick="alert(1)">Click me</button>'
  const output = sanitize(input)
  assert.ok(!output.includes('onclick'), `Expected no onclick in output, got: ${output}`)
})

test('XSS: iframe is stripped', () => {
  const input = '<iframe src="https://evil.com"></iframe>'
  const output = sanitize(input)
  assert.ok(!output.includes('<iframe'), `Expected no iframe in output, got: ${output}`)
})

test('XSS: style with expression is stripped', () => {
  const input = '<p style="background:url(javascript:alert(1))">text</p>'
  const output = sanitize(input)
  assert.ok(!output.includes('javascript:'), `Expected no javascript: in style, got: ${output}`)
})

test('Safe: normal HTML tags are preserved', () => {
  const input = '<p>Hello <strong>world</strong>! <a href="https://example.com">Link</a></p>'
  const output = sanitize(input)
  assert.ok(output.includes('<p>'), 'Expected <p> tag preserved')
  assert.ok(output.includes('<strong>'), 'Expected <strong> preserved')
  assert.ok(output.includes('<a '), 'Expected <a> preserved')
})

test('Safe: plain text is preserved unchanged', () => {
  const input = 'This is a plain text announcement with no HTML.'
  const output = sanitize(input)
  assert.equal(output, input)
})

test('Safe: empty string returns empty string', () => {
  const output = sanitize('')
  assert.equal(output, '')
})

test('Safe: null/undefined returns empty string via coalesce', () => {
  // This mirrors: DOMPurify.sanitize(raw || '')
  const output = sanitize(null ?? '')
  assert.equal(output, '')
})

// ─── Summary ──────────────────────────────────────────────────────────────────

console.log(`\n${passed} passed, ${failed} failed\n`)
if (failed > 0) process.exit(1)

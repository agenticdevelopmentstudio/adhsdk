// putPresigned: a PUT through XMLHttpRequest with the declared content type and no credentials,
// progress from the upload's events, a rejection carrying `status` on a non-2xx, and an
// AbortError when its signal aborts. XMLHttpRequest is faked; the test drives each answer.
import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest'
import { putPresigned } from '../presigned-put'

class FakeXhr {
  static last: FakeXhr | undefined
  method = ''
  url = ''
  headers: Record<string, string> = {}
  withCredentials = true
  body: unknown
  status = 0
  aborted = false
  upload: { onprogress: ((e: ProgressEvent) => void) | null } = { onprogress: null }
  onload: (() => void) | null = null
  onerror: (() => void) | null = null
  onabort: (() => void) | null = null

  constructor() {
    FakeXhr.last = this
  }
  open(method: string, url: string) {
    this.method = method
    this.url = url
  }
  setRequestHeader(name: string, value: string) {
    this.headers[name] = value
  }
  send(body: unknown) {
    this.body = body
  }
  abort() {
    this.aborted = true
    this.onabort?.()
  }

  // The test's side: what the server and the network do.
  progress(loaded: number, total: number) {
    this.upload.onprogress?.({ loaded, total, lengthComputable: true } as ProgressEvent)
  }
  answer(status: number) {
    this.status = status
    this.onload?.()
  }
  fail() {
    this.onerror?.()
  }
}

const xhr = (): FakeXhr => {
  expect(FakeXhr.last).toBeDefined()
  return FakeXhr.last!
}

const blob = () => new Blob(['hello world'], { type: 'text/plain' })

beforeEach(() => {
  FakeXhr.last = undefined
  vi.stubGlobal('XMLHttpRequest', FakeXhr)
})

afterEach(() => {
  vi.unstubAllGlobals()
})

describe('putPresigned', () => {
  it('PUTs the body to the URL with the content type and no credentials', async () => {
    const body = blob()
    const done = putPresigned('https://store.example/obj?sig=1', body, { contentType: 'image/png' })
    const x = xhr()
    expect(x.method).toBe('PUT')
    expect(x.url).toBe('https://store.example/obj?sig=1')
    expect(x.headers['Content-Type']).toBe('image/png')
    expect(x.headers.Authorization).toBeUndefined()
    expect(x.withCredentials).toBe(false)
    expect(x.body).toBe(body)
    x.answer(200)
    await expect(done).resolves.toBeUndefined()
  })

  it('reports progress as the upload advances', async () => {
    const onProgress = vi.fn()
    const done = putPresigned('https://store.example/obj', blob(), {
      contentType: 'text/plain',
      onProgress,
    })
    xhr().progress(4, 11)
    xhr().progress(11, 11)
    xhr().answer(204)
    await done
    expect(onProgress.mock.calls).toEqual([
      [4, 11],
      [11, 11],
    ])
  })

  it('rejects with the status on a 403', async () => {
    const done = putPresigned('https://store.example/obj', blob(), { contentType: 'text/plain' })
    xhr().answer(403)
    await expect(done).rejects.toMatchObject({ status: 403 })
  })

  it('rejects with status 0 on a network error', async () => {
    const done = putPresigned('https://store.example/obj', blob(), { contentType: 'text/plain' })
    xhr().fail()
    await expect(done).rejects.toMatchObject({ status: 0 })
  })

  it('aborts the request and rejects with an AbortError when the signal aborts', async () => {
    const controller = new AbortController()
    const done = putPresigned('https://store.example/obj', blob(), {
      contentType: 'text/plain',
      signal: controller.signal,
    })
    controller.abort()
    await expect(done).rejects.toMatchObject({ name: 'AbortError' })
    expect(xhr().aborted).toBe(true)
  })

  it('rejects at once, sending nothing, when the signal has already aborted', async () => {
    const controller = new AbortController()
    controller.abort()
    await expect(
      putPresigned('https://store.example/obj', blob(), {
        contentType: 'text/plain',
        signal: controller.signal,
      }),
    ).rejects.toMatchObject({ name: 'AbortError' })
    expect(FakeXhr.last).toBeUndefined()
  })
})

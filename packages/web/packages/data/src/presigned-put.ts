// A PUT of bytes to a presigned storage URL, with upload progress (ADH Sites phase 9, the first
// caller: a site's file upload). Through `XMLHttpRequest`, because `fetch` reports no upload
// progress. The URL is the storage origin's, not the API's: no credentials and no bearer token go
// with it, only the content type the URL was signed for.

/**
 * PUT `body` to a presigned `url` with `contentType`. `onProgress(loaded, total)` follows the
 * upload. Rejects with an `Error` carrying `status` on a non-2xx answer (`status` 0 on a network
 * error), and with an `AbortError` `DOMException` when `signal` aborts, which also aborts the
 * request.
 */
export function putPresigned(
  url: string,
  body: Blob,
  opts: {
    contentType: string
    onProgress?: (loaded: number, total: number) => void
    signal?: AbortSignal
  },
): Promise<void> {
  const { contentType, onProgress, signal } = opts
  return new Promise<void>((resolve, reject) => {
    const aborted = () => new DOMException('The upload was aborted', 'AbortError')
    if (signal?.aborted) {
      reject(aborted())
      return
    }
    const failed = (status: number, message: string) =>
      Object.assign(new Error(message), { status })

    const xhr = new XMLHttpRequest()
    const onAbortSignal = () => xhr.abort()
    const settle = () => signal?.removeEventListener('abort', onAbortSignal)

    xhr.open('PUT', url)
    xhr.withCredentials = false
    xhr.setRequestHeader('Content-Type', contentType)
    if (onProgress) {
      xhr.upload.onprogress = (e: ProgressEvent) => {
        onProgress(e.loaded, e.lengthComputable ? e.total : body.size)
      }
    }
    xhr.onload = () => {
      settle()
      if (xhr.status >= 200 && xhr.status < 300) resolve()
      else reject(failed(xhr.status, `The upload failed (HTTP ${xhr.status})`))
    }
    xhr.onerror = () => {
      settle()
      reject(failed(0, 'The upload failed: the storage service could not be reached'))
    }
    xhr.onabort = () => {
      settle()
      reject(aborted())
    }
    signal?.addEventListener('abort', onAbortSignal, { once: true })
    xhr.send(body)
  })
}

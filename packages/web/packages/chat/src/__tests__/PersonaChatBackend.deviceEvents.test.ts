import { describe, expect, it } from 'vitest'

import type { InboundEvent } from '../contract/backend/InboundEvent'
import { PersonaChatBackend } from '../backends/PersonaChatBackend'

/**
 * Vector ccb-046 of the `chat/backends` recipe
 * (persona-device-events-ignored, persona-sse-comment-ignored).
 *
 * adh streams `device_tool_call` and `device_delegate` to ask the user's own
 * device to act, and writes a `: ping` comment to keep the connection open
 * while it waits. A web chat runs no device tools, so all three must pass
 * through without a transcript event, and the reply must still commit.
 */

/** A raw SSE body, so the stream can carry a comment block as well as events. */
function rawSse(chunks: string[]): ReadableStream<Uint8Array> {
  const encoder = new TextEncoder()
  return new ReadableStream({
    start(controller) {
      for (const chunk of chunks) controller.enqueue(encoder.encode(chunk))
      controller.close()
    },
  })
}

function block(event: string, data: unknown): string {
  return `event: ${event}\ndata: ${JSON.stringify(data)}\n\n`
}

function backendFor(stream: () => ReadableStream<Uint8Array>): PersonaChatBackend {
  return new PersonaChatBackend({
    personaSlug: 'aria',
    authorize: async (path) => {
      if (path.endsWith('/v1/chats')) {
        return new Response(JSON.stringify({ id: 'conv-1' }), {
          status: 200,
          headers: { 'content-type': 'application/json' },
        })
      }
      return new Response(stream(), {
        status: 200,
        headers: { 'content-type': 'text/event-stream' },
      })
    },
  })
}

describe('PersonaChatBackend device events', () => {
  it('ccb-046: device_tool_call, device_delegate and a ping comment still commit the reply', async () => {
    const backend = backendFor(() =>
      rawSse([
        block('open', {}),
        block('device_tool_call', {
          callId: 'call-1',
          name: 'calendar.read',
          arguments: '{"day":"today"}',
          requiresApproval: true,
        }),
        ': ping\n\n',
        block('token', { text: 'Hel' }),
        block('device_delegate', {
          callId: 'call-2',
          role: 'researcher',
          providerKind: 'ollama',
          model: 'llama3',
          task: 'summarise',
        }),
        block('token', { text: 'lo' }),
        block('done', {}),
      ]),
    )

    const iterator = backend.inboundEvents[Symbol.asyncIterator]()
    await backend.send('hi', [])

    const events: InboundEvent[] = []
    for (let i = 0; i < 4; i++) {
      const next = await iterator.next()
      if (next.done) break
      events.push(next.value)
    }

    expect(events.map((e) => e.kind)).toEqual([
      'draftUpdated',
      'draftUpdated',
      'messageReceived',
      'draftCleared',
    ])
    const received = events[2]
    expect(received?.kind === 'messageReceived' && received.message.text).toBe('Hello')

    // Nothing after the commit either: the turn's own cleanup adds no failure.
    backend.destroy()
    const rest: InboundEvent[] = []
    for (;;) {
      const next = await iterator.next()
      if (next.done) break
      rest.push(next.value)
    }
    const kinds = [...events, ...rest].map((e) => e.kind)
    expect(kinds).not.toContain('messageFailed')
    expect(kinds).not.toContain('transportError')
  })
})

import { describe, expect, it } from 'vitest'
import { RpcReplyError, rpcRace } from './rpc'

const A = 'https://a.example'
const B = 'https://b.example'
const json = (o: unknown) => new Response(JSON.stringify(o), { headers: { 'content-type': 'application/json' } })

// A fetch that never answers until aborted, like an RPC the visitor's network cannot reach.
const hang = (signal?: AbortSignal | null) => new Promise<Response>((_, reject) => {
  signal?.addEventListener('abort', () => reject(new DOMException('aborted', 'AbortError')))
})

// The error a promise rejects with; fails the test if it resolves.
const failure = (p: Promise<unknown>) => p.then(() => { throw new Error('expected a rejection') }, (x) => x as RpcReplyError)

type Plan = Record<string, (signal?: AbortSignal | null) => Promise<Response>>
const fake = (plan: Plan) => {
  const seen: string[] = []
  const aborted: string[] = []
  const f = ((url: string, init?: RequestInit) => {
    seen.push(url)
    init?.signal?.addEventListener('abort', () => aborted.push(url))
    return plan[url](init?.signal)
  }) as unknown as typeof fetch
  return { f, seen, aborted }
}

describe('rpcRace', () => {
  it('answers from the second RPC without waiting for the first to time out', async () => {
    const { f, seen, aborted } = fake({ [A]: hang, [B]: async () => json({ jsonrpc: '2.0', id: 1, result: '0x10' }) })
    const t0 = Date.now()
    await expect(rpcRace('eth_blockNumber', [], f, [A, B], 5_000)).resolves.toBe('0x10')
    expect(Date.now() - t0).toBeLessThan(1_000)
    expect(seen).toEqual([A, B])
    expect(aborted).toContain(A) // the loser is cancelled
  })

  it('takes the first good reply when both answer', async () => {
    const { f } = fake({
      [A]: () => new Promise((r) => setTimeout(() => r(json({ result: '0xa' })), 50)),
      [B]: async () => json({ result: '0xb' }),
    })
    await expect(rpcRace('eth_call', [], f, [A, B])).resolves.toBe('0xb')
  })

  it('skips an RPC that returns a non-revert error', async () => {
    const { f } = fake({
      [A]: async () => json({ error: { code: -32005, message: 'rate limited' } }),
      [B]: () => new Promise((r) => setTimeout(() => r(json({ result: '0xb' })), 30)),
    })
    await expect(rpcRace('eth_call', [], f, [A, B])).resolves.toBe('0xb')
  })

  it('passes a revert through with its code and data', async () => {
    const { f } = fake({
      [A]: async () => json({ error: { code: 3, message: 'execution reverted', data: '0x08c379a0' } }),
      [B]: hang,
    })
    const e = await failure(rpcRace('eth_call', [], f, [A, B], 5_000))
    expect(e).toBeInstanceOf(RpcReplyError)
    expect(e.code).toBe(3)
    expect(e.data).toBe('0x08c379a0')
  })

  it('fails after the timeout when no RPC answers', async () => {
    const { f } = fake({ [A]: hang, [B]: hang })
    await expect(rpcRace('eth_blockNumber', [], f, [A, B], 50)).rejects.toBeTruthy()
  })

  it('fails with the RPC error when every RPC refuses', async () => {
    const { f } = fake({
      [A]: async () => json({ error: { code: -32005, message: 'rate limited' } }),
      [B]: async () => { throw new TypeError('network down') },
    })
    const e = await failure(rpcRace('eth_call', [], f, [A, B]))
    expect(e).toBeInstanceOf(RpcReplyError)
    expect(e.message).toBe('rate limited')
  })
})

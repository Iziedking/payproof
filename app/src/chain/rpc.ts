// One JSON-RPC request sent to every X Layer RPC at once; the first usable reply wins and the
// others are cancelled. A visitor whose network cannot reach one RPC then waits for the other,
// not for a timeout first. Reads are safe to race: netlists are hash-checked (read.ts) and
// every other read is a plain view of chain state.
import { RPCS } from './circuits'

export const RPC_TIMEOUT_MS = 20_000

/** A JSON-RPC error reply, with the fields viem reads (code, data). */
export class RpcReplyError extends Error {
  code: number
  data?: unknown
  constructor(e: { code?: number; message?: string; data?: unknown }) {
    super(e.message ?? 'RPC error')
    this.code = typeof e.code === 'number' ? e.code : -32603
    this.data = e.data
  }
}

// A revert is the chain's answer, the same from every RPC, so it ends the race. Other errors
// (rate limits, node trouble) only rule out that RPC.
const isAnswer = (e: { code?: number; data?: unknown; message?: string }) =>
  e.code === 3 || e.data !== undefined || /revert/i.test(e.message ?? '')

export async function rpcRace(
  method: string, params: unknown[], fetchImpl: typeof fetch = fetch,
  urls: readonly string[] = RPCS, timeoutMs = RPC_TIMEOUT_MS,
): Promise<unknown> {
  const ctls = urls.map(() => new AbortController())
  const timer = setTimeout(() => ctls.forEach((c) => c.abort()), timeoutMs)
  const body = JSON.stringify({ jsonrpc: '2.0', id: 1, method, params })
  try {
    return await Promise.any(urls.map(async (url, i) => {
      const r = await fetchImpl(url, { method: 'POST', headers: { 'content-type': 'application/json' }, body, signal: ctls[i].signal })
      const j = await r.json()
      if (j && j.error) {
        const err = new RpcReplyError(j.error)
        if (isAnswer(j.error)) return { answer: err }
        throw err
      }
      if (!j || !('result' in j)) throw new Error(`${method}: no result from ${url}`)
      return { result: j.result as unknown }
    })).then((won) => {
      if ('answer' in won) throw won.answer
      return won.result
    })
  } catch (e) {
    if (e instanceof AggregateError) {
      const reply = e.errors.find((x) => x instanceof RpcReplyError)
      throw reply ?? e.errors[e.errors.length - 1] ?? new Error(`${method}: no RPC answered`)
    }
    throw e
  } finally {
    clearTimeout(timer)
    ctls.forEach((c) => c.abort())
  }
}

// Fills the "omlx" provider's model list from oMLX's /v1/models and refreshes it periodically.
// The provider itself (baseURL, apiKey, one seed model) is defined in ../opencode.json.
// Every chat model oMLX reports is cloned from that seed model, then given its own id and context size.
import { readFile } from "node:fs/promises"
import { homedir } from "node:os"

const PROVIDER = "omlx"
const CHAT_TYPES = new Set(["llm", "vlm"]) // skip embedding, reranker, audio_tts, audio_stt
const REFRESH_MS = 5 * 60 * 1000
const BASE_URL = "http://192.168.5.124:8000/v1"
const KEY_FILE = `${homedir()}/.config/opencode/omlx.key`

type RemoteModel = { id: string; model_type?: string; max_model_len?: number }

async function fetchModels(): Promise<RemoteModel[]> {
  const key = (await readFile(KEY_FILE, "utf8")).trim()
  const res = await fetch(`${BASE_URL}/models`, {
    headers: { Authorization: `Bearer ${key}` },
    signal: AbortSignal.timeout(10_000),
  })
  if (!res.ok) throw new Error(`GET ${BASE_URL}/models: HTTP ${res.status}`)
  const body = (await res.json()) as { data?: RemoteModel[] }
  return (body.data ?? [])
    .filter((m) => m.id && CHAT_TYPES.has(m.model_type ?? ""))
    .sort((a, b) => a.id.localeCompare(b.id))
}

export default {
  id: "omlx-models",
  async setup(ctx: any) {
    let remote: RemoteModel[] = []
    try {
      remote = await fetchModels()
    } catch (err) {
      console.error("[omlx-models] initial fetch failed, keeping configured models:", err)
    }

    const registration = await ctx.model.transform((editor: any) => {
      if (remote.length === 0) return
      const existing = editor.list(PROVIDER)
      const seed = existing[0]
      if (!seed) return
      const template = structuredClone(seed)
      const wanted = new Set(remote.map((m) => m.id))

      for (const m of remote) {
        editor.update(PROVIDER, m.id, (draft: any) => {
          Object.assign(draft, structuredClone(template), {
            id: m.id,
            modelID: m.id,
            name: m.id,
            enabled: true,
          })
          draft.capabilities = {
            ...template.capabilities,
            tools: true,
            input: m.model_type === "vlm" ? ["text", "image"] : ["text"],
          }
          draft.limit = { ...template.limit, context: m.max_model_len ?? template.limit.context }
        })
      }
      for (const model of existing) {
        if (!wanted.has(model.id)) editor.remove(PROVIDER, model.id)
      }
    })

    const timer = setInterval(async () => {
      try {
        const next = await fetchModels()
        if (JSON.stringify(next) === JSON.stringify(remote)) return
        remote = next
        await ctx.model.reload()
      } catch (err) {
        console.error("[omlx-models] refresh failed, keeping last list:", err)
      }
    }, REFRESH_MS)

    return () => {
      clearInterval(timer)
      registration?.dispose?.()
    }
  },
}

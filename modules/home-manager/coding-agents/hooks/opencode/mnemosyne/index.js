// Runs ../../mnemosyne.py for opencode, which has no shell hooks and no transcript file: adds the project's memories
// to the system prompt, and hands over the messages after every turn. Options: { command: ["<program>", ...args] }.
import { execFile } from "node:child_process"

const run = ([program, ...args], input) =>
  new Promise((resolve) => {
    const child = execFile(program, args, { timeout: 15_000 }, (_error, stdout) => resolve(stdout ?? ""))
    child.stdin.on("error", () => {})
    child.stdin.end(JSON.stringify(input))
  })

export default {
  id: "mnemosyne",
  async setup(ctx) {
    const cwd = ctx.location.directory
    const hook = (name, input) => run([...ctx.options.command, "opencode", name], { cwd, ...input })

    // Memory text by session, null for subagents. Kept, so the prompt prefix stays stable for the provider's cache.
    const memories = new Map()
    const load = async (sessionID) => {
      if ((await ctx.session.get({ sessionID })).parentID) return null
      return JSON.parse((await hook("start", { session_id: sessionID })) || "{}").context ?? ""
    }
    const memory = (sessionID) => {
      if (!memories.has(sessionID)) memories.set(sessionID, load(sessionID).catch(() => ""))
      return memories.get(sessionID)
    }
    const capture = async (sessionID) => {
      if ((await memory(sessionID)) === null) return
      const messages = await ctx.session.context({ sessionID })
      const done = messages.filter((m) => m.type === "user" || (m.type === "assistant" && m.time.completed))
      await hook("stop", { session_id: sessionID, messages: done })
    }

    const inject = async (event) => {
      const text = await memory(event.sessionID)
      if (text) event.system.push({ type: "text", text })
    }
    await ctx.session.hook("context", inject)
    await ctx.session.hook("compaction", async (event) => {
      await inject(event)
      await capture(event.sessionID).catch(() => {}) // afterwards the session no longer returns these messages
    })

    const controller = new AbortController()
    const types = ["session.execution.succeeded", "session.execution.failed", "session.execution.interrupted"]
    void (async () => {
      for await (const event of ctx.event.subscribe({ types, signal: controller.signal })) {
        // Every project's instance sees every event; only the one that served the session knows it.
        const { sessionID } = event.data
        if (memories.has(sessionID)) await capture(sessionID).catch(() => {})
      }
    })().catch(() => {})
    return () => controller.abort()
  },
}

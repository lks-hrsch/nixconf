// Graphify's nudges for opencode: passes each search or read to `graphify hook-guard` as Claude's equivalent tool
// and appends the nudge to the tool result. Options: { command: "<graphify>" }.
import { execFile } from "node:child_process"
import { existsSync } from "node:fs"
import { join } from "node:path"

const CALLS = {
  shell: (i) => ["search", "Bash", { command: i.command }],
  grep: (i) => ["search", "Grep", { pattern: i.pattern, path: i.path }],
  glob: (i) => ["read", "Glob", { pattern: i.pattern, path: i.path }],
  read: (i) => ["read", "Read", { file_path: i.path }],
}

const run = (command, args, input, cwd) =>
  new Promise((resolve) => {
    const child = execFile(command, args, { cwd, timeout: 10_000 }, (_error, stdout) => resolve(stdout ?? ""))
    child.stdin.on("error", () => {})
    child.stdin.end(input)
  })

export default {
  id: "graphify",
  async setup(ctx) {
    const cwd = ctx.location.directory
    await ctx.tool.hook("execute.after", async (event) => {
      const call = CALLS[event.tool]?.(event.input ?? {})
      const content = event.status === "completed" && event.result.content
      if (!call || !content || event.codemode || !existsSync(join(cwd, "graphify-out", "graph.json"))) return
      const [kind, tool_name, tool_input] = call
      const out = await run(
        ctx.options.command,
        ["hook-guard", kind],
        JSON.stringify({ session_id: event.sessionID, cwd, tool_name, tool_input }),
        cwd,
      )
      let nudge
      try {
        nudge = JSON.parse(out)?.hookSpecificOutput?.additionalContext
      } catch {} // empty or not JSON: no nudge
      if (!nudge) return
      const parts = typeof content === "string" ? [{ type: "text", text: content }] : content
      event.result = { ...event.result, content: [...parts, { type: "text", text: nudge }] }
    })
  },
}

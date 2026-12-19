// Claude Agent reads the system prompt before user plugins run, so text they add (Mnemosyne's memories, ponytail's
// rules) would never reach Claude. Must be the last plugin: passes on every part that was missed.
const KEY = "claudeCodeInstructions" // opencode: packages/core/src/plugin/provider/claude-agent/language-model/system-prompt.ts

const forward = (event) => {
  if (typeof event.options[KEY] !== "string") return // another provider
  for (const part of event.system.slice(1)) {
    if (part.metadata?.experimental?.instructions || event.options[KEY].includes(part.text)) continue
    event.options[KEY] += `\n\n${part.text}`
  }
}

export default {
  id: "claude-agent-instructions",
  async setup(ctx) {
    await ctx.session.hook("context", forward)
    await ctx.session.hook("compaction", forward)
  },
}

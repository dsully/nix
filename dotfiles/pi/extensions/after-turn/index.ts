import type { AgentMessage } from "@earendil-works/pi-agent-core";
import { normalizeContext } from "@earendil-works/pi-ai";
import { convertToLlm, type ExtensionAPI, type ExtensionContext } from "@earendil-works/pi-coding-agent";
import { type TUI, type TuiMouseEvent, visibleWidth, wrapTextWithAnsi } from "@earendil-works/pi-tui";
import { textOf } from "../lib/text.js";
import { registerGhost } from "./ghost.js";
import { oneLine, stripTags } from "./text.js";

const SUGGEST = `[Suggestion mode] Predict what the user will type next in this conversation. Write it the way they would: a short instruction, question or reply in their language and tone, under 12 words. A good suggestion is the obvious next step, such as approving something you proposed or asking for the follow-up they are likely to want. Reply with only the suggestion, no quotes. If there is no obvious next step, reply with nothing.`;

const HEADS_UP = `[Heads-up mode] Look back at the last task in this conversation. Is there one thing the user should know because it changes what they should do next, and that they could easily have missed? For example a claim in the last reply that wasn't actually checked, a result that looks wrong, a tradeoff made without saying so, or a change beyond what they asked for. Don't flag general caveats, obvious changes or requirements or uncertainty that comes with the work, such as small samples, single runs or untested edge cases, unless it makes a stated conclusion unreliable. Leave out anything the last reply already says clearly, and anything minor. Most tasks need no heads-up. If there is such a thing, describe it in one or two plain sentences, at most 40 words, without markdown, in the user's language. Otherwise reply with exactly: NONE`;

const RECAP = `[Recap mode] The user stepped away from this session and is coming back to it. In one or two plain sentences, at most 40 words, recap where things stand: what was being worked on, what got done and what is next or waiting on them. Plain text without markdown, no preamble, in the user's language.`;

const MAX_SUGGESTION = 100;
const MIN_TOOL_CALLS = 3;
const MIN_TURNS = 3;

// Within the prompt cache's 5 minutes, so the recap reuses it
const RECAP_DELAY_MS = 3 * 60_000;

// Nerd Font md-content_copy and md-import
const COPY_ICON = "  \u{f018f}  ";
const INSERT_ICON = "\u{f02fa}  ";

// TS-private on fullscreen pi-tui: copies, then shows Pi's own "Copied!" or the error in the top right corner
type ClipboardScreen = { copyTextToClipboard?(text: string): Promise<boolean> };

export default function (pi: ExtensionAPI) {
  let lastRequest: AgentMessage[] = [];
  let pending: AbortController | undefined;
  let recapTimer: ReturnType<typeof setTimeout> | undefined;
  let currentCtx: ExtensionContext | undefined;
  let screen: ClipboardScreen | undefined;
  const suggest = registerGhost(pi);

  const copyNote = (note: string) => {
    if (screen?.copyTextToClipboard) void screen.copyTextToClipboard(note);
    else currentCtx?.ui.notify("Could not copy: Pi's clipboard method is missing", "error");
  };

  const registerNote = (type: string, icons: string, name: string, color: "warning" | "toolTitle") => {
    const indent = visibleWidth(icons + name);
    const insertStart = icons.includes(INSERT_ICON) ? visibleWidth(COPY_ICON) : Infinity;
    pi.registerEntryRenderer<string>(type, (entry, _options, theme) => ({
      invalidate() {},
      render: (width: number) =>
        wrapTextWithAnsi(entry.data ?? "", Math.max(10, width - indent - 1)).map(
          (line, i) =>
            (i === 0 ? theme.fg("muted", icons) + theme.fg(color, name) : " ".repeat(indent)) + theme.fg("muted", line),
        ),
      handleMouse(event: TuiMouseEvent) {
        if (event.type !== "click" || event.button !== "left") return undefined;
        const onInsert = event.y === 0 && event.x >= insertStart && event.x < visibleWidth(icons);
        if (onInsert) currentCtx?.ui.pasteToEditor(entry.data ?? "");
        else copyNote(entry.data ?? "");
        return { handled: true };
      },
    }));
  };

  registerNote("heads-up", COPY_ICON + INSERT_ICON, "Heads-up    ", "warning");
  registerNote("recap", COPY_ICON, "Recap  ", "toolTitle");

  const reset = async () => {
    clearTimeout(recapTimer);
    pending?.abort();
    suggest("");
  };
  pi.on("agent_start", reset);
  pi.on("session_tree", reset);
  pi.on("session_start", async (_event, ctx) => {
    currentCtx = ctx;
    if (ctx.mode === "tui")
      ctx.ui.setWidget("after-turn-screen", (tui: TUI) => {
        screen = tui as unknown as ClipboardScreen;
        return { render: () => [], invalidate() {} };
      });
    await reset();
  });
  pi.on("session_shutdown", reset);

  // The messages pi last sent, so side requests start with the same prefix and reuse its prompt cache
  pi.on("context_with_system", async (event) => {
    lastRequest = event.messages;
  });

  /** Asks the session's model about the conversation as pi last sent it. Notes are optional, so failures give "". */
  async function ask(ctx: ExtensionContext, reply: AgentMessage, prompt: string, signal: AbortSignal): Promise<string> {
    const model = ctx.model;

    if (!model) return "";

    const level = pi.getThinkingLevel();
    const question: AgentMessage = { role: "user", content: [{ type: "text", text: prompt }], timestamp: Date.now() };

    try {
      const answer = await ctx.modelRegistry
        .streamSimple(model, normalizeContext({ messages: convertToLlm([...lastRequest, reply, question]) }), {
          // The same thinking level as the session, because changing it would miss the prompt cache
          reasoning: model.reasoning && level !== "off" ? level : undefined,
          maxTokens: 2000,
          sessionId: ctx.sessionManager.getSessionId(),
          signal,
        })
        .result();
      return signal.aborted || answer.stopReason !== "stop" ? "" : stripTags(textOf(answer.content, ""));
    } catch {
      return "";
    }
  }

  // The requests are not awaited: pi keeps its working line up until every agent_end handler returns
  pi.on("agent_end", async (event, ctx) => {
    const reply = event.messages.at(-1);
    if (ctx.mode !== "tui" || reply?.role !== "assistant" || reply.stopReason !== "stop") return;
    if (ctx.hasPendingMessages()) return;
    pending = new AbortController();
    const { signal } = pending;

    void ask(ctx, reply, SUGGEST, signal).then((answer) => {
      const text = answer.replace(/^["'`]|["'`]$/g, "");
      if (text && !text.includes("\n") && text.length <= MAX_SUGGESTION) suggest(text);
    });

    if (event.messages.filter((m) => m.role === "toolResult").length >= MIN_TOOL_CALLS) {
      void ask(ctx, reply, HEADS_UP, signal).then((answer) => {
        const note = oneLine(answer);
        if (note && !/^none\.?$/i.test(note)) pi.appendEntry("heads-up", note);
      });
    }

    const turns = ctx.sessionManager.getBranch().filter((e) => e.type === "message" && e.message.role === "user");
    if (turns.length < MIN_TURNS) return;
    recapTimer = setTimeout(async () => {
      const note = oneLine(await ask(ctx, reply, RECAP, signal));
      if (note) pi.appendEntry("recap", note);
    }, RECAP_DELAY_MS);
  });
}

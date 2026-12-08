import { createWriteStream, mkdirSync, readFileSync, statSync } from "node:fs";
import { homedir, tmpdir } from "node:os";
import { join } from "node:path";
import {
  type BashOperations,
  createBashToolDefinition,
  createLocalBashOperations,
  type ExtensionAPI,
  type ExtensionContext,
} from "@earendil-works/pi-coding-agent";
import {
  Key,
  matchesKey,
  stripTerminalSequences,
  truncateToWidth,
  visibleWidth,
  wrapTextWithAnsi,
} from "@earendil-works/pi-tui";
import { StringEnum } from "@earendil-works/pi-ai";
import { Type } from "typebox";
import { shortCommand } from "../lib/command.js";
import { follow } from "../lib/follow.js";
import {
  blockExists,
  closeBlock,
  focusBlock,
  here,
  openPane,
  type Placement,
  sendToBlock,
  shellLayout,
  waitForExit,
} from "../lib/rex.js";

const TAIL_LINES = 20;
const TAIL_BYTES = 64 * 1024;
// A bash command still running after this long moves to the background, so it no longer blocks the turn
const AUTO_BACKGROUND_SECS = 120;
const WAKE_DEBOUNCE_MS = 1000;
const MAX_WAKES = 10;
const MAX_SHOWN_JOBS = 3;
// A running job silent this long shows how long it has been quiet, since it may be stuck
const SILENT_AFTER_MS = 10 * 60_000;
// Finished jobs listed by /bg; older ones stay reachable as /bg <id>
const MAX_LISTED_FINISHED = 10;
// How long a bash command runs before the jobs line offers ctrl+b, so quick commands don't flash it
const HINT_AFTER_MS = 3000;
// How long finished results wait for jobs started alongside them before Pi is woken anyway
const GROUP_HOLD_MS = 2 * 60_000;

interface Job {
  id: string;
  command: string;
  cwd: string;
  log: string;
  started: number;
  controller: AbortController;
  status: "running" | "exited" | "killed" | "failed";
  exitCode?: number | null;
  ended?: number;
  // When the job last printed anything
  lastOutput?: number;
  // The turn that started the job; jobs from the same turn are reported together
  group: number;
  // Started with wake_on, so it may run indefinitely and doesn't hold back the others
  watched: boolean;
  // Runs in a Rex pane, whose script(1) typescript is the log; it outlives pi, which reattaches to it on resume
  pane?: { session: string; block: string };
}

// id is set on a job's final report only
type WakeDetails = { headline: string; last: string; error: boolean; id?: string };

function tail(path: string, lines: number): string {
  try {
    const text = readFileSync(path).subarray(-TAIL_BYTES).toString("utf8");
    return text.trimEnd().split("\n").slice(-lines).map(cleanLine).join("\n") || "(no output)";
  } catch {
    return "(no output)";
  }
}

/** 45s, 12m30s, or 1h20m once seconds no longer matter. */
function duration(ms: number): string {
  const s = Math.round(ms / 1000);
  if (s < 60) return `${s}s`;
  if (s < 3600) return `${Math.floor(s / 60)}m${s % 60}s`;
  return `${Math.floor(s / 3600)}h${Math.floor(s / 60) % 60}m`;
}

function elapsed(job: Job): string {
  return duration((job.ended ?? Date.now()) - job.started);
}

function state(job: Job): string {
  return job.status === "exited" ? `exit ${job.exitCode}` : job.status;
}

function summary(job: Job): string {
  return `${job.id} [${state(job)}, ${elapsed(job)}] ${job.command}\n  log: ${job.log}`;
}

/** An output line as a terminal would last have shown it: without escape codes or control characters, and a progress bar redrawn with \r in its latest state only. */
function cleanLine(line: string): string {
  const shown =
    stripTerminalSequences(line)
      .split("\r")
      .filter((part) => part.trim())
      .at(-1) ?? "";
  return shown
    .replace(/\t/g, "  ")
    .replace(/[\x00-\x08\x0b-\x1f\x7f]/g, "")
    .trimEnd();
}

function shownCommand(job: Job): string {
  return shortCommand(job.command, job.cwd, 50);
}

/** Compiles wake_on, accepting Python's (?i) prefix that models often write but JavaScript only takes as a flag. */
function wakePattern(source: string): RegExp {
  const insensitive = source.startsWith("(?i)");
  return new RegExp(insensitive ? source.slice(4) : source, insensitive ? "i" : "");
}

// Output goes to a pipe, where Python would buffer prints until it exits; unbuffered, wake_on and the logs stay live
const unbuffered = (env: NodeJS.ProcessEnv = process.env) => ({ ...env, PYTHONUNBUFFERED: "1" });

// script(1) gives the command a terminal, so it stays interactive in its pane, and copies everything it prints to log
const typescript = (command: string, log: string): string[] =>
  process.platform === "darwin"
    ? ["script", "-q", "-F", log, "bash", "-c", command]
    : ["env", "SHELL=bash", "script", "-q", "-f", "-e", "-c", command, log];

const sizeOf = (path: string) => {
  try {
    return statSync(path).size;
  } catch {
    return 0;
  }
};

function logPath(id: string): string {
  const dir = join(tmpdir(), "pi-bg");
  mkdirSync(dir, { recursive: true });
  return join(dir, `${process.pid}-${id}.log`);
}

/** Thrown by the bash operations below when a command moves to the background, carrying the job and its output so far. */
class MovedToBackground extends Error {
  constructor(
    readonly job: { id: string; log: string; started: number },
    readonly output: string,
  ) {
    super(`moved to background as ${job.id}`);
  }
}

export default function (pi: ExtensionAPI) {
  const jobs = new Map<string, Job>();
  const ops = createLocalBashOperations();
  let next = 1;
  const inRex = here();

  const wake = (content: string, details: WakeDetails, triggerTurn = true) =>
    pi.sendMessage(
      { customType: "background-job", content, display: true, details },
      // steer, not followUp: followUp holds the message until Pi stops, so it polls with bg_status and then gets a stale extra turn
      { triggerTurn, deliverAs: "steer" },
    );

  // A success while jobs from its turn still run is added without waking Pi, for one answer at the end; GROUP_HOLD_MS caps the wait
  let turn = 0;
  pi.on("turn_start", async () => {
    turn++;
  });
  const holds = new Map<number, NodeJS.Timeout>();
  const runningInGroup = (job: Job) =>
    [...jobs.values()].filter(
      (other) => other !== job && other.group === job.group && other.status === "running" && !other.watched,
    );
  const report = (job: Job, content: string, details: WakeDetails) => {
    const others = job.watched ? [] : runningInGroup(job);
    // Only Pi stops jobs, with bg_kill, so it already knows; the message is added without waking it again
    if (job.status === "killed") {
      if (others.length === 0) {
        clearTimeout(holds.get(job.group));
        holds.delete(job.group);
      }
      return wake(content, details, false);
    }
    // A failure wakes Pi straight away, so it can react before the rest of the group finishes
    if (others.length === 0 || details.error) {
      clearTimeout(holds.get(job.group));
      holds.delete(job.group);
      return wake(content, details);
    }
    wake(
      `${content}\n(Still running from the same turn: ${others.map((other) => other.id).join(", ")}; you'll be woken when they finish.)`,
      details,
      false,
    );
    if (holds.has(job.group)) return;
    holds.set(
      job.group,
      setTimeout(() => {
        holds.delete(job.group);
        const still = runningInGroup(job);
        if (still.length === 0) return;
        wake(
          `Background jobs from the same turn are still running after ${GROUP_HOLD_MS / 60_000} minutes: ${still.map((other) => other.id).join(", ")}. The results of the ones that finished are above; you'll get a message when each of these finishes.`,
          {
            headline: `${still.map((other) => other.id).join(", ")} still running`,
            last: "",
            error: false,
          },
        );
      }, GROUP_HOLD_MS),
    );
  };

  // Wakes the agent with output lines matching pattern, batched per second and capped per job
  const watcher = (job: Job, pattern: RegExp) => {
    let partial = "";
    let pending: string[] = [];
    let timer: NodeJS.Timeout | undefined;
    let wakes = 0;
    const flush = () => {
      timer = undefined;
      // Once the job has ended, its final message carries the log tail instead
      if (job.status !== "running") return;
      wakes++;
      const capped =
        wakes === MAX_WAKES
          ? `\n(Reached ${MAX_WAKES} wake-ups; further matches are ignored, use bg_status to check.)`
          : "";
      wake(
        `Background job ${job.id} output matched /${pattern.source}/ (still running):\n${pending.slice(-TAIL_LINES).join("\n")}${capped}`,
        {
          headline: `${job.id} matched /${pattern.source}/`,
          last: pending[pending.length - 1] ?? "",
          error: false,
        },
      );
      pending = [];
    };
    return (data: Buffer) => {
      if (wakes >= MAX_WAKES) return;
      const lines = (partial + data.toString("utf8")).split(/\r?\n|\r/);
      partial = lines.pop() ?? "";
      const hits = lines.map(cleanLine).filter((line) => pattern.test(line));
      if (hits.length === 0) return;
      pending.push(...hits);
      timer ??= setTimeout(flush, WAKE_DEBOUNCE_MS);
    };
  };

  // One line per running job above the input, with its elapsed time
  const running = () => [...jobs.values()].filter((job) => job.status === "running");
  // The job open in /bg, left out of the jobs line meanwhile so it isn't shown twice
  let viewing: Job | undefined;
  // Set once and redrawn in place: setting it again would move the jobs line below widgets added since
  let redrawJobs = () => {};
  let ticker: NodeJS.Timeout | undefined;
  const showJobs = () => {
    // A running job's elapsed time changes every second
    if (running().length > 0) ticker ??= setInterval(() => redrawJobs(), 1000);
    else {
      clearInterval(ticker);
      ticker = undefined;
    }
    redrawJobs();
  };
  // Running bash commands that ctrl+b can move to the background now, by tool call id, once they have run for HINT_AFTER_MS
  const hinted = new Map<string, () => void>();
  let stopCtrlB = () => {};
  const jobsWidget = (theme: any) => ({
    invalidate() {},
    render(width: number) {
      const live = running().filter((job) => job !== viewing);
      const lines = live.slice(0, MAX_SHOWN_JOBS).map((job) => {
        const silent = Date.now() - (job.lastOutput ?? job.started);
        const detail = silent >= SILENT_AFTER_MS ? ` · no output for ${duration(silent)}` : "";
        const text =
          theme.fg("accent", "⏵ ") +
          theme.fg("toolTitle", `${job.id} ${shownCommand(job)}`) +
          theme.fg("dim", ` · ${elapsed(job)}${detail}`);
        return truncateToWidth(text, width);
      });
      if (live.length > MAX_SHOWN_JOBS) lines.push(theme.fg("dim", `  and ${live.length - MAX_SHOWN_JOBS} more`));
      if (hinted.size > 0) lines.push(theme.fg("dim", "  ctrl+b to run in background"));
      return lines;
    },
  });

  const find = (id: string): Job => {
    const job = jobs.get(id);
    if (!job) throw new Error(`No background job ${id}; known: ${[...jobs.keys()].join(", ") || "none"}`);
    return job;
  };

  // "  └ text" in dim, with long and extra lines wrapped under the text
  const branch = (theme: any, text: string, head?: string) => ({
    invalidate() {},
    render: (width: number) => [
      ...(head ? [truncateToWidth(head, width)] : []),
      ...wrapTextWithAnsi(text, Math.max(10, width - 4)).map((line, i) =>
        theme.fg("dim", `${i === 0 ? "  └ " : "    "}${line}`),
      ),
    ],
  });
  pi.registerMessageRenderer("background-job", (message, { expanded }, theme) => {
    const d = (message.details ?? {}) as { headline?: string; last?: string; error?: boolean };
    const title = `Background ${d.headline ?? ""}`;
    const head = d.error ? theme.fg("error", "● ") + theme.fg("toolTitle", title) : `  ${theme.fg("dim", title)}`;
    return branch(theme, expanded ? String(message.content) : (d.last ?? ""), head);
  });
  // One line; expanded (ctrl+o) shows the whole text, wrapped under the row
  const row = (theme: any, text: string, context: any, full = text) => ({
    invalidate() {},
    render(width: number) {
      const color = context.isError ? "error" : context.executionStarted && context.isPartial ? "accent" : undefined;
      const mark = color ? theme.fg(color, "● ") : "  ";
      const paint = (line: string) => theme.fg(color ? "toolTitle" : "dim", line);
      if (!context.expanded) return [mark + paint(truncateToWidth(text, Math.max(10, width - 2)))];
      return wrapTextWithAnsi(full, Math.max(10, width - 2)).map((line, i) => (i === 0 ? mark : "  ") + paint(line));
    },
  });
  const note = (theme: any, result: any, expanded: boolean) => {
    const text = result.content?.map((c: any) => c.text ?? "").join("\n") ?? "";
    // Collapsed: first sentence only ("Started bg1"), without the log path
    const short = text.split("\n")[0].split(";")[0];
    return branch(theme, expanded ? text : short);
  };

  // A bash command moved to the background brings its start time and earlier output
  const startJob = (
    command: string,
    cwd: string,
    pattern: RegExp | undefined,
    controller: AbortController,
    run: (onData: (d: Buffer) => void) => Promise<{ exitCode: number | null }>,
    earlier?: { started: number; output: Buffer; lastOutput?: number },
    pane?: { id: string; log: string; session: string; block: string; started?: number },
  ) => {
    const id = pane?.id ?? `bg${next++}`;
    const log = pane?.log ?? logPath(id);
    const out = pane ? undefined : createWriteStream(log);
    const job: Job = {
      id,
      command,
      cwd,
      log,
      started: earlier?.started ?? pane?.started ?? Date.now(),
      controller,
      status: "running",
      group: turn,
      watched: Boolean(pattern),
      pane: pane && { session: pane.session, block: pane.block },
    };
    jobs.set(id, job);

    const watch = pattern ? watcher(job, pattern) : undefined;
    const onData = (d: Buffer) => {
      out?.write(d);
      watch?.(d);
      job.lastOutput = Date.now();
    };
    if (earlier?.output.length) {
      onData(earlier.output);
      job.lastOutput = earlier.lastOutput;
    }

    let failure = "";
    run(onData)
      .then(({ exitCode }) => {
        job.status = "exited";
        job.exitCode = exitCode;
      })
      .catch((err: Error) => {
        job.status = controller.signal.aborted ? "killed" : "failed";
        if (out) out.write(`\n[bg] ${err.message}\n`);
        else failure = `\n[bg] ${err.message}`;
      })
      .finally(() => {
        job.ended = Date.now();
        showJobs();
        const done = () => {
          // A kill from session shutdown has no session left to notify
          if (job.status === "killed" && !jobs.has(id)) return;
          const error = job.status !== "exited" || job.exitCode !== 0;
          const kept = job.pane && error && job.status !== "killed" ? "\nIts Rex pane stays open." : "";
          report(
            job,
            `Background job finished: ${summary(job)}\nLast lines:\n${tail(log, TAIL_LINES)}${failure}${kept}`,
            {
              headline: `${id} ${job.status === "exited" ? `exited ${job.exitCode}` : job.status} · ${elapsed(job)}`,
              last: tail(log, 1),
              error,
              id,
            },
          );
        };
        if (out) out.end(done);
        else done();
      });

    showJobs();
    return job;
  };

  // Stop watching pane jobs without stopping them: they keep running in Rex after pi exits or reloads
  const detachers = new Map<string, () => void>();
  type PaneRef = { id: string; log: string; session: string; block: string; started?: number };
  // from: the log offset already seen, so a reattached job's wake_on only fires on new output
  const attach = (command: string, cwd: string, wakeOn: string | undefined, pane: PaneRef, from: number) => {
    const controller = new AbortController();
    return startJob(
      command,
      cwd,
      wakeOn ? wakePattern(wakeOn) : undefined,
      controller,
      (onData) =>
        new Promise<{ exitCode: number | null }>((resolve, reject) => {
          const stop = follow(pane.log, from, onData);
          const unwait = waitForExit(pane.session, pane.block, (code) => {
            detachers.delete(pane.id);
            stop();
            if (code === undefined) return reject(new Error("its Rex pane closed before the command exited"));
            // A failed job's pane stays open, so the user can scroll back and retry there
            if (code === 0) closeBlock(pane.session, pane.block).catch(() => {});
            resolve({ exitCode: code });
          });
          detachers.set(pane.id, () => {
            unwait();
            stop();
          });
          controller.signal.addEventListener(
            "abort",
            () => {
              detachers.get(pane.id)?.();
              detachers.delete(pane.id);
              closeBlock(pane.session, pane.block).catch(() => {});
              reject(new Error("stopped; its Rex pane was closed"));
            },
            { once: true },
          );
        }),
      undefined,
      pane,
    );
  };
  const startPane = async (command: string, cwd: string, wakeOn: string | undefined, placement: Placement) => {
    const id = `bg${next++}`;
    const log = logPath(id);
    const label = `${id} ${shortCommand(command, cwd, 40)}`;
    const layout = shellLayout(label, typescript(command, log), cwd, true);
    const { block_id } = await openPane(inRex!.session, inRex!.block, placement, layout, { label });
    return attach(command, cwd, wakeOn, { id, log, session: inRex!.session, block: block_id }, 0);
  };

  // Pi's bash, except that a command still running after AUTO_BACKGROUND_SECS becomes a job in the same process
  const handoff = (local: BashOperations, toolCallId: string): BashOperations => ({
    exec(command, cwd, options) {
      // Pi's own check, which its exec would otherwise have made
      if (options.timeout !== undefined && !(Number.isFinite(options.timeout) && options.timeout > 0)) {
        return Promise.reject(new Error("Invalid timeout: must be a finite number of seconds"));
      }
      const started = Date.now();
      // Its own signal, so a job outlives the turn; until then the turn's abort is passed on
      const controller = new AbortController();
      const forward = () => controller.abort();
      if (options.signal?.aborted) controller.abort();
      options.signal?.addEventListener("abort", forward, { once: true });
      // The output so far goes to the job's log; only its last TAIL_BYTES are kept, like the log tails
      let earlier = Buffer.alloc(0);
      let lastOutput: number | undefined;
      let sink = (d: Buffer) => {
        earlier = Buffer.concat([earlier, d]).subarray(-TAIL_BYTES);
        lastOutput = Date.now();
        options.onData(d);
      };
      const env = unbuffered(options.env);
      // A timeout moves the command to the background sooner rather than stopping it, so its work isn't lost
      const after = Math.min(options.timeout ?? AUTO_BACKGROUND_SECS, AUTO_BACKGROUND_SECS);
      const running = local.exec(command, cwd, { onData: (d) => sink(d), signal: controller.signal, env });
      return new Promise((resolve, reject) => {
        let timer: NodeJS.Timeout | undefined;
        let hint: NodeJS.Timeout | undefined;
        const settle = () => {
          clearTimeout(timer);
          clearTimeout(hint);
          options.signal?.removeEventListener("abort", forward);
          if (hinted.delete(toolCallId)) redrawJobs();
        };
        const move = () => {
          settle();
          const output = earlier;
          const job = startJob(
            command,
            cwd,
            undefined,
            controller,
            (onData) => {
              sink = onData;
              return running;
            },
            { started, output, lastOutput },
          );
          reject(new MovedToBackground(job, output.toString("utf8")));
        };
        timer = setTimeout(move, after * 1000);
        hint = setTimeout(() => {
          hinted.set(toolCallId, move);
          redrawJobs();
        }, HINT_AFTER_MS);
        running.then(resolve, reject).finally(settle);
      });
    },
  });
  // Only Pi's own bash, not one another extension replaced such as a sandbox's; called once every tool is registered
  let wrapped = false;
  const wrapBash = () => {
    if (
      wrapped ||
      !pi
        .getAllTools()
        .find((tool) => tool.name === "bash")
        ?.sourceInfo.path.startsWith("builtin:")
    )
      return;
    wrapped = true;
    const pisBash = createBashToolDefinition(process.cwd());
    pi.registerTool({
      ...pisBash,
      promptGuidelines: [
        ...(pisBash.promptGuidelines ?? []),
        `A bash command still running after ${AUTO_BACKGROUND_SECS} seconds, or after its shorter timeout, moves to the background as a job and keeps running; you get its job id instead of its output.`,
      ],
      async execute(toolCallId, params, signal, onUpdate, ctx) {
        // Built per call from the same settings Pi builds its own bash from
        const { shellPath, shellCommandPrefix } = pi.getSettings();
        const bash = createBashToolDefinition(ctx.cwd, {
          commandPrefix: shellCommandPrefix,
          operations: handoff(createLocalBashOperations({ shellPath }), toolCallId),
        });
        try {
          return await bash.execute(toolCallId, params, signal, onUpdate, ctx);
        } catch (err) {
          if (!(err instanceof MovedToBackground)) throw err;
          const { id, log, started } = err.job;
          const soFar = err.output.trimEnd().split("\n").slice(-TAIL_LINES).join("\n") || "(no output)";
          const text = `Still running after ${duration(Date.now() - started)}, so it moved to the background as ${id}. You will be notified when it exits; check it with bg_status, or stop it with bg_kill if it shouldn't take this long.\nOutput so far:\n${soFar}\nlog: ${log}`;
          return { content: [{ type: "text", text }], details: undefined };
        }
      },
    });
  };

  pi.registerTool({
    name: "bg_run",
    label: "Background",
    description:
      "Start a shell command in the background and return immediately with a job id. Output goes to a log file. " +
      "When the command exits you automatically receive a message with its exit code and the last log lines.",
    promptSnippet: "Run long shell commands (downloads, builds, long test suites) in the background",
    promptGuidelines: [
      "Use bg_run, not bash, for anything that may run past ~30s (downloads, installs, builds, test suites, servers, watchers), so you choose wake_on and the turn isn't held up.",
      "Never sleep, poll, tail or redirect a bg_run job: its exit message arrives on its own, and wake_on (a regex) wakes you on matching output lines while it runs.",
    ],
    // Runs after the edits in the same reply, so the job starts from the code pi just wrote
    executionMode: "sequential",
    renderShell: "self",
    renderCall: (args: any, theme, context) => {
      const command = String(args?.command ?? "");
      const short = shortCommand(command, args?.cwd ?? process.cwd());
      return row(theme, `Background $ ${short}`, context, `Background $ ${command.trim()}`);
    },
    renderResult: (result, { expanded }, theme) => note(theme, result, expanded),
    parameters: Type.Object({
      command: Type.String({ description: "Shell command to run" }),
      cwd: Type.Optional(Type.String({ description: "Working directory (defaults to the session cwd)" })),
      wake_on: Type.Optional(
        Type.String({
          description: `Regex; also wake you while the job runs whenever an output line matches, e.g. 'listening on|ready'. Matches within a second are batched; at most ${MAX_WAKES} wake-ups per job.`,
        }),
      ),
      ...(inRex
        ? {
            pane: Type.Optional(
              StringEnum(["float", "split", "window", "none"] as const, {
                description:
                  "Rex pane the job runs in, which the user can watch and type into: float (default; starts minimized), split, window (new tab), or none for a hidden process",
              }),
            ),
          }
        : {}),
    }),
    async execute(_toolCallId, params, _signal, _onUpdate, ctx) {
      const pattern = params.wake_on ? wakePattern(params.wake_on) : undefined;
      const cwd = params.cwd ?? ctx.cwd;
      const placement = (params as { pane?: Placement | "none" }).pane ?? "float";
      if (inRex && placement !== "none") {
        const job = await startPane(params.command, cwd, params.wake_on, placement);
        const where =
          placement === "float" ? "a minimized Rex float" : placement === "split" ? "a Rex split" : "a new Rex tab";
        return {
          content: [
            {
              type: "text",
              text: `Started ${job.id} in ${where}; log: ${job.log}. You will be notified when it exits; bg_send types into it.`,
            },
          ],
          details: {
            id: job.id,
            log: job.log,
            pane: { ...job.pane!, command: params.command, cwd, started: job.started, wake_on: params.wake_on },
          },
        };
      }
      const controller = new AbortController();
      const { id, log } = startJob(params.command, cwd, pattern, controller, (onData) =>
        ops.exec(params.command, cwd, { onData, signal: controller.signal, env: unbuffered() }),
      );
      return {
        content: [{ type: "text", text: `Started ${id}; log: ${log}. You will be notified when it exits.` }],
        details: { id, log },
      };
    },
  });

  if (inRex)
    pi.registerTool({
      name: "bg_send",
      label: "Background send",
      description:
        "Type text into a running bg_run job's Rex pane and/or press a key, e.g. to answer a prompt or send ctrl+c.",
      renderShell: "self",
      renderCall: (args: any, theme, context) => row(theme, `Background send ${args?.id ?? ""}`, context),
      renderResult: (result, { expanded }, theme) => note(theme, result, expanded),
      parameters: Type.Object({
        id: Type.String({ description: "Job id such as bg1" }),
        text: Type.Optional(Type.String({ description: "Text to type" })),
        key: Type.Optional(Type.String({ description: "Key to press after the text, such as enter or ctrl+c" })),
      }),
      async execute(_toolCallId, params) {
        const job = find(params.id);
        if (!job.pane || job.status !== "running") throw new Error(`${job.id} is not running in a Rex pane`);
        if (!params.text && !params.key) throw new Error("bg_send needs text or key");
        await sendToBlock(job.pane.session, job.pane.block, params.text, params.key);
        return { content: [{ type: "text", text: `Sent to ${job.id}` }], details: {} };
      },
    });

  pi.registerTool({
    name: "bg_status",
    label: "Background status",
    description: "List background jobs, or show one job's state and the tail of its log.",
    renderShell: "self",
    renderCall: (args: any, theme, context) => row(theme, `Background status ${args?.id ?? "(all)"}`, context),
    renderResult: (result, { expanded }, theme) => note(theme, result, expanded),
    parameters: Type.Object({
      id: Type.Optional(Type.String({ description: "Job id such as bg1; omit to list all jobs" })),
    }),
    async execute(_toolCallId, params) {
      if (!params.id) {
        const text = [...jobs.values()].map(summary).join("\n") || "No background jobs.";
        return { content: [{ type: "text", text }], details: {} };
      }
      const job = find(params.id);
      return { content: [{ type: "text", text: `${summary(job)}\n${tail(job.log, TAIL_LINES)}` }], details: {} };
    },
  });

  pi.registerTool({
    name: "bg_kill",
    label: "Background kill",
    description: "Stop a running background job and its child processes.",
    renderShell: "self",
    renderCall: (args: any, theme, context) => row(theme, `Background kill ${args?.id ?? ""}`, context),
    renderResult: (result, { expanded }, theme) => note(theme, result, expanded),
    parameters: Type.Object({ id: Type.String({ description: "Job id such as bg1" }) }),
    async execute(_toolCallId, params) {
      const job = find(params.id);
      if (job.status !== "running")
        return { content: [{ type: "text", text: `${job.id} already ${job.status}` }], details: {} };
      job.controller.abort();
      return { content: [{ type: "text", text: `Stopping ${job.id}` }], details: {} };
    },
  });

  // Shows a job's latest output in place of the input until esc, refreshed every second while it runs
  const showJob = async (args: string, ctx: ExtensionContext) => {
    if (!ctx.hasUI) return;
    const all = [...jobs.values()].reverse();
    if (all.length === 0) return ctx.ui.notify("No background jobs yet", "info");
    // "/bg 2" works as well as "/bg bg2"
    const wanted = args
      .trim()
      .toLowerCase()
      .replace(/^(\d+)$/, "bg$1");
    let job = wanted ? jobs.get(wanted) : all.length === 1 ? all[0] : undefined;
    if (wanted && !job)
      return ctx.ui.notify(`No background job ${args.trim()}; there's ${[...jobs.keys()].join(", ")}`, "warning");
    if (!job) {
      // Running jobs first, then the latest finished ones
      const listed = [
        ...all.filter((other) => other.status === "running"),
        ...all.filter((other) => other.status !== "running").slice(0, MAX_LISTED_FINISHED),
      ];
      // Matched by position, since the elapsed time in a label changes while the list is open
      // Ids and commands padded to one width, so the states and times line up
      const idWidth = Math.max(...listed.map((other) => other.id.length));
      const commandWidth = Math.max(...listed.map((other) => shownCommand(other).length));
      const options = listed.map(
        (other) =>
          `${other.id.padEnd(idWidth)} ${shownCommand(other).padEnd(commandWidth)} · ${state(other)} · ${elapsed(other)}`,
      );
      job = listed[options.indexOf((await ctx.ui.select("Background jobs", options)) ?? "")];
      if (!job) return;
    }
    // A running pane job is watched in its own pane; focusing it also restores a minimized float
    if (job.pane && job.status === "running") {
      const { id } = job;
      return void focusBlock(job.pane.session, job.pane.block).catch(() =>
        ctx.ui.notify(`Could not focus ${id}'s Rex pane`, "warning"),
      );
    }
    const shown = job;
    viewing = shown;
    const log = shown.log.replace(homedir(), "~");
    try {
      await ctx.ui.custom<void>((tui, theme, _kb, done) => {
        const timer = setInterval(() => tui.requestRender(), 1000);
        return {
          dispose: () => clearInterval(timer),
          invalidate() {},
          handleInput: (data: string) => {
            if (matchesKey(data, Key.escape) || matchesKey(data, Key.ctrl("c")) || data === "q") done();
          },
          render(width: number) {
            const color =
              shown.status === "running"
                ? "accent"
                : shown.status === "exited" && shown.exitCode === 0
                  ? "success"
                  : "error";
            const title = theme.fg(color, " ● ") + theme.fg("toolTitle", `${shown.id} ${shownCommand(shown)}`);
            const status = theme.fg("muted", `${state(shown)} · ${elapsed(shown)} `);
            const gap = Math.max(1, width - visibleWidth(title) - visibleWidth(status));
            // At most half the terminal, so the conversation above stays in view
            const text = tail(shown.log, Math.max(3, Math.min(TAIL_LINES, Math.floor(tui.terminal.rows / 2))));
            const output =
              text === "(no output)"
                ? [theme.fg("dim", theme.italic("   no output yet"))]
                : text.split("\n").map((line) => `   ${cleanLine(line)}`);
            return [
              theme.fg("borderMuted", "─".repeat(width)),
              title + " ".repeat(gap) + status,
              ...output,
              theme.fg("dim", ` esc to close · ${log}`),
              theme.fg("borderMuted", "─".repeat(width)),
            ].map((line) => truncateToWidth(line, width));
          },
        };
      });
    } finally {
      viewing = undefined;
    }
  };
  pi.registerCommand("bg", {
    description: "Show a background job's latest output",
    getArgumentCompletions: (prefix) => {
      const matching = [...jobs.values()].filter((job) => job.id.startsWith(prefix.trim().toLowerCase()));
      return matching.length
        ? matching.map((job) => ({ value: job.id, label: job.id, description: `${shownCommand(job)} · ${state(job)}` }))
        : null;
    },
    handler: showJob,
  });

  // After /reload or a resume, carry on after the ids already in the conversation so "bg3" keeps meaning one job
  pi.on("session_start", async (_event, ctx) => {
    wrapBash();
    if (ctx.mode === "tui") {
      ctx.ui.setWidget("background-jobs", (tui, theme) => {
        redrawJobs = () => tui.requestRender();
        return jobsWidget(theme);
      });
      // ctrl+b moves running bash commands to the background; otherwise it stays the editor's cursor-left
      stopCtrlB();
      stopCtrlB = ctx.ui.onTerminalInput((data) => {
        if (hinted.size === 0 || !matchesKey(data, Key.ctrl("b"))) return undefined;
        for (const move of hinted.values()) move();
        return { consume: true };
      });
    }
    const panes: (PaneRef & { command: string; cwd: string; wake_on?: string })[] = [];
    const reported = new Set<string>();
    for (const entry of ctx.sessionManager.getBranch()) {
      if (entry.type === "custom_message" && entry.customType === "background-job") {
        const id = (entry.details as WakeDetails | undefined)?.id;
        if (id) reported.add(id);
      }
      const msg = entry.type === "message" ? (entry.message as any) : undefined;
      const details = msg?.role === "toolResult" && msg.toolName === "bg_run" ? msg.details : undefined;
      const n = Number(/^bg(\d+)$/.exec(String(details?.id))?.[1]);
      if (n >= next) next = n + 1;
      if (details?.pane) panes.push({ ...details.pane, id: details.id, log: details.log });
    }
    // Pane jobs left running by an earlier pi, or that finished since without being reported
    if (inRex)
      for (const pane of panes) {
        if (reported.has(pane.id) || jobs.has(pane.id) || !(await blockExists(pane.session, pane.block))) continue;
        attach(pane.command, pane.cwd, pane.wake_on, pane, sizeOf(pane.log));
      }
  });

  pi.on("session_shutdown", async () => {
    clearInterval(ticker);
    for (const timer of holds.values()) clearTimeout(timer);
    holds.clear();
    for (const detach of detachers.values()) detach();
    detachers.clear();
    for (const job of jobs.values()) {
      if (job.status === "running" && !job.pane) job.controller.abort();
    }
    jobs.clear();
  });
}

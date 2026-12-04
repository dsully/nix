import { spawn } from "node:child_process";
import type { ExtensionAPI, ExtensionContext } from "@earendil-works/pi-coding-agent";

const cli = "/Applications/Brooklyn.app/Contents/Helpers/brooklyn";

const send = (verb: "start" | "stop" | "end", ctx: ExtensionContext): void => {
  const child = spawn(cli, ["agent", verb, "--tool", "pi"], { stdio: ["pipe", "ignore", "ignore"] });
  child.on("error", () => {});
  child.stdin.on("error", () => {});
  child.stdin.end(JSON.stringify({ session_id: ctx.sessionManager.getSessionId() }));
};

export default function (pi: ExtensionAPI) {
  // Each turn renews the app's 10-minute hold, so long agent runs stay covered.
  pi.on("agent_start", (_event, ctx) => send("start", ctx));
  pi.on("turn_start", (_event, ctx) => send("start", ctx));
  pi.on("agent_end", (_event, ctx) => send("stop", ctx));
  pi.on("session_shutdown", (_event, ctx) => send("end", ctx));
}

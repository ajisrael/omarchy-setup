// opencode -> Omarchy notification bridge (user-scope plugin, auto-discovered
// from ~/.config/opencode/plugins/).
//
// opencode v2 plugin format (OpenCode 2 dropped v1 plugin functions):
// default-export a definition with an id + setup(ctx); events come from
// ctx.event.subscribe(). See opencode.ai/v2/docs/build/plugins/migrate-v1.
//
// When a session needs the user - permission ask, question, error, or the
// agent going idle after work - raise an Omarchy toast via
// omarchy-notification-send (part of the omarchy.notifications shell daemon,
// so it stacks in history and honors DND like any other popup).
//
// Each toast carries an omarchy-exec hint: Omarchy's daemon runs that command
// detached when the popup is clicked. For most events that jumps the attached
// tmux client to the window containing the notifying session and focuses the
// terminal window showing it. Permission asks go through
// omarchy-permission-menu instead: Omarchy popups have no inline buttons (the
// card renders icon/summary/body only), so the click summons Omarchy's option
// menu and Accept/Reject POST back to the opencode server directly - no jump
// to the session window needed for the mechanical approvals.
//
// v2 note on process env: server plugins run inside the opencode service
// process, which is forked by the TUI that first brought the server up, so
// its tmux env is that opener's pane - not necessarily every TUI connected
// later. Fine for the dominant single-TUI case; a second TUI in another pane
// still gets toasts, but click-to-jump aims at the first TUI's pane.
//
// Deliberately dependency-free: no @opencode/plugin import (a plain default
// object satisfies the loader), so the auto-discovery loader and repo-file
// linking both work with no bun install step.

import { execFile } from "node:child_process";
import { promisify } from "node:util";
import { readFileSync } from "node:fs";
import { join } from "node:path";

const run = promisify(execFile);

// omarchy-notification-send is part of /usr/share/omarchy/bin (package-owned,
// read-only - consumed, never edited).
const NOTIFIER = "/usr/share/omarchy/bin/omarchy-notification-send";

// v2: the service record under ~/.local/state/opencode/service.json carries
// {url, pid, password} of the running server, and this plugin executes inside
// that very process, so the pid match gives us OUR server URL without v1's
// injected serverUrl input. The single-record file is owned by the newest
// server; the pid check makes that assumption explicit instead of silent.
const stateDir = () => {
  const env = (globalThis.process?.env ?? {}) as Record<string, string>;
  return env.XDG_STATE_HOME
    ? join(env.XDG_STATE_HOME, "opencode")
    : join(env.HOME ?? "", ".local/state/opencode");
};

const ownServerUrl = (): string => {
  const pid = (globalThis.process ?? { pid: -1 }).pid;
  try {
    const rec = JSON.parse(readFileSync(join(stateDir(), "service.json"), "utf8"));
    const url = Array.isArray(rec) ? rec.find((r) => r.pid === pid)?.url : rec.pid === pid ? rec.url : "";
    return String(url ?? "");
  } catch {
    return "";
  }
};

export default {
  id: "omarchy-notify",
  async setup(ctx) {
    const log = (level: string, message: string) => {
      // ctx is an opencode client too; app.log = structured server logging.
      // Swallow anything (hookless hosts, absent app domain) - a toast
      // plugin must never break session startup.
      try {
        Promise.resolve((ctx as any).app?.log?.({
          body: { service: "omarchy-notify", level, message },
        })).catch?.(() => {});
      } catch {}
    };

    // The opencode process inherits the tmux pane context of the shell that
    // launched it, so at load time the pane + socket give us a stable jump
    // address. Both are captured once here and baked into every toast's click
    // command: by click time the exec runs from Omarchy's shell process, which
    // has no tmux env and couldn't resolve any of this itself.
    const env = (globalThis.process?.env ?? {}) as Record<string, string>;
    const pane = (env.TMUX_PANE ?? "").trim();
    let socket = "";
    if (pane) {
      try {
        const { stdout } = await run("tmux", ["display-message", "-p", "#{socket_path}"]);
        socket = stdout.trim();
      } catch {
        log("warn", "TMUX_PANE set but tmux socket query failed");
      }
    }

    let jumpCmd = "";
    const home = (env.HOME ?? "").trim();
    const jump = `${home}/.local/bin/omarchy-notification-jump`;
    if (home) {
      // --pane targets the exact pane (socket disambiguates which server);
      // outside tmux, --terminal only focuses the terminal window.
      jumpCmd = pane
        ? `${jump}${socket ? " --socket '" + socket.replace(/'/g, `'\\''`) + "'" : ""} --pane '${pane.replace(/'/g, `'\\''`)}'`
        : `${jump} --terminal`;
    }
    if (!pane) log("info", "outside tmux: toasts send without click-to-jump");

    function shellQuote(s: string) {
      return "'" + s.replace(/'/g, `'\\''`) + "'";
    }

    // Permission toasts click through to the respond menu: Accept/Reject POST
    // straight to this opencode server (URL resolved from the service record;
    // the ask's session + permission ids are baked per toast at event time),
    // Jump still bakes the tmux jump command.
    const serverUrl = ownServerUrl();
    let permCmd = "";
    const menuScript = `${home}/.local/bin/omarchy-permission-menu`;
    if (home && serverUrl) {
      const base = [
        "--server", shellQuote(String(serverUrl).replace(/\/+$/, "")),
        ctx.location?.directory ? "--directory " + shellQuote(String(ctx.location.directory)) : "",
        socket ? "--socket " + shellQuote(socket) : "",
        pane ? "--pane " + shellQuote(pane) : "",
      ].filter(Boolean).join(" ");
      permCmd = `${menuScript} ${base}`;
    } else if (home) {
      log("warn", "no matching service record: permission toasts will jump instead of offering Accept/Reject");
    }

    // Per-session title cache: the summary opencode generates for the session
    // is the fastest "which window do I go to" answer a toast can carry, so it
    // is the body line of every toast.
    const titles = new Map<string, string>();
    const titleFor = async (sessionID: string) => {
      if (!sessionID) return "";
      if (titles.has(sessionID)) return titles.get(sessionID)!;
      const res = await Promise.resolve((ctx as any).session.get({ sessionID })).catch(() => null);
      const title = String(res?.data?.title ?? res?.title ?? "");
      if (title) titles.set(sessionID, title);
      return title;
    };

    const project = ((ctx.location?.directory ?? globalThis.process?.cwd?.() ?? "")
      .split("/")
      .pop() ?? "").replace(/'/g, `'\\''`);

    const notify = (headline: string, body: string, execOverride?: string) => {
      // --app-name opencode (not the omarchy-action default): while DND is on
      // the toast is suppressed on screen but still written to notification
      // history, so a burst of agent asks overnight remains catch-up-able.
      // --exec bakes the click command into the omarchy-exec hint, which the
      // daemon runs detached on click - a libnotify action would instead keep
      // this opencode process blocked on the toast and die unanswered whenever
      // the shell restarts underneath it.
      const exec = execOverride ?? jumpCmd;
      const args = [
        "--app-name", "opencode",
        "-u", "normal",
        "-t", "10000",
        ...(exec ? ["--exec", exec] : []),
        headline,
        body,
      ];
      return run(NOTIFIER, args).catch((e) => log("debug", `toast failed: ${e}`));
    };

    // Suppression: if this session's pane sits in the current window of some
    // attached client, the user is looking right at it - no popup. The exact
    // tmux comparison also survives the user dispatching to a different tmux
    // session from a second client.
    const paneIsVisible = async () => {
      if (!pane) return false;
      try {
        const mine = await run("tmux", [
          "display-message", "-p", "-t", pane, "#{session_name}|#{window_index}",
        ]);
        const [mySession, myWindow] = mine.stdout.trim().split("|");
        const { stdout } = await run("tmux", [
          "list-clients", "-F", "#{client_session}|#{window_index}",
        ]);
        return stdout
          .trim()
          .split("\n")
          .some((l) => l.trim() === `${mySession}|${myWindow}`);
      } catch {
        return false;
      }
    };

    // Dedupe window: repeated asks of the same kind back-to-back are the same
    // blocked state, not new ones (permission re-renders, idle firing right
    // behind an error, ...). Cleared when the ask is answered.
    const TTL = 20_000;
    const last = new Map<string, number>();
    const fresh = (key: string) => {
      const t = last.get(key) ?? 0;
      if (Date.now() - t < TTL) return true;
      last.set(key, Date.now());
      return false;
    };

    // Sessions we owe an idle ping to: armed on every user message, spent the
    // first time idle fires after it. Without the arming, an opencode that
    // connects mid-idle (or sits idle we never saw busy) would toast for
    // nothing.
    const busy = new Set<string>();

    const toast = async (sessionID: string, kind: string, headline: string) => {
      if (await paneIsVisible()) return;
      if (fresh(`${sessionID}:${kind}`)) return;
      const title = (await titleFor(sessionID)) || project;
      await notify(`${headline} - ${project}`, title || "session");
    };

    // v2 event stream: one subscription left running in the background for the
    // plugin's lifetime; the abort below is the cleanup function setup returns.
    // v2 events carry their fields at the TOP LEVEL ({type, sessionID, ...});
    // the v1 {properties: {...}} envelope is only kept as a fallback read.
    const controller = new AbortController();

    const onEvent = async (event: any) => {
      // v2 wire shape: {type, data, location, durable?}. data holds the
      // payload fields (verified live 2026-11-11). The v1 properties envelope
      // is kept as a defensive fallback.
      const data = event.data ?? event.properties ?? {};
      const sid = data.sessionID ?? data.info?.sessionID ?? "";

      switch (event.type) {
        // v1 "message.updated role=user" arming became the inbox admission.
        case "session.inbox.enqueued": {
          if (data.item?.type === "user") busy.add(sid);
          return;
        }
        // v1 "session.status busy" dedupe reset became the execution marker.
        case "session.execution.started": {
          last.clear();
          return;
        }
        case "permission.asked": {
          if (permCmd) {
            if (await paneIsVisible()) return;
            if (fresh(`${sid}:permission`)) return;
            // v2 ask: {id, sessionID, action, resources, ...}; v1 used title.
            // The menu prompt carries the actual ask ("shell ls /tmp",
            // "edit <path>", ...) - the toast body keeps the session title.
            // Ask ids make Accept/Reject PUT a targeted reply.
            const ask = [
              String(data.action ?? data.title ?? "permission"),
              ...(Array.isArray(data.resources) ? data.resources.map(String) : []),
            ].join(" ").split("\n")[0].slice(0, 60);
            const permissionID = String(data.id ?? data.requestID ?? "");
            const ids = sid && permissionID
              ? ` --session ${shellQuote(sid)} --permission ${shellQuote(permissionID)}`
              : "";
            const title = (await titleFor(sid)) || project;
            await notify(
              `Permission needed - ${project}`,
              title || "session",
              `${permCmd}${ids} ${shellQuote(ask)}`,
            );
            return;
          }
          await toast(sid, "permission", "Permission needed");
          return;
        }
        case "form.created": {
          // v2 renamed opencode questions to session forms.
          const fid = data.form?.sessionID ?? sid;
          await toast(fid, "question", "Question waiting");
          return;
        }
        case "session.execution.failed": {
          const err = data.error ?? {};
          if (err.name === "MessageAbortedError" || err.cause?.name === "MessageAbortedError") {
            return; // user interrupt
          }
          await toast(sid, "error", "Session error");
          return;
        }
        case "permission.replied": {
          last.delete(`${sid}:permission`);
          return;
        }
        case "form.replied":
        case "form.cancelled": {
          last.delete(`${sid}:question`);
          return;
        }
        // "agent idle after work": v1 session.idle became the execution end.
        case "session.execution.succeeded":
        case "session.execution.interrupted":
        case "session.idle": {
          if (!busy.has(sid)) return;
          busy.delete(sid);
          await toast(sid, "idle", "Waiting for input");
          return;
        }
      }
    };

    void (async () => {
      try {
        for await (const event of await ctx.event.subscribe({ signal: controller.signal })) {
          // Never let one toast failure kill the loop.
          await onEvent(event).catch((e) => log("debug", `event handling failed: ${e}`));
        }
      } catch (e: any) {
        if (!controller.signal.aborted) {
          log("warn", `event loop stopped: ${e?.message ?? e}`);
        }
      }
    })().catch((e) => log("warn", `event loop failed to start: ${e}`));

    return () => controller.abort();
  },
};

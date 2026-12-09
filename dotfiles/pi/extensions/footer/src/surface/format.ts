import { homedir } from "node:os";
import { basename } from "node:path";
import { visibleWidth } from "@earendil-works/pi-tui";
import { truncatePlainText } from "./text.js";

const SMART_NAME_MAX_SURFACE_WIDTH = 83;
const SMART_PARENT_MAX_SURFACE_WIDTH = 139;
const HOME_PATH = normalizePath(homedir());

export function displayDirectory(cwd: string): string {
  if (!cwd) return "?";
  return basename(cwd) || cwd;
}

function normalizePath(path: string): string {
  return path.replace(/\\/g, "/").replace(/\/+$/g, "") || path;
}

function splitPathParts(path: string): string[] {
  return path.split(/[\\/]+/).filter(Boolean);
}

function safeHomePath(cwd: string): string {
  const normalized = normalizePath(cwd);
  if (!normalized) return "?";
  if (HOME_PATH && normalized === HOME_PATH) return "~";
  if (HOME_PATH && normalized.startsWith(`${HOME_PATH}/`)) return `~/${normalized.slice(HOME_PATH.length + 1)}`;
  const parts = splitPathParts(normalized);
  if (parts.length === 0) return "root";
  if (parts.length === 1) return displayDirectory(normalized);
  return `…/${parts.slice(-Math.min(3, parts.length)).join("/")}`;
}

function fitSafePath(label: string, width: number): string {
  if (width <= 0) return "";
  if (visibleWidth(label) <= width) return label;
  const parts = label.split("/").filter(Boolean);
  const name = parts.at(-1) ?? label;
  if (visibleWidth(name) >= width) return truncatePlainText(name, width);
  if (label.startsWith("~/") && parts.length > 2) {
    const compact = `~/${parts[1]}/…/${name}`;
    if (visibleWidth(compact) <= width) return compact;
  }
  const tail = `…/${name}`;
  if (visibleWidth(tail) <= width) return tail;
  return truncatePlainText(name, width);
}

function parentPathLabel(safePath: string): string {
  const parts = splitPathParts(safePath);
  if (parts.length < 2) return safePath;
  return `…/${parts.slice(-2).join("/")}`;
}

export function formatWorkspaceLabel(cwd: string, name: string, width: number, surfaceWidth = width): string {
  const fallback = name || displayDirectory(cwd) || "workspace";
  const budget = Math.max(1, width);
  if (surfaceWidth <= SMART_NAME_MAX_SURFACE_WIDTH) return fitSafePath(fallback, budget);
  const safePath = safeHomePath(cwd);
  if (surfaceWidth <= SMART_PARENT_MAX_SURFACE_WIDTH) return fitSafePath(parentPathLabel(safePath), budget);
  return fitSafePath(safePath, budget);
}

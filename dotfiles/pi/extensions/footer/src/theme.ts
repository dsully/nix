import { readFileSync } from "node:fs";
import { homedir } from "node:os";
import { join } from "node:path";
import type { Theme, ThemeColor } from "@earendil-works/pi-coding-agent";
import type { SegmentId } from "./types.js";

export type TextStyler = (text: string) => string;

type Palette = Record<string, { base: string; bright: string }>;

function readPalette(): Palette | undefined {
  try {
    return JSON.parse(readFileSync(join(homedir(), ".config", "theme", "palette.json"), "utf8"));
  } catch {
    return undefined;
  }
}

const palette = readPalette();

// Written by modules/system/colors.nix; pi themes expose only fixed tokens, none of them bright.
const BRIGHT = {
  white: [palette?.white?.bright, "text"],
  gray: [palette?.gray?.bright, "dim"],
  green: [palette?.green?.bright, "success"],
  yellow: [palette?.yellow?.bright, "warning"],
  orange: [palette?.orange?.bright, "warning"],
  orangeBase: [palette?.orange?.base, "warning"],
  red: [palette?.red?.bright, "error"],
  blue: [palette?.blue?.bright, "mdLink"],
} as const satisfies Record<string, readonly [string | undefined, ThemeColor]>;

type BrightColor = keyof typeof BRIGHT;

const SEGMENT_COLORS: Record<SegmentId, BrightColor> = {
  git: "white",
  context: "white",
  tokens: "white",
  model: "white",
};

export interface FooterStyles {
  text: TextStyler;
  dim: TextStyler;
  warn: TextStyler;
  icons: Partial<Record<SegmentId, TextStyler>>;
  border: TextStyler;
  title: TextStyler;
  path: TextStyler;
  bright: Record<BrightColor, TextStyler>;
  segments: Record<SegmentId, TextStyler>;
}

const cache = new WeakMap<Theme, FooterStyles>();

/** Pi replaces the Theme instance on switch, so identity is a valid cache key. */
export function stylesFor(theme: Theme): FooterStyles {
  let styles = cache.get(theme);
  if (styles) return styles;
  const fg =
    (color: ThemeColor): TextStyler =>
    (text) =>
      theme.fg(color, text);
  const truecolor = theme.getColorMode() === "truecolor";
  const hex = ([color, fallback]: readonly [string | undefined, ThemeColor]): TextStyler => {
    if (!truecolor || !color) return fg(fallback);
    const n = Number.parseInt(color.slice(1), 16);
    const open = `\x1b[38;2;${n >> 16};${(n >> 8) & 255};${n & 255}m`;
    return (text) => `${open}${text}\x1b[39m`;
  };
  const bright = Object.fromEntries(Object.entries(BRIGHT).map(([name, spec]) => [name, hex(spec)])) as Record<
    BrightColor,
    TextStyler
  >;
  styles = {
    text: fg("text"),
    dim: fg("dim"),
    warn: fg("warning"),
    icons: { tokens: bright.orangeBase },
    border: fg("border"),
    title: fg("accent"),
    path: fg("text"),
    bright,
    segments: Object.fromEntries(Object.entries(SEGMENT_COLORS).map(([id, color]) => [id, bright[color]])) as Record<
      SegmentId,
      TextStyler
    >,
  };
  cache.set(theme, styles);
  return styles;
}

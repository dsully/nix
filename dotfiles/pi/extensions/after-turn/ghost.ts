import { CustomEditor, type ExtensionAPI } from "@earendil-works/pi-coding-agent";
import { Key, matchesKey, truncateToWidth, visibleWidth } from "@earendil-works/pi-tui";
import { remainder } from "./text.js";

/** Draws a suggestion in grey after the cursor; returns the function that sets it ("" removes it). */
export function registerGhost(pi: ExtensionAPI): (text: string) => void {
  let suggestion = "";
  let shown = false;
  let redraw = () => {};

  pi.on("session_start", async (_event, ctx) => {
    if (ctx.mode !== "tui") return;
    const previous = ctx.ui.getEditorComponent();
    ctx.ui.setEditorComponent((tui, theme, keybindings) => {
      const editor = previous?.(tui, theme, keybindings) ?? new CustomEditor(tui, theme, keybindings);
      redraw = () => tui.requestRender();

      // Tab or → takes the suggestion while it shows, esc dismisses it; other keys only hide it while the text differs
      const handleInput = editor.handleInput.bind(editor);
      editor.handleInput = (data: string) => {
        if (shown && remainder(suggestion, editor.getText())) {
          if (matchesKey(data, Key.tab) || matchesKey(data, Key.right)) {
            editor.setText(suggestion);
            return;
          }
          if (matchesKey(data, Key.escape)) suggestion = "";
        }
        handleInput(data);
      };

      const render = editor.render.bind(editor);
      editor.render = (width: number) => {
        const lines = render(width);
        const rest = remainder(suggestion, editor.getText());
        // With the cursor at the end of the text, the first line ends in the cursor cell, plain spaces, then any right border a wrapping editor draws.
        // Pi draws that cell as a fake cursor; octet's bridge draws a cursor marker and an inverse space.
        const match = rest
          ? lines[1]?.match(
              /(\x1b_pi:fc\x07 \x1b_pi:\/fc\x07|\x1b_pi:c\x07\x1b\[7m \x1b\[0m)( {2,})((?:\x1b\[[\d;]*m|│)*)$/,
            )
          : undefined;
        shown = Boolean(match);
        if (match) {
          const [tail, cursor, blank, border] = match;
          const ghost = truncateToWidth(rest, blank.length, "…");
          const [first = " ", ...others] = ghost;
          lines[1] =
            lines[1].slice(0, -tail.length) +
            cursor.replace(" ", () => ctx.ui.theme.fg("dim", first)) +
            ctx.ui.theme.fg("dim", others.join("")) +
            " ".repeat(blank.length + 1 - visibleWidth(ghost)) +
            border;
        }
        return lines;
      };
      return editor;
    });
  });

  return (text) => {
    if (text === suggestion) return;
    suggestion = text;
    redraw();
  };
}

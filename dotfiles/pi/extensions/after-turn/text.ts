/** Magic Context tells the model to start replies with a §N§ tag, which side requests inherit. */
export function stripTags(text: string): string {
  return text.replace(/§\d+§\s*/g, "").trim();
}

export function oneLine(text: string): string {
  return text.replace(/`/g, "").replace(/\s+/g, " ").trim();
}

/** What is left of the suggestion after the typed text, or "" when they don't match. */
export function remainder(suggestion: string, typed: string): string {
  return suggestion.toLowerCase().startsWith(typed.toLowerCase()) ? suggestion.slice(typed.length) : "";
}

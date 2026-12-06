import { VS_DARK_PLUS } from "./VSCodeWindow";

export type SwiftToken = { text: string; color: string };

// Swift keywords + literals. Rendered in Dark+ keyword blue (#569cd6).
// DECISION: Dark+ actually renders `import`/`export` in purple (#C586C0), but the
// 1:1 spec for this video says keywords #569cd6, so all keywords use that one colour.
const KEYWORDS = new Set([
  "import", "let", "var", "func", "class", "struct", "enum", "extension", "protocol",
  "typealias", "associatedtype", "operator", "precedencegroup",
  "public", "private", "fileprivate", "internal", "open",
  "static", "final", "override", "mutating", "nonmutating", "lazy", "weak", "unowned",
  "required", "convenience", "indirect", "inout", "some", "any", "borrow",
  "init", "deinit", "subscript", "self", "Self", "super", "nil", "true", "false",
  "if", "else", "switch", "case", "default", "guard", "return", "break", "continue",
  "for", "while", "repeat", "in", "where", "do", "try", "catch", "throw", "throws",
  "async", "await", "defer", "is", "as",
]);

const isIdentStart = (c: string) => /[A-Za-z_]/.test(c);
const isIdent = (c: string) => /[A-Za-z0-9_]/.test(c);

/**
 * Tiny single-line Swift tokenizer for the Dark+ palette.
 * Handles // comments, "strings" (with escapes), numbers, keywords, function calls
 * (identifier followed by "("), types (Capitalized) and plain variables.
 */
export function tokenizeSwift(line: string): SwiftToken[] {
  const tokens: SwiftToken[] = [];
  const push = (text: string, color: string) => {
    if (text.length > 0) tokens.push({ text, color });
  };

  let i = 0;
  while (i < line.length) {
    const c = line[i];

    // Line comment (covers /// doc comments too).
    if (c === "/" && line[i + 1] === "/") {
      push(line.slice(i), VS_DARK_PLUS.comment);
      break;
    }

    // String literal.
    if (c === '"') {
      let j = i + 1;
      while (j < line.length && line[j] !== '"') {
        if (line[j] === "\\") j += 1;
        j += 1;
      }
      const end = Math.min(j + 1, line.length);
      push(line.slice(i, end), VS_DARK_PLUS.string);
      i = end;
      continue;
    }

    // Number.
    if (/[0-9]/.test(c)) {
      let j = i;
      while (j < line.length && /[0-9a-fA-FxXoObB._]/.test(line[j])) j += 1;
      push(line.slice(i, j), VS_DARK_PLUS.number);
      i = j;
      continue;
    }

    // Identifier / keyword.
    if (isIdentStart(c)) {
      let j = i;
      while (j < line.length && isIdent(line[j])) j += 1;
      const word = line.slice(i, j);
      let k = j;
      while (k < line.length && line[k] === " ") k += 1;
      if (KEYWORDS.has(word)) push(word, VS_DARK_PLUS.keyword);
      else if (line[k] === "(") push(word, VS_DARK_PLUS.function);
      else if (/^[A-Z]/.test(word)) push(word, VS_DARK_PLUS.type);
      else push(word, VS_DARK_PLUS.variable);
      i = j;
      continue;
    }

    // Whitespace run.
    if (/\s/.test(c)) {
      let j = i;
      while (j < line.length && /\s/.test(line[j])) j += 1;
      push(line.slice(i, j), VS_DARK_PLUS.punctuation);
      i = j;
      continue;
    }

    // Run of punctuation / operators.
    let j = i;
    while (
      j < line.length &&
      !isIdentStart(line[j]) &&
      !/[0-9]/.test(line[j]) &&
      !/\s/.test(line[j]) &&
      line[j] !== '"' &&
      !(line[j] === "/" && line[j + 1] === "/")
    ) {
      j += 1;
    }
    push(line.slice(i, j), VS_DARK_PLUS.punctuation);
    i = j;
  }

  return tokens;
}

import { readFileSync, readdirSync } from 'node:fs';
import { join } from 'node:path';
import { fileURLToPath } from 'node:url';
import { describe, expect, it } from 'vitest';

/**
 * The palette lives in `index.css` and every game stylesheet reaches for it by
 * name. A name that nobody defines does not fail loudly — CSS simply drops the
 * declaration and the property inherits something else. That is how the Doodle
 * guess button came to be a black box with no word on it: `color: var(--paper)`
 * pointed at a token that was never written, so the label inherited the ink
 * colour and printed dark on dark.
 *
 * So this reads the stylesheets as text and insists that every `var(--token)`
 * without a fallback resolves to something real. A token counts as real if a
 * stylesheet declares it, or if a component sets it inline for a gradient the
 * palette cannot know about (`--a`/`--b` come from the hub's per-game accent).
 */

const SRC = fileURLToPath(new URL('..', import.meta.url));

function sources(extension: string): string[] {
  const found: string[] = [];
  const walk = (directory: string) => {
    for (const entry of readdirSync(directory, { withFileTypes: true })) {
      const path = join(directory, entry.name);
      if (entry.isDirectory()) walk(path);
      else if (entry.name.endsWith(extension)) found.push(path);
    }
  };
  walk(SRC);
  return found;
}

const read = (path: string) => readFileSync(path, 'utf8');

/** Every `--token:` declaration in the stylesheets — the ones that exist. */
const declared = new Set<string>();
for (const path of sources('.css')) {
  for (const match of read(path).matchAll(/--([\w-]+)\s*:/g)) declared.add(match[1]);
}

/** Custom properties handed to an element by a component's `style` prop. */
const runtime = new Set<string>();
for (const path of sources('.tsx')) {
  for (const match of read(path).matchAll(/['"]--([\w-]+)['"]\s*:/g)) runtime.add(match[1]);
}

/**
 * `var(--token)` where the token has no comma after it, i.e. no fallback to
 * catch it. `var(--lobby-a, #4585f5)` is fine and is skipped.
 */
const unresolved: string[] = [];
for (const path of sources('.css')) {
  const text = read(path);
  for (const match of text.matchAll(/var\(\s*--([\w-]+)\s*([,)])/g)) {
    const [, name, next] = match;
    if (next === ',') continue;
    if (declared.has(name) || runtime.has(name)) continue;
    const where = path.slice(SRC.length);
    const line = text.slice(0, match.index).split('\n').length;
    unresolved.push(`${where}:${line} uses --${name}`);
  }
}

describe('the stylesheets', () => {
  it('never name a custom property that nothing defines', () => {
    expect(unresolved).toEqual([]);
  });

  it('no longer reach for the `--paper` that was never written', () => {
    const offenders = sources('.css')
      .filter((path) => /var\(\s*--paper\s*[,)]/.test(read(path)))
      .map((path) => path.slice(SRC.length));
    expect(offenders).toEqual([]);
  });
});

describe('the Doodle guess form', () => {
  /**
   * The field starts empty, so this button spends most of its life disabled —
   * which is exactly the state the report came from. It has to be lettered by
   * the game's own primary button, whose white-on-gradient fill is defined,
   * rather than by a colour invented in place.
   */
  const css = read(join(SRC, 'games/doodle/VibeDoodle.css'));
  const tsx = read(join(SRC, 'games/doodle/VibeDoodle.tsx'));

  it('letters its button with the primary button rather than a colour of its own', () => {
    const rule = css.match(/\.doodle__guess-form \.doodle__primary\s*\{([^}]*)\}/);
    expect(rule, 'the guess button should be shaped by .doodle__primary').not.toBeNull();

    const form = tsx.match(/<button\s+type="submit"\s+className="doodle__primary"[\s\S]*?<\/button>/);
    expect(form, 'the Guess button should carry .doodle__primary').not.toBeNull();
    expect(form![0]).toContain('Guess');
  });

  it('leaves the primary button its own fill and lettering', () => {
    const shape = css.match(/\.doodle__guess-form \.doodle__primary\s*\{([^}]*)\}/)![1];
    expect(shape).not.toMatch(/background|color/);
  });

  it('keeps the label readable when the button is unavailable', () => {
    const disabled = css.match(/\.doodle__guess-form \.doodle__primary:disabled\s*\{([^}]*)\}/);
    expect(disabled, 'a disabled guess button needs its own readable state').not.toBeNull();
    expect(disabled![1]).toMatch(/opacity:\s*1\b/);
    expect(disabled![1]).toMatch(/color:\s*var\(--ink-muted\)/);
  });
});

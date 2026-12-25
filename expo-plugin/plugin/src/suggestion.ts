/** A name of this many letters or fewer is a different word after two changes, as "any" is from "int". */
const SHORT = 4;

/** How many changes away a known name may be and still be what the person meant. */
const closeEnough = (name: string): number => (name.length <= SHORT ? 1 : 2);

/** Names that mean a known name without being spelt like it, in lower case, with the names to offer for each. */
type Aliases = Record<string, readonly string[]>;

/** The fewest letters to add, remove or change to turn `from` into `to`. Case counts. */
export function editDistance(from: string, to: string): number {
  let row = Array.from({ length: to.length + 1 }, (_unused, column) => column);
  for (let index = 1; index <= from.length; index++) {
    const next = [index];
    for (let column = 1; column <= to.length; column++) {
      const change = from[index - 1] === to[column - 1] ? 0 : 1;
      next.push(Math.min(row[column]! + 1, next[column - 1]! + 1, row[column - 1]! + change));
    }
    row = next;
  }
  return row[to.length]!;
}

/**
 * The names to offer for `name`, which is not one of `known`: what it stands for when it is an alias, whatever its
 * case, and otherwise the one known name close to it. More than one such name is a guess, so none is offered.
 */
export function suggestions(name: unknown, known: readonly string[], aliases: Aliases = {}): string[] {
  if (typeof name !== 'string') return [];
  const alias = name.toLowerCase();
  if (Object.hasOwn(aliases, alias)) return [...aliases[alias]!];
  const close = known.filter((candidate) => editDistance(name, candidate) <= closeEnough(name));
  return close.length === 1 ? close : [];
}

/** `; did you mean "tools"?`, to end a message about `name` with, or nothing when there is nothing to offer. */
export function didYouMean(name: unknown, known: readonly string[], aliases: Aliases = {}): string {
  const offered = suggestions(name, known, aliases).map((suggestion) => `"${suggestion}"`);
  return offered.length === 0 ? '' : `; did you mean ${offered.join(' or ')}?`;
}

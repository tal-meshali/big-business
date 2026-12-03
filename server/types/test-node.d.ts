// The few Node APIs the golden-games test uses to read and write shared/golden/.
// WHY not @types/node: it would declare all of Node for the runtime code too,
// which runs in Nakama's goja. These few names are all the test needs; runtime
// code that used them would still fail at once in goja and in the e2e run.
declare module 'node:fs' {
  export function existsSync(path: string): boolean;
  export function mkdirSync(path: string, options?: { recursive?: boolean }): void;
  export function readdirSync(path: string): string[];
  export function readFileSync(path: string, encoding: 'utf8'): string;
  export function rmSync(path: string): void;
  export function writeFileSync(path: string, data: string): void;
}
declare module 'node:path' {
  export function join(...parts: string[]): string;
}
declare const __dirname: string;
declare const process: { env: { [name: string]: string | undefined } };

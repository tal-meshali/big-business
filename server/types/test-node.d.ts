// The few Node APIs the golden-games test uses to read and write shared/golden/.
// WHY not @types/node: these few names are all the tests need. tsconfig.json
// leaves this file and the tests out, so runtime code (which runs in Nakama's
// goja, with no Node) cannot use them; tsconfig.test.json adds them back.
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

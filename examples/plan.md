# Plan

Task: Add a `--json` flag to the `report` command that prints the report as JSON.

## Decisions

- The flag is `--json` (boolean, default off). No `--format` option; nothing else needs one yet.
- JSON shape mirrors the `Report` type in `src/report/types.ts` exactly. No renamed fields.
- Dates serialize as ISO 8601 strings (`toISOString()`), not epoch numbers.
- Pretty-print with 2-space indent; output goes to stdout with a trailing newline.
- An empty report prints `{"rows": [], "total": 0}` (pretty-printed), not an empty string.

## Steps

1. `src/report/format.ts`: add `export function toJSON(report: Report): string` next to `toText`. Map `Date` fields (`generatedAt`, each `row.date`) with `.toISOString()`, then `JSON.stringify(obj, null, 2) + "\n"`.
2. `src/cli/report.ts`: in `buildReportCommand()`, add `.option("--json", "print the report as JSON")`. In the action handler, replace `process.stdout.write(toText(report))` with `process.stdout.write(opts.json ? toJSON(report) : toText(report))`.
3. `test/report.test.ts`: add a `describe("toJSON")` block with three cases: a two-row fixture, an empty report, and a check that `generatedAt` is an ISO string.
4. `README.md`: under `### report`, add one line documenting `--json` with a one-line example.

## Pitfalls

- `Report.rows[].amount` is a `Decimal` (from `decimal.js`). `JSON.stringify` calls its `toJSON()` and emits a string, which is what we want. Do not convert to `number` (it loses precision).
- The CLI uses commander v12, so options are read with `cmd.opts()`, not `program.json`.
- `fixtures/small.csv` has a BOM. The existing parser handles it, so do not "fix" the fixture.

## Acceptance commands

- `npm test -- test/report.test.ts` — expect: exit 0, the 3 new `toJSON` tests listed as passed, 0 failed
- `npm run build` — expect: exit 0, no TypeScript errors
- `node dist/cli.js report --json fixtures/small.csv | node -e "const r=JSON.parse(require('fs').readFileSync(0,'utf8')); if (r.rows.length !== 2) process.exit(1)"` — expect: exit 0

## Re-plan if

- `Report` contains fields that are not plain data (Maps, class instances other than `Decimal`, cycles)
- commander in this repo is not v12, or options are registered somewhere other than `buildReportCommand()`
- `toText` is used anywhere besides `src/cli/report.ts` and changing the call site breaks it
- any acceptance command fails twice for the same reason

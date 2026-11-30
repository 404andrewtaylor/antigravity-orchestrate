# Plan

Task: Add a `--json` flag to the `report` command that prints the report as JSON.

## Steps

1. Read `src/cli/report.ts` and `src/report/format.ts` to see how output is built today.
2. Add a `toJSON(report)` function in `src/report/format.ts`.
3. Add a `--json` option in `src/cli/report.ts` that calls `toJSON` instead of the text formatter.
4. Add tests in `test/report.test.ts` for the new flag, including an empty report.
5. Update the `report` section of `README.md`.

## Acceptance commands

- `npm test -- test/report.test.ts`
- `npm run build`
- `node dist/cli.js report --json fixtures/small.csv | node -e "JSON.parse(require('fs').readFileSync(0,'utf8'))"`

## Re-plan if

- the report object has fields that cannot be serialized (dates, maps, cycles)
- the CLI parser does not support boolean flags the way the plan assumes
- any acceptance command fails twice for the same reason

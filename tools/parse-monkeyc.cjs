#!/usr/bin/env node
// Syntax check for Monkey C files without the Connect IQ SDK.
//
// Uses the Monkey C grammar from @markw65/prettier-plugin-monkeyc, so a
// missing brace or semicolon fails in seconds, on any runner, with no Garmin
// login. Type errors still need the real compiler (scripts/ciq-test).
//
//   npm install --no-save --prefix tools/.npm \
//       @markw65/prettier-plugin-monkeyc@1.0.70 prettier@3.10.3
//   NODE_PATH=tools/.npm/node_modules node tools/parse-monkeyc.cjs source/*.mc test/*.mc
"use strict";
const fs = require("fs");
const parser = require("@markw65/prettier-plugin-monkeyc").parsers.monkeyc;

async function main(files) {
  let bad = 0;
  for (const file of files) {
    try {
      await parser.parse(fs.readFileSync(file, "utf8"), { filepath: file });
      console.log("ok   " + file);
    } catch (e) {
      bad += 1;
      const where = e.location ? `:${e.location.start.line}:${e.location.start.column}` : "";
      console.log(`FAIL ${file}${where}: ${e.message}`);
    }
  }
  if (files.length === 0) {
    console.log("no files given");
    return 2;
  }
  return bad ? 1 : 0;
}

main(process.argv.slice(2)).then((code) => process.exit(code));

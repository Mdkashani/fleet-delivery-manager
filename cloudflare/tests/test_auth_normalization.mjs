import test from "node:test";
import assert from "node:assert/strict";
import { normalizeLoginCandidates } from "../src/worker.mjs";

test("login normalizes Persian and Arabic mobile digits", () => {
  assert.ok(normalizeLoginCandidates("۰۹۱۲۱۲۳۴۵۶۷").includes("09121234567"));
  assert.ok(normalizeLoginCandidates("٠٩١٢١٢٣٤٥٦٧").includes("09121234567"));
});

test("login normalizes Iranian international mobile formats", () => {
  assert.ok(normalizeLoginCandidates("+989121234567").includes("09121234567"));
  assert.ok(normalizeLoginCandidates("00989121234567").includes("09121234567"));
});

test("login preserves the exact full-name username", () => {
  assert.ok(normalizeLoginCandidates("مصطفی دانشکده کاشانی").includes("مصطفی دانشکده کاشانی"));
});

test("full-name usernames remain exact and do not gain fabricated phone candidates", () => {
  assert.deepEqual(normalizeLoginCandidates("مسئول شعبه"), ["مسئول شعبه"]);
});

test("phone normalization tolerates surrounding whitespace", () => {
  assert.ok(normalizeLoginCandidates(" ۰۹۱۲۱۲۳۴۵۶۷ ").includes("09121234567"));
});

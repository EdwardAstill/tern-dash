#!/usr/bin/env bun
import assert from "node:assert/strict";
import { homedir } from "node:os";
import { join } from "node:path";
import { TOML } from "bun";

const config = process.env.XDG_CONFIG_HOME || join(homedir(), ".config");
const file = Bun.file(join(config, "tern-dash", "dash.toml"));
const days = ["Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday"];

function minutes(time: string) {
  assert(/^(?:[01]\d|2[0-3]):[0-5]\d$|^24:00$/.test(time), `Invalid time: ${time}`);
  const [hours, mins] = time.split(":").map(Number);
  return hours * 60 + mins;
}

try {
  const plan = TOML.parse(await file.text()) as Record<string, string[][]>;
  let first = 1440, last = 0;
  const week = days.map((day, i) => {
    const blocks = [plan.daily, plan[i < 5 ? "weekdays" : "weekend"], plan[day]].flatMap(group => group ?? []);
    const events = blocks.map(block => {
      assert(Array.isArray(block) && block.length === 5 && block.every(s => typeof s === "string"), `Invalid block on ${day}`);
      const [from, to, category, title, notes] = block;
      const start = minutes(from), finish = minutes(to);
      assert(start < finish && title.trim(), `Check time or title: ${day}, ${title}`);
      first = Math.min(first, start);
      last = Math.max(last, finish);
      return { start, finish, category, title, notes, time: `${from}–${to}` };
    }).sort((a, b) => a.start - b.start);
    for (let j = 1; j < events.length; j++) {
      assert(events[j - 1].finish <= events[j].start, `Overlap: ${day}, ${events[j].title} at ${events[j].time}`);
    }
    return events;
  });
  assert(first < last, "No scheduled blocks");
  console.log(JSON.stringify({ first: Math.floor(first / 60) * 60, last: Math.ceil(last / 60) * 60, week }));
} catch (error) {
  console.error(error instanceof Error ? error.message : error);
  process.exitCode = 1;
}

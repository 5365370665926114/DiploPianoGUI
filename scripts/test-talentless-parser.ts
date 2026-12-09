import { parseTalentlessSource } from "../src/server/talentless";

const parsed = parseTalentlessSource(`
bpm = 128
keypress("q", 0.5, bpm)
rest(0.5, bpm)
adjustVelocity(0.8)
pedalDown()
keypress("Ctrl+1", 1, bpm)
pedalUp()
finishedSong()
`, 100);

if (parsed.bpm !== 128) throw new Error("BPM assignment was not parsed.");
if (parsed.actions.length !== 7) throw new Error("Unexpected TALENTLESS action count.");
if (parsed.actions[0].type !== "keypress" || parsed.actions[0].keys !== "q" || parsed.actions[0].beats !== 0.5) {
  throw new Error("Keypress event was not parsed correctly.");
}
if (parsed.actions[1].type !== "rest" || parsed.actions[1].beats !== 0.5) {
  throw new Error("Rest event was not parsed correctly.");
}
if (parsed.actions[2].type !== "adjustVelocity" || parsed.actions[2].velocity !== 0.8) {
  throw new Error("Velocity event was not parsed correctly.");
}
console.log("TALENTLESS parser test passed.");

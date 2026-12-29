import assert from "node:assert/strict";
import { test } from "node:test";
import { groupsOn, shelfOf } from "../js/song-list.js";

const SONGS = [
  { slug: "final-haftasi", composer: "AirMuse original", author: null },
  { slug: "own-queen-song", composer: "Queen", author: null },
  { slug: "fur-elise", composer: "Ludwig van Beethoven", author: null },
  { slug: "rec-1", composer: "", author: "nalan" },
  { slug: "practice-1", composer: "Part 1, 50% speed", author: "nalan" }
];

test("every song has one place", () => {
  assert.deepEqual(SONGS.map(shelfOf), ["songs", "songs", "songs", "songs", "practice"]);
  const slugs = shelf => groupsOn(shelf, SONGS).map(group => [group.name, ...group.songs.map(song => song.slug)]);
  assert.deepEqual(slugs("songs"), [
    ["Pop and rock", "own-queen-song"], ["AirMuse originals", "final-haftasi"], ["Classics", "fur-elise"], ["Recorded", "rec-1"]
  ]);
  assert.deepEqual(slugs("practice"), [[undefined, "practice-1"]]);
  assert.deepEqual(groupsOn("practice", SONGS.slice(0, 3)), []);
});

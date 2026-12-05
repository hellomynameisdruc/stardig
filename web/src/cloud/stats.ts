// What happens on the map, counted for the founder (supabase/stats.sql): a kind and a style, a day at a
// time — nobody's identity. Sent with a plain request (no cloud library for it); /stats reads it back.
import { galaxy } from "../app/state";
import { CLOUD_KEY, CLOUD_URL, cloud } from "./client";

export type StatKind = "visit" | "play" | "set" | "live" | "beacon" | "dig" | "odyssey" | "solaris";
export function bump(k: StatKind, v = "") {
  if (galaxy.meta?.sample) return; // the test map counts nothing
  fetch(`${CLOUD_URL}/rest/v1/rpc/bump`, { method: "POST", keepalive: true, headers: { apikey: CLOUD_KEY, "Content-Type": "application/json" }, body: JSON.stringify({ k, v }) }).catch(() => {});
}
/** a style's name for a count, by its star */
export const styleOf = (s: number) => galaxy.stars[s]?.name ?? "";

type Stats = {
  pilots: number; new_1d: number; new_7d: number; waiting: number; active_1d: number; active_7d: number; msgs_1d: number; msgs_7d: number; beacons: number;
  ev_1d: Record<string, number>; ev_7d: Record<string, number>; styles_7d: [string, number][]; newest: [string, string][]; talkers_7d: [string, number][];
};
/** the founder's numbers, or an error */
export async function founderStats(): Promise<Stats | { error: string }> {
  try {
    const sb = await cloud();
    const { data, error } = await sb.rpc("founder_stats");
    if (error) return { error: /AUTHORISED/i.test(error.message) ? "not-authorised" : /does not exist|not find/i.test(error.message) ? "missing" : error.message };
    return data as Stats;
  } catch (e) { return { error: String(e) }; }
}

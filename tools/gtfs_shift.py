#!/usr/bin/env python3
"""
Generate a driver's shift JSON from GTFS data.
Picks realistic morning shift trips for a trolleybus driver (line 16).
Also generates trimmed stops (only relevant stops + major hubs).
"""

import csv, json, os
from collections import defaultdict

GTFS_DIR = "/Users/teddysk52/Downloads/gtfs"
OUT_DIR  = "/Users/teddysk52/Desktop/pmdp-app/assets"
TODAY    = "20260213"

def read_csv(filename):
    path = os.path.join(GTFS_DIR, filename)
    with open(path, "r", encoding="utf-8-sig") as f:
        return list(csv.DictReader(f))

# ── Load base data ────────────────────────────────────────
stops_raw = {s["stop_id"].strip(): s for s in read_csv("stops.txt")}
routes_raw = {r["route_id"].strip(): r for r in read_csv("routes.txt")}

# Today's services
cal_dates = read_csv("calendar_dates.txt")
today_services = {cd["service_id"].strip() for cd in cal_dates
                  if cd["date"].strip() == TODAY and cd["exception_type"].strip() == "1"}

# Today's trips
trips_raw = read_csv("trips.txt")
today_trips = {}
for t in trips_raw:
    if t["service_id"].strip() in today_services:
        today_trips[t["trip_id"].strip()] = t

# Stop times
stop_times_raw = read_csv("stop_times.txt")
trip_stimes = defaultdict(list)
for st in stop_times_raw:
    tid = st["trip_id"].strip()
    if tid in today_trips:
        trip_stimes[tid].append(st)
for tid in trip_stimes:
    trip_stimes[tid].sort(key=lambda x: int(x["stop_sequence"].strip()))

# Transfers
transfers_raw = read_csv("transfers.txt")
stop_neighbors = defaultdict(set)
for tr in transfers_raw:
    a, b = tr["from_stop_id"].strip(), tr["to_stop_id"].strip()
    stop_neighbors[a].add(b)
    stop_neighbors[b].add(a)
# Same code prefix = same physical stop
code_to_stops = defaultdict(set)
for sid, s in stops_raw.items():
    code = s.get("stop_code", "").strip()
    if code and "/" in code:
        code_to_stops[code.split("/")[0]].add(sid)
for sids in code_to_stops.values():
    for s1 in sids:
        for s2 in sids:
            stop_neighbors[s1].add(s2)
for sid in stops_raw:
    stop_neighbors[sid].add(sid)

# Build schedule: stop_id → [(trip_id, arr, dep)]
stop_schedule = defaultdict(list)
for tid, stimes in trip_stimes.items():
    for st in stimes:
        stop_schedule[st["stop_id"].strip()].append(
            (tid, st["arrival_time"].strip(), st["departure_time"].strip()))

def t2m(t):
    p = t.split(":")
    return int(p[0]) * 60 + int(p[1])

def t2iso(t):
    p = t.split(":")
    h, m = int(p[0]), int(p[1])
    if h >= 24: h -= 24
    return f"2026-02-13T{h:02d}:{m:02d}:00"

def get_route(trip_id):
    t = today_trips.get(trip_id)
    if not t: return None
    return routes_raw.get(t["route_id"].strip())

# ── Select driver's shift ─────────────────────────────────
# Find trolleybus line 16 trips, morning 5:00-12:00
line16_route_ids = {rid for rid, r in routes_raw.items() 
                    if r["route_short_name"].strip() == "16"}

shift_trip_ids = []
for tid, t in today_trips.items():
    if t["route_id"].strip() not in line16_route_ids:
        continue
    stimes = trip_stimes.get(tid, [])
    if not stimes:
        continue
    first_dep = stimes[0]["departure_time"].strip()
    dep_min = t2m(first_dep)
    if 300 <= dep_min <= 720:  # 5:00 - 12:00
        shift_trip_ids.append((dep_min, tid))

shift_trip_ids.sort()
# Take first 8 trips (realistic morning shift)
shift_trip_ids = shift_trip_ids[:8]
print(f"Selected {len(shift_trip_ids)} shift trips for line 16:")

# Build trip JSONs
shift_trips = []
all_stop_ids = set()

for _, tid in shift_trip_ids:
    route = get_route(tid)
    stimes = trip_stimes[tid]
    dir_id = int(today_trips[tid].get("direction_id", "0").strip())
    
    stops_list = []
    for i, st in enumerate(stimes):
        sid = st["stop_id"].strip()
        all_stop_ids.add(sid)
        is_first = (i == 0)
        is_last = (i == len(stimes) - 1)
        
        sdata = stops_raw.get(sid, {})
        name = sdata.get("stop_name", f"Stop {sid}").strip()
        
        # Compute transfers
        transfers = []
        my_dep = st["departure_time"].strip()
        my_dep_min = t2m(my_dep)
        
        nbrs = stop_neighbors.get(sid, {sid})
        for nbr_id in nbrs:
            for (other_tid, other_arr, other_dep) in stop_schedule.get(nbr_id, []):
                if other_tid == tid:
                    continue
                other_dep_min = t2m(other_dep)
                diff = other_dep_min - my_dep_min
                if -2 <= diff <= 8:
                    or_ = get_route(other_tid)
                    if not or_:
                        continue
                    odir = int(today_trips[other_tid].get("direction_id", "0").strip())
                    dir_key_from = f"dir_{odir+1}_from"
                    dir_key_to = f"dir_{odir+1}_to"
                    direction = or_.get(dir_key_from, "").strip() + " → " + or_.get(dir_key_to, "").strip()
                    if direction == " → ":
                        direction = or_["route_long_name"].strip()
                    
                    is_guar = diff <= 3
                    wait_min = other_dep_min + 2
                    wh, wm = wait_min // 60, wait_min % 60
                    if wh >= 24: wh -= 24
                    
                    transfers.append({
                        "jobId": f"T-{other_tid}",
                        "lineNumber": or_["route_short_name"].strip(),
                        "direction": direction,
                        "waitUntil": f"2026-02-13T{wh:02d}:{wm:02d}:00",
                        "isGuaranteed": is_guar,
                        "maxWaitMinutes": max(0, diff + 2),
                    })
        
        # Dedup
        seen = set()
        uniq = []
        for tr in sorted(transfers, key=lambda x: x["waitUntil"]):
            k = (tr["lineNumber"], tr["direction"])
            if k not in seen:
                seen.add(k)
                uniq.append(tr)
        
        stops_list.append({
            "stopId": sid,
            "name": name,
            "arrivalTime": t2iso(st["arrival_time"].strip()) if not is_first else None,
            "departureTime": t2iso(st["departure_time"].strip()) if not is_last else None,
            "isTerminus": is_first or is_last,
            "transfers": uniq[:4],
        })
    
    trip_name = today_trips[tid].get("trip_short_name", "").strip()
    shift_trips.append({
        "jobId": f"J-16{trip_name.zfill(3)}",
        "lineNumber": route["route_short_name"].strip(),
        "vehicleId": f"T-{tid[-3:]}",
        "stops": stops_list,
    })
    
    dep0 = stimes[0]["departure_time"].strip()
    depN = stimes[-1]["arrival_time"].strip()
    print(f"  {shift_trips[-1]['jobId']}: {dep0}→{depN} ({len(stops_list)} stops, "
          f"{sum(len(s['transfers']) for s in stops_list)} transfers)")

# ── Build ALL stops JSON (for map) ────────────────────────
all_stops = []
for sid, s in stops_raw.items():
    rt = int(routes_raw.get(
        next((today_trips[tid]["route_id"].strip() 
              for tid, _, _ in stop_schedule.get(sid, [])[:1]), "0"),
        {"route_type": "3"}).get("route_type", "3"))
    all_stops.append({
        "stopId": sid,
        "name": s["stop_name"].strip(),
        "lat": float(s["stop_lat"]),
        "lng": float(s["stop_lon"]),
        "code": s.get("stop_code", "").strip(),
    })
all_stops.sort(key=lambda x: x["name"])

# ── Write outputs ─────────────────────────────────────────
with open(os.path.join(OUT_DIR, "gtfs_stops.json"), "w", encoding="utf-8") as f:
    json.dump(all_stops, f, ensure_ascii=False, indent=2)

with open(os.path.join(OUT_DIR, "trips_today.json"), "w", encoding="utf-8") as f:
    json.dump(shift_trips, f, ensure_ascii=False, indent=2)

# Also generate routes
routes_json = []
for rid, r in routes_raw.items():
    rt = int(r["route_type"].strip())
    vtype = "tram" if rt == 0 else ("trolleybus" if rt == 11 else "bus")
    routes_json.append({
        "routeId": rid,
        "lineNumber": r["route_short_name"].strip(),
        "longName": r["route_long_name"].strip(),
        "vehicleType": vtype,
    })
routes_json.sort(key=lambda x: x["lineNumber"])

with open(os.path.join(OUT_DIR, "gtfs_routes.json"), "w", encoding="utf-8") as f:
    json.dump(routes_json, f, ensure_ascii=False, indent=2)

sizes = {
    "stops": len(all_stops),
    "routes": len(routes_json),
    "shift_trips": len(shift_trips),
}
print(f"\nDone! Files written:")
for k, v in sizes.items():
    print(f"  {k}: {v}")
print(f"  gtfs_stops.json: {os.path.getsize(os.path.join(OUT_DIR, 'gtfs_stops.json'))//1024}KB")
print(f"  trips_today.json: {os.path.getsize(os.path.join(OUT_DIR, 'trips_today.json'))//1024}KB")

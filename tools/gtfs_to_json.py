#!/usr/bin/env python3
"""
Parse PMDP GTFS feed and generate JSON assets for the Flutter app.
Outputs:
  - assets/gtfs_stops.json     (all stops with GPS)
  - assets/gtfs_routes.json    (all routes/lines)
  - assets/gtfs_trips.json     (today's trips with stop_times + transfers)
"""

import csv, json, os, sys
from datetime import datetime, timedelta
from collections import defaultdict

GTFS_DIR = "/Users/teddysk52/Downloads/gtfs"
OUT_DIR  = "/Users/teddysk52/Desktop/pmdp-app/assets"
TODAY    = "20260213"  # Friday 13 Feb 2026

def read_csv(filename):
    path = os.path.join(GTFS_DIR, filename)
    with open(path, "r", encoding="utf-8-sig") as f:
        reader = csv.DictReader(f)
        return list(reader)

# ── 1. Parse stops ─────────────────────────────────────────
print("Parsing stops...")
raw_stops = read_csv("stops.txt")
stops_by_id = {}
for s in raw_stops:
    sid = s["stop_id"].strip()
    stops_by_id[sid] = {
        "stopId": sid,
        "name": s["stop_name"].strip(),
        "lat": float(s["stop_lat"]),
        "lng": float(s["stop_lon"]),
        "code": s.get("stop_code", "").strip(),
        "wheelchairBoarding": s.get("wheelchair_boarding", "0").strip() == "1",
    }

# ── 2. Parse routes ───────────────────────────────────────
print("Parsing routes...")
raw_routes = read_csv("routes.txt")
routes_by_id = {}
routes_json = []
for r in raw_routes:
    rid = r["route_id"].strip()
    rt = int(r["route_type"].strip())
    # route_type: 0=tram, 3=bus, 11=trolleybus
    if rt == 0:
        vtype = "tram"
    elif rt == 11:
        vtype = "trolleybus"
    else:
        vtype = "bus"
    routes_by_id[rid] = {
        "routeId": rid,
        "lineNumber": r["route_short_name"].strip(),
        "longName": r["route_long_name"].strip(),
        "vehicleType": vtype,
        "dir1From": r.get("dir_1_from", "").strip(),
        "dir1To":   r.get("dir_1_to", "").strip(),
        "dir2From": r.get("dir_2_from", "").strip(),
        "dir2To":   r.get("dir_2_to", "").strip(),
    }
    routes_json.append(routes_by_id[rid])

# ── 3. Parse calendar_dates → find today's service_ids ────
print("Finding today's services...")
raw_cal_dates = read_csv("calendar_dates.txt")
today_services = set()
for cd in raw_cal_dates:
    if cd["date"].strip() == TODAY and cd["exception_type"].strip() == "1":
        today_services.add(cd["service_id"].strip())
print(f"  Active services today: {sorted(today_services)}")

# ── 4. Parse trips → filter today's trips ─────────────────
print("Parsing trips...")
raw_trips = read_csv("trips.txt")
today_trips = {}
for t in raw_trips:
    sid = t["service_id"].strip()
    if sid in today_services:
        tid = t["trip_id"].strip()
        today_trips[tid] = {
            "tripId": tid,
            "routeId": t["route_id"].strip(),
            "directionId": int(t.get("direction_id", "0").strip()),
            "tripShortName": t.get("trip_short_name", "").strip(),
        }
print(f"  Trips today: {len(today_trips)}")

# ── 5. Parse stop_times for today's trips ─────────────────
print("Parsing stop_times...")
raw_st = read_csv("stop_times.txt")
trip_stop_times = defaultdict(list)  # trip_id → [stop_time_entries]
for st in raw_st:
    tid = st["trip_id"].strip()
    if tid in today_trips:
        trip_stop_times[tid].append({
            "stopId": st["stop_id"].strip(),
            "arrivalTime": st["arrival_time"].strip(),
            "departureTime": st["departure_time"].strip(),
            "stopSequence": int(st["stop_sequence"].strip()),
            "pickupType": int(st.get("pickup_type", "0").strip()),
            "dropOffType": int(st.get("drop_off_type", "0").strip()),
        })
# Sort each trip's stops by sequence
for tid in trip_stop_times:
    trip_stop_times[tid].sort(key=lambda x: x["stopSequence"])

# ── 6. Parse transfers.txt ────────────────────────────────
print("Parsing transfers...")
raw_transfers = read_csv("transfers.txt")
transfer_pairs = defaultdict(int)  # (from_stop, to_stop) → min_transfer_time
for tr in raw_transfers:
    fid = tr["from_stop_id"].strip()
    tid = tr["to_stop_id"].strip()
    mtt = int(tr["min_transfer_time"].strip()) if tr.get("min_transfer_time") else 120
    transfer_pairs[(fid, tid)] = mtt
    # Also reverse for convenience
    if (tid, fid) not in transfer_pairs:
        transfer_pairs[(tid, fid)] = mtt

# Build stop → set of "nearby" stops (for transfer matching)
stop_neighbors = defaultdict(set)
for (a, b) in transfer_pairs:
    stop_neighbors[a].add(b)
    stop_neighbors[b].add(a)
# Also same stop_id = same stop
for sid in stops_by_id:
    stop_neighbors[sid].add(sid)
# Also stops with same stop_code prefix (same physical location, diff platforms)
code_to_stops = defaultdict(set)
for sid, sdata in stops_by_id.items():
    code = sdata["code"]
    if code:
        base = code.split("/")[0] if "/" in code else code
        code_to_stops[base].add(sid)
for base, sids in code_to_stops.items():
    for s1 in sids:
        for s2 in sids:
            stop_neighbors[s1].add(s2)

# ── 7. Build stop_id → list of (trip_id, arrival, departure) for today
print("Building stop schedules for transfer computation...")
stop_schedule = defaultdict(list)  # stop_id → [(trip_id, arr_time, dep_time)]
for tid, stimes in trip_stop_times.items():
    for st in stimes:
        stop_schedule[st["stopId"]].append((tid, st["arrivalTime"], st["departureTime"]))

def time_to_minutes(t):
    """Convert HH:MM:SS → minutes from midnight."""
    parts = t.split(":")
    return int(parts[0]) * 60 + int(parts[1])

def time_str_to_iso(t):
    """Convert GTFS time 'HH:MM:SS' → ISO datetime '2026-02-13THH:MM:00'"""
    parts = t.split(":")
    h, m = int(parts[0]), int(parts[1])
    # GTFS allows >24h times for trips past midnight
    if h >= 24:
        h -= 24
        # Would be next day, but for our purposes keep same date with note
    return f"2026-02-13T{h:02d}:{m:02d}:00"

# ── 8. Build final trip JSONs ─────────────────────────────
print("Building trip JSONs with transfers...")
trips_json = []
for tid, tdata in today_trips.items():
    route = routes_by_id.get(tdata["routeId"])
    if not route:
        continue
    stimes = trip_stop_times.get(tid, [])
    if not stimes:
        continue

    stops_list = []
    for i, st in enumerate(stimes):
        is_first = (i == 0)
        is_last  = (i == len(stimes) - 1)
        stop_info = stops_by_id.get(st["stopId"], {})
        stop_name = stop_info.get("name", f"Stop {st['stopId']}")

        # Build transfers: find other trips at same/nearby stops within ±10min window
        transfers = []
        my_dep_min = time_to_minutes(st["departureTime"])
        my_stop_id = st["stopId"]
        neighbor_ids = stop_neighbors.get(my_stop_id, {my_stop_id})

        for nbr_id in neighbor_ids:
            for (other_tid, other_arr, other_dep) in stop_schedule.get(nbr_id, []):
                if other_tid == tid:
                    continue  # skip self
                other_arr_min = time_to_minutes(other_arr)
                other_dep_min = time_to_minutes(other_dep)
                # Transfer window: other departs within -2 to +10 min of our arrival
                diff = other_dep_min - my_dep_min
                if -2 <= diff <= 10:
                    other_route = routes_by_id.get(today_trips[other_tid]["routeId"])
                    if not other_route:
                        continue
                    other_dir = today_trips[other_tid]["directionId"]
                    direction_str = other_route.get(f"dir_{other_dir+1}_from", "") + " → " + other_route.get(f"dir_{other_dir+1}_to", "")
                    if not direction_str.strip(" →"):
                        direction_str = other_route["longName"]
                    
                    # Determine if guaranteed (diff <= 3 min)
                    is_guaranteed = diff <= 3
                    wait_until_min = other_dep_min + 2  # 2 min buffer
                    wh = wait_until_min // 60
                    wm = wait_until_min % 60
                    if wh >= 24:
                        wh -= 24

                    transfers.append({
                        "jobId": f"T-{other_tid}",
                        "lineNumber": other_route["lineNumber"],
                        "direction": direction_str,
                        "waitUntil": f"2026-02-13T{wh:02d}:{wm:02d}:00",
                        "isGuaranteed": is_guaranteed,
                        "maxWaitMinutes": max(0, diff + 2),
                    })

        # Deduplicate transfers by lineNumber+direction (keep earliest)
        seen = set()
        unique_transfers = []
        for tr in sorted(transfers, key=lambda x: x["waitUntil"]):
            key = (tr["lineNumber"], tr["direction"])
            if key not in seen:
                seen.add(key)
                unique_transfers.append(tr)

        arr_iso = time_str_to_iso(st["arrivalTime"]) if not is_first else None
        dep_iso = time_str_to_iso(st["departureTime"]) if not is_last else None

        stops_list.append({
            "stopId": st["stopId"],
            "name": stop_name,
            "arrivalTime": arr_iso,
            "departureTime": dep_iso,
            "isTerminus": is_first or is_last,
            "transfers": unique_transfers[:5],  # max 5 per stop
        })

    trips_json.append({
        "jobId": f"T-{tid}",
        "lineNumber": route["lineNumber"],
        "vehicleId": route["vehicleType"][:1].upper() + "-" + tid[-3:],
        "stops": stops_list,
    })

# Sort trips by first departure time
def first_dep(t):
    for s in t["stops"]:
        if s["departureTime"]:
            return s["departureTime"]
    return "9999"
trips_json.sort(key=first_dep)

# ── 9. Build stops JSON (all stops with GPS) ─────────────
stops_json = list(stops_by_id.values())
stops_json.sort(key=lambda s: s["name"])

# ── 10. Write outputs ─────────────────────────────────────
print(f"\nWriting {len(stops_json)} stops...")
with open(os.path.join(OUT_DIR, "gtfs_stops.json"), "w", encoding="utf-8") as f:
    json.dump(stops_json, f, ensure_ascii=False, indent=2)

print(f"Writing {len(routes_json)} routes...")
with open(os.path.join(OUT_DIR, "gtfs_routes.json"), "w", encoding="utf-8") as f:
    json.dump(routes_json, f, ensure_ascii=False, indent=2)

print(f"Writing {len(trips_json)} trips for today...")
with open(os.path.join(OUT_DIR, "gtfs_trips.json"), "w", encoding="utf-8") as f:
    json.dump(trips_json, f, ensure_ascii=False, indent=2)

# Stats
total_transfers = sum(
    sum(len(s["transfers"]) for s in t["stops"])
    for t in trips_json
)
print(f"\nDone! Summary:")
print(f"  Stops:     {len(stops_json)}")
print(f"  Routes:    {len(routes_json)}")
print(f"  Trips:     {len(trips_json)}")
print(f"  Transfers: {total_transfers} connections across all trips")

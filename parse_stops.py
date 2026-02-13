import struct
import json

dbf_path = '/Users/teddysk52/Desktop/pmdp-app/mhdzastavky.dbf'
with open(dbf_path, 'rb') as f:
    numrec, lenheader = struct.unpack('<xxxxIH22x', f.read(32))
    numfields = (lenheader - 33) // 32
    fields = []
    for i in range(numfields):
        name = f.read(11).replace(b'\x00', b'').decode('ascii')
        typ = f.read(1).decode('ascii')
        f.read(4)
        size = struct.unpack('B', f.read(1))[0]
        f.read(15)
        fields.append((name, typ, size))
    f.read(1)

    print(f'Records: {numrec}, Fields: {numfields}')
    for name, typ, size in fields:
        print(f'  {name:15s} type={typ} size={size}')

    print()
    recsize = sum(sz for _,_,sz in fields) + 1
    stops = []
    for r in range(numrec):
        rec = f.read(recsize)
        vals = {}
        offset = 1
        for name, typ, size in fields:
            raw = rec[offset:offset+size]
            try:
                vals[name] = raw.decode('cp1250').strip()
            except:
                vals[name] = raw.hex()
            offset += size
        stops.append(vals)
    
    for s in stops[:30]:
        print(s)
    
    print(f'\nTotal stops: {len(stops)}')
    
    # Export as JSON
    out = []
    for s in stops:
        out.append(s)
    with open('/Users/teddysk52/Desktop/pmdp-app/assets/stops_raw.json', 'w', encoding='utf-8') as jf:
        json.dump(out, jf, ensure_ascii=False, indent=2)
    print('Exported to stops_raw.json')

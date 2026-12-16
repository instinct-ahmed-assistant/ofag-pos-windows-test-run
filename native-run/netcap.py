# l510y (Main, 1:20 AM, 17 December): the privacy claim was made from the code, and the owner guards his data harder than anything else, so it is proved on the
# wire as well: this reads a pcapng the runner captured while the shipped build started and sat idle, and prints every destination with the bytes that went out.
# It is deliberately dumb: it decodes IPv4 and IPv6 addresses and ports, counts payload bytes per destination, and prints the whole list so a person can read it.
import sys, struct, json

def read_pcapng(path):
    data = open(path, 'rb').read()
    off = 0
    packets = []
    while off + 12 <= len(data):
        btype, blen = struct.unpack_from('<II', data, off)
        if blen < 12 or off + blen > len(data):
            break
        body = data[off + 8: off + blen - 4]
        if btype == 6:  # enhanced packet block
            iface, th, tl, cap, orig = struct.unpack_from('<IIIII', body, 0)
            packets.append(body[20:20 + cap])
        off += blen
    return packets

def ip_of(pkt):
    if len(pkt) < 14:
        return None
    eth = struct.unpack_from('>H', pkt, 12)[0]
    ihl = (pkt[14] & 0x0F) * 4 if len(pkt) > 14 else 0
    if eth == 0x0800 and len(pkt) >= 14 + 20:
        src = '.'.join(str(b) for b in pkt[26:30])
        dst = '.'.join(str(b) for b in pkt[30:34])
        proto = pkt[23]
        total = struct.unpack_from('>H', pkt, 16)[0]
        hdr = ihl
        if proto == 6 and len(pkt) >= 14 + hdr + 20:
            sport, dport = struct.unpack_from('>HH', pkt, 14 + hdr)
            doff = (pkt[14 + hdr + 12] >> 4) * 4
            payload = max(0, total - hdr - doff)
            return (src, dst, 'TCP', sport, dport, payload)
        if proto == 17 and len(pkt) >= 14 + hdr + 8:
            sport, dport = struct.unpack_from('>HH', pkt, 14 + hdr)
            payload = max(0, total - hdr - 8)
            return (src, dst, 'UDP', sport, dport, payload)
        return (src, dst, 'IP%d' % proto, 0, 0, 0)
    if eth == 0x86DD and len(pkt) >= 54:
        src = ':'.join('%02x' % b for b in pkt[22:38])
        dst = ':'.join('%02x' % b for b in pkt[38:54])
        proto = pkt[20]
        plen = struct.unpack_from('>H', pkt, 18)[0]
        if proto in (6, 17) and len(pkt) >= 54 + 8:
            sport, dport = struct.unpack_from('>HH', pkt, 54)
            return (src, dst, 'TCP' if proto == 6 else 'UDP', sport, dport, max(0, plen - 20))
        return (src, dst, 'IP6-%d' % proto, 0, 0, 0)
    return None

def main():
    pcap, out = sys.argv[1], sys.argv[2]
    agg = {}
    for pkt in read_pcapng(pcap):
        r = ip_of(pkt)
        if not r:
            continue
        src, dst, proto, sport, dport, payload = r
        key = '%s:%d/%s' % (dst, dport, proto)
        a = agg.setdefault(key, {'dst': dst, 'port': dport, 'proto': proto, 'packets': 0, 'payload': 0, 'sports': set()})
        a['packets'] += 1
        a['payload'] += payload
        a['sports'].add(sport)
    rows = []
    for k, a in sorted(agg.items(), key=lambda kv: -kv[1]['payload']):
        rows.append({'dst': a['dst'], 'port': a['port'], 'proto': a['proto'], 'packets': a['packets'], 'payload_bytes': a['payload'], 'source_ports': sorted(a['sports'])})
    json.dump(rows, open(out, 'w'), indent=1)
    print('DESTINATIONS %d' % len(rows))
    for r in rows:
        print('  %-40s port %-5d %-4s packets %-5d payload %d bytes from %s' % (r['dst'], r['port'], r['proto'], r['packets'], r['payload_bytes'], r['source_ports'][:6]))

main()

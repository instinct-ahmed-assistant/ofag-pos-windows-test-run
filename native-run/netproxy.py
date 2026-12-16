# l510y (Main, 1:33 AM, 17 December): the firewall log named the program but recorded nothing for this app, and a gate that passes on an empty record proves
# nothing. This is a logging proxy instead: the app is started with HTTP_PROXY/HTTPS_PROXY pointing here, so every request it makes arrives at this process and
# is written down with its host, its path, the bytes each way and the moment it happened. The gate that reads the log fails when it is empty, because an
# instrument that saw nothing is not evidence that nothing happened.
import socket, sys, threading, time, json

LOG = open(sys.argv[2], 'a', buffering=1)
PORT = int(sys.argv[1])
lock = threading.Lock()

def log(entry):
    with lock:
        LOG.write(json.dumps(entry) + "\n")

def pipe(a, b, direction, entry):
    try:
        while True:
            data = a.recv(65536)
            if not data:
                break
            entry['bytes_' + direction] = entry.get('bytes_' + direction, 0) + len(data)
            b.sendall(data)
    except Exception:
        pass
    finally:
        try: b.shutdown(socket.SHUT_WR)
        except Exception: pass

def handle(conn, addr):
    try:
        conn.settimeout(30)
        head = b''
        while b'\r\n\r\n' not in head:
            chunk = conn.recv(4096)
            if not chunk: return
            head += chunk
            if len(head) > 65536: return
        line = head.split(b'\r\n')[0].decode('latin-1')
        parts = line.split(' ')
        if len(parts) < 3: return
        method, target = parts[0], parts[1]
        entry = {'t': time.strftime('%H:%M:%S'), 'method': method, 'target': target}
        if method.upper() == 'CONNECT':
            host, _, port = target.partition(':')
            entry['host'] = host; entry['port'] = int(port or 443); entry['kind'] = 'CONNECT'
            up = socket.create_connection((host, entry['port']), timeout=20)
            conn.sendall(b'HTTP/1.1 200 Connection established\r\n\r\n')
            t1 = threading.Thread(target=pipe, args=(conn, up, 'out', entry), daemon=True)
            t2 = threading.Thread(target=pipe, args=(up, conn, 'in', entry), daemon=True)
            t1.start(); t2.start(); t1.join(60); t2.join(60)
            log(entry)
        else:
            # plain HTTP: the URL is visible, so the host and the path are both recorded
            from urllib.parse import urlsplit
            u = urlsplit(target)
            host = u.hostname or ''
            entry['host'] = host; entry['port'] = u.port or 80; entry['kind'] = 'HTTP'; entry['path'] = u.path
            up = socket.create_connection((host, entry['port']), timeout=20)
            up.sendall(head)
            t1 = threading.Thread(target=pipe, args=(conn, up, 'out', entry), daemon=True)
            t2 = threading.Thread(target=pipe, args=(up, conn, 'in', entry), daemon=True)
            t1.start(); t2.start(); t1.join(60); t2.join(60)
            log(entry)
    except Exception as e:
        log({'t': time.strftime('%H:%M:%S'), 'error': type(e).__name__ + ': ' + str(e)[:200]})
    finally:
        try: conn.close()
        except Exception: pass

srv = socket.socket(socket.AF_INET, socket.SOCK_STREAM)
srv.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
srv.bind(('127.0.0.1', PORT))
srv.listen(50)
print('proxy listening on 127.0.0.1:%d' % PORT, flush=True)
while True:
    c, a = srv.accept()
    threading.Thread(target=handle, args=(c, a), daemon=True).start()
